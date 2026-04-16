import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

// ── Tables ───────────────────────────────────────────────────────────────────

/// Colis stockés localement — source de vérité offline.
@DataClassName('ColisEntry')
class ColisTable extends Table {
  @override
  String get tableName => 'colis';

  TextColumn get id => text()();
  TextColumn get trackingNumber => text()();
  TextColumn get shippingMode => text()();
  RealColumn get weight => real()();
  DateTimeColumn get createdAt => dateTime()();

  /// Dernière synchronisation réussie avec le backend (null = jamais synchronisé).
  DateTimeColumn get syncedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// File d'attente des opérations à rejouer sur Supabase/Firebase au retour online.
@DataClassName('PendingOp')
class PendingOpsTable extends Table {
  @override
  String get tableName => 'pending_ops';

  /// Clé primaire auto-incrémentée — sert aussi d'ordre FIFO.
  IntColumn get id => integer().autoIncrement()();

  /// Type d'entité concernée : 'colis' | 'profile'
  TextColumn get entityType => text()();

  /// Opération à rejouer : 'insert' | 'update' | 'delete'
  TextColumn get opType => text()();

  /// ID de l'entité (UUID pour colis, userId pour profile).
  TextColumn get entityId => text()();

  /// Payload JSON à envoyer au backend.
  TextColumn get payload => text()();

  DateTimeColumn get createdAt => dateTime()();

  /// Nombre de tentatives échouées (pour diagnostic / backoff futur).
  IntColumn get retryCount =>
      integer().withDefault(const Constant(0))();

  /// Dernière erreur rencontrée lors du flush (nullable).
  TextColumn get lastError => text().nullable()();
}

// ── DAOs ─────────────────────────────────────────────────────────────────────

@DriftAccessor(tables: [ColisTable])
class ColisDao extends DatabaseAccessor<AppDatabase> with _$ColisDaoMixin {
  ColisDao(super.db);

  /// Stream réactif — se met à jour à chaque écriture locale ou sync Firebase.
  Stream<List<ColisEntry>> watchAll() =>
      (select(colisTable)
            ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
          .watch();

  /// Retourne une page de colis (pour l'infinite scroll).
  Future<List<ColisEntry>> getPage({required int limit, required int offset}) =>
      (select(colisTable)
            ..orderBy([(t) => OrderingTerm.desc(t.createdAt)])
            ..limit(limit, offset: offset))
          .get();

  /// Stream du nombre total de colis — se déclenche à chaque ajout/suppression/sync.
  Stream<int> watchCount() {
    final countExpr = colisTable.id.count();
    return (selectOnly(colisTable)..addColumns([countExpr]))
        .map((row) => row.read(countExpr) ?? 0)
        .watchSingle();
  }

  Future<List<ColisEntry>> getAll() => select(colisTable).get();

  Future<void> upsert(ColisTableCompanion entry) =>
      into(colisTable).insertOnConflictUpdate(entry);

  /// Remplace tous les colis locaux par la liste reçue du backend (sync complète).
  Future<void> syncFromRemote(List<ColisTableCompanion> entries) =>
      transaction(() async {
        // Upsert les données reçues
        await batch((b) => b.insertAllOnConflictUpdate(colisTable, entries));
        // Supprimer les colis qui n'existent plus côté backend (supprimés ailleurs)
        if (entries.isEmpty) {
          await delete(colisTable).go();
        } else {
          final ids = entries.map((e) => e.id.value).toList();
          await (delete(colisTable)..where((t) => t.id.isNotIn(ids))).go();
        }
      });

  /// Met à jour uniquement les champs fournis (ne touche pas createdAt).
  Future<void> updateById(String id, ColisTableCompanion fields) =>
      (update(colisTable)..where((t) => t.id.equals(id))).write(fields);

  Future<void> deleteById(String id) =>
      (delete(colisTable)..where((t) => t.id.equals(id))).go();

  Future<void> deleteAll() => delete(colisTable).go();

  /// Marque un colis comme synchronisé avec le backend.
  Future<void> markSynced(String id) =>
      (update(colisTable)..where((t) => t.id.equals(id)))
          .write(ColisTableCompanion(syncedAt: Value(DateTime.now())));
}

@DriftAccessor(tables: [PendingOpsTable])
class SyncDao extends DatabaseAccessor<AppDatabase> with _$SyncDaoMixin {
  SyncDao(super.db);

  /// Stream du nombre d'opérations en attente — utilisé par l'indicateur UI.
  Stream<int> watchPendingCount() {
    final countExpr = pendingOpsTable.id.count();
    return (selectOnly(pendingOpsTable)..addColumns([countExpr]))
        .map((row) => row.read(countExpr) ?? 0)
        .watchSingle();
  }

  Future<bool> hasPending() async {
    final countExpr = pendingOpsTable.id.count();
    final count =
        await (selectOnly(pendingOpsTable)..addColumns([countExpr]))
            .map((row) => row.read(countExpr) ?? 0)
            .getSingle();
    return count > 0;
  }

  /// Toutes les opérations en attente dans l'ordre FIFO.
  Future<List<PendingOp>> getAllPending() =>
      (select(pendingOpsTable)
            ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
          .get();

  Future<void> enqueue({
    required String entityType,
    required String opType,
    required String entityId,
    required String payload,
  }) =>
      into(pendingOpsTable).insert(PendingOpsTableCompanion.insert(
        entityType: entityType,
        opType: opType,
        entityId: entityId,
        payload: payload,
        createdAt: DateTime.now(),
      ));

  Future<void> deleteById(int id) =>
      (delete(pendingOpsTable)..where((t) => t.id.equals(id))).go();

  /// Incrémente le compteur de retry et enregistre l'erreur.
  Future<void> incrementRetry(int id, String error) => customUpdate(
        'UPDATE pending_ops SET retry_count = retry_count + 1, last_error = ? WHERE id = ?',
        variables: [Variable.withString(error), Variable.withInt(id)],
        updates: {pendingOpsTable},
      );

  Future<void> deleteAll() => delete(pendingOpsTable).go();
}

// ── Base de données ───────────────────────────────────────────────────────────

@DriftDatabase(tables: [ColisTable, PendingOpsTable], daos: [ColisDao, SyncDao])
class AppDatabase extends _$AppDatabase {
  AppDatabase._() : super(_openConnection());

  static AppDatabase? _instance;

  /// Singleton — une seule instance partagée dans toute l'app.
  static AppDatabase get instance => _instance ??= AppDatabase._();

  @override
  int get schemaVersion => 1;

  static QueryExecutor _openConnection() {
    return driftDatabase(name: 'trackapp_db');
  }

  /// Supprime toutes les données locales (à appeler lors du logout).
  Future<void> clearAll() async {
    await colisDao.deleteAll();
    await syncDao.deleteAll();
  }
}
