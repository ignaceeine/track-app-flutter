import 'dart:async';
import 'dart:convert';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import '../../features/auth/data/supabase_auth_repository.dart';
import '../../features/colis/data/supabase_colis_repository.dart';
import '../database/app_database.dart';

enum ColisOpType { insert, update, delete }

/// Gère la synchronisation différée des opérations Supabase
/// lorsque l'appareil était hors ligne.
///
/// La queue de synchronisation est stockée dans Drift (SQLite) via [SyncDao]
class SyncService {
  SyncService._();
  static final SyncService instance = SyncService._();

  final _supabaseAuth = SupabaseAuthRepository();
  final _supabaseColis = SupabaseColisRepository();
  SyncDao get _syncDao => AppDatabase.instance.syncDao;

  StreamSubscription<List<ConnectivityResult>>? _subscription;

  /// À appeler au démarrage de l'app
  void start() {
    _subscription = Connectivity().onConnectivityChanged.listen((results) {
      final isOnline = results.any((r) => r != ConnectivityResult.none);
      if (isOnline) {
        debugPrint('[SyncService] Connexion rétablie — flush de la queue Drift');
        _flush();
      }
    });

    // Tenter un flush au démarrage si déjà connecté
    _flushIfOnline();
  }

  void stop() => _subscription?.cancel();

  /// Vérifie si l'appareil est actuellement en ligne.
  static Future<bool> isOnline() async {
    final results = await Connectivity().checkConnectivity();
    return results.any((r) => r != ConnectivityResult.none);
  }

  // ── API publique ─────────────────────────────────────────────────────────────

  /// Stream du nombre d'opérations en attente — pour l'indicateur UI.
  Stream<int> watchPendingCount() => _syncDao.watchPendingCount();

  /// Retourne vrai si des opérations sont en attente de synchronisation.
  Future<bool> hasPending() => _syncDao.hasPending();

  /// Met en queue une mise à jour de profil pour Supabase.
  Future<void> enqueue(String userId, Map<String, dynamic> data) =>
      _syncDao.enqueue(
        entityType: 'profile',
        opType: 'update',
        entityId: userId,
        payload: jsonEncode(data),
      );

  /// Met en queue une opération CRUD colis pour Supabase.
  Future<void> enqueueColisOp({
    required ColisOpType type,
    required String id,
    required Map<String, dynamic> data,
  }) =>
      _syncDao.enqueue(
        entityType: 'colis',
        opType: type.name,
        entityId: id,
        payload: jsonEncode(data),
      );

  // ── Flush interne ────────────────────────────────────────────────────────────

  Future<void> _flushIfOnline() async {
    if (await isOnline()) await _flush();
  }

  /// Rejoue toutes les opérations en attente sur Supabase.
  /// Chaque opération est traitée individuellement :
  /// - Succès → supprimée de la queue
  /// - Échec → retry_count incrémenté, lastError enregistré
  Future<void> _flush() async {
    final ops = await _syncDao.getAllPending();
    if (ops.isEmpty) return;

    debugPrint('[SyncService] ${ops.length} opération(s) en attente à rejouer');

    for (final op in ops) {
      try {
        await _executeOp(op);
        await _syncDao.deleteById(op.id);
        debugPrint(
          '[SyncService] Op #${op.id} (${op.entityType}/${op.opType}) synchronisée',
        );
      } catch (e, stack) {
        await _syncDao.incrementRetry(op.id, e.toString());
        debugPrint(
          '[SyncService] Op #${op.id} échouée (retry ${op.retryCount + 1}) : $e',
        );
        // Erreur non-fatale : reportée sur Crashlytics et Sentry
        FirebaseCrashlytics.instance.recordError(
          e,
          stack,
          reason: 'SyncService flush — ${op.entityType}/${op.opType} #${op.entityId}',
          fatal: false,
        );
        await Sentry.captureException(
          e,
          stackTrace: stack,
          withScope: (scope) {
            scope.setTag('component', 'SyncService');
            scope.setTag('entity_type', op.entityType);
            scope.setTag('op_type', op.opType);
            scope.setContexts('pending_op', {
              'id': op.id,
              'entity_id': op.entityId,
              'retry_count': op.retryCount,
            });
          },
        );
      }
    }
  }

  /// Exécute une opération en attente sur le bon backend Supabase.
  Future<void> _executeOp(PendingOp op) async {
    final payload = jsonDecode(op.payload) as Map<String, dynamic>;

    switch (op.entityType) {
      case 'colis':
        final type = ColisOpType.values.byName(op.opType);
        switch (type) {
          case ColisOpType.insert:
            await _supabaseColis.insert(op.entityId, payload);
          case ColisOpType.update:
            await _supabaseColis.update(op.entityId, payload);
          case ColisOpType.delete:
            await _supabaseColis.delete(op.entityId);
        }
      case 'profile':
        await _supabaseAuth.updateProfile(
          userId: op.entityId,
          data: payload,
        );
      default:
        throw UnsupportedError('entityType inconnu : ${op.entityType}');
    }
  }
}
