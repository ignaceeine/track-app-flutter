import 'dart:async';
import 'package:drift/drift.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import '../../../core/database/app_database.dart';
import '../../../core/services/sync_service.dart';
import 'colis_model.dart';
import 'firebase_colis_repository.dart';
import 'supabase_colis_repository.dart';

/// Façade CRUD colis avec support hors-ligne complet.
///
/// Architecture :
/// ┌─────────────────────────────────────────┐
/// │  watch() → stream Drift (SQLite local)  │  ← toujours disponible
/// │                   ↑                     │
/// │  Firebase stream ─┘ (sync online→local) │  ← bidirectionnel
/// │                                         │
/// │  Écriture online  : Drift + Firebase + Supabase   │
/// │  Écriture offline : Drift + pending_ops (Drift)   │
/// └─────────────────────────────────────────┘
///
/// Drift est la source de vérité locale.
/// Firebase assure la persistance cloud et la sync temps réel.
/// Supabase est mis à jour en parallèle (ou via SyncService hors-ligne).
class ColisRepository {
  final _firebase = FirebaseColisRepository();
  final _supabase = SupabaseColisRepository();
  static const _uuid = Uuid();

  ColisDao get _colisDao => AppDatabase.instance.colisDao;

  StreamSubscription<User?>? _authSub;
  StreamSubscription<List<ColisModel>>? _firebaseSyncSub;

  /// Démarre la synchronisation Firebase → Drift.
  ///
  /// Écoute [FirebaseAuth.authStateChanges] : dès que l'utilisateur se connecte
  /// (y compris au démarrage si déjà connecté), le stream Firebase est branché
  /// sur Drift. À la déconnexion, le stream est arrêté.
  ///
  /// Appeler une seule fois au démarrage de l'app.
  void startFirebaseSync() {
    _authSub?.cancel();
    _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
      // Toujours annuler l'ancienne subscription avant d'en créer une nouvelle
      _firebaseSyncSub?.cancel();
      _firebaseSyncSub = null;

      if (user == null) {
        debugPrint('[ColisRepository] Déconnexion — sync Firebase arrêtée');
        return;
      }

      debugPrint(
        '[ColisRepository] Utilisateur connecté (${user.uid}) — démarrage sync Firebase→Drift',
      );

      _firebaseSyncSub = _firebase.watch().listen(
        (firebaseColis) async {
          final companions = firebaseColis.map(_toCompanion).toList();
          await _colisDao.syncFromRemote(companions);
          debugPrint(
            '[ColisRepository] Drift synchronisé depuis Firebase (${companions.length} colis)',
          );
        },
        onError: (e) =>
            debugPrint('[ColisRepository] Erreur sync Firebase→Drift : $e'),
      );
    });
  }

  void stopFirebaseSync() {
    _authSub?.cancel();
    _firebaseSyncSub?.cancel();
  }

  // ── Lecture ──────────────────────────────────────────────────────────────────

  /// Nombre d'items chargés par page.
  static const int pageSize = 20;

  /// Stream des colis depuis Drift — disponible offline, mis à jour en temps réel.
  Stream<List<ColisModel>> watch() =>
      _colisDao.watchAll().map((entries) => entries.map(_fromEntry).toList());

  /// Charge une page de colis (index de page démarrant à 0).
  Future<List<ColisModel>> getPage(int page) async {
    final entries = await _colisDao.getPage(
      limit: pageSize,
      offset: page * pageSize,
    );
    return entries.map(_fromEntry).toList();
  }

  /// Stream du nombre total de colis — utile pour détecter les changements
  /// (sync Firebase, ajout, suppression) et mettre à jour la liste paginée.
  Stream<int> watchCount() => _colisDao.watchCount();

  // ── Écritures ────────────────────────────────────────────────────────────────

  Future<void> add({
    required String trackingNumber,
    required String shippingMode,
    required double weight,
  }) async {
    final id = _uuid.v4();
    final now = DateTime.now();
    final data = {
      'tracking_number': trackingNumber,
      'shipping_mode': shippingMode,
      'weight': weight,
    };

    // 1. Écriture immédiate dans Drift (offline-first)
    await _colisDao.upsert(ColisTableCompanion.insert(
      id: id,
      trackingNumber: trackingNumber,
      shippingMode: shippingMode,
      weight: weight,
      createdAt: now,
    ));

    final online = await SyncService.isOnline();
    if (online) {
      // 2a. En ligne : sync Firebase + Supabase en parallèle
      await (_firebase.insert(id, data), _supabase.insert(id, data)).wait;
      await _colisDao.markSynced(id);
    } else {
      // 2b. Hors ligne : Firebase persiste localement (cache Firestore)
      //     Supabase est mis en queue dans Drift pending_ops
      unawaited(_firebase.insert(id, data));
      await SyncService.instance.enqueueColisOp(
        type: ColisOpType.insert,
        id: id,
        data: data,
      );
    }
  }

  Future<void> update(String id, Map<String, dynamic> data) async {
    // 1. Mise à jour immédiate dans Drift (updateById ne touche pas createdAt)
    await _colisDao.updateById(
      id,
      ColisTableCompanion(
        trackingNumber: data['tracking_number'] != null
            ? Value(data['tracking_number'] as String)
            : const Value.absent(),
        shippingMode: data['shipping_mode'] != null
            ? Value(data['shipping_mode'] as String)
            : const Value.absent(),
        weight: data['weight'] != null
            ? Value((data['weight'] as num).toDouble())
            : const Value.absent(),
      ),
    );

    final online = await SyncService.isOnline();
    if (online) {
      await (_firebase.update(id, data), _supabase.update(id, data)).wait;
      await _colisDao.markSynced(id);
    } else {
      unawaited(_firebase.update(id, data));
      await SyncService.instance.enqueueColisOp(
        type: ColisOpType.update,
        id: id,
        data: data,
      );
    }
  }

  Future<void> delete(String id) async {
    // 1. Suppression immédiate dans Drift
    await _colisDao.deleteById(id);

    final online = await SyncService.isOnline();
    if (online) {
      await (_firebase.delete(id), _supabase.delete(id)).wait;
    } else {
      unawaited(_firebase.delete(id));
      await SyncService.instance.enqueueColisOp(
        type: ColisOpType.delete,
        id: id,
        data: {},
      );
    }
  }

  // ── Helpers de mapping ────────────────────────────────────────────────────────

  ColisModel _fromEntry(ColisEntry e) => ColisModel(
        id: e.id,
        trackingNumber: e.trackingNumber,
        shippingMode: e.shippingMode,
        weight: e.weight,
        createdAt: e.createdAt,
      );

  ColisTableCompanion _toCompanion(ColisModel m) =>
      ColisTableCompanion.insert(
        id: m.id,
        trackingNumber: m.trackingNumber,
        shippingMode: m.shippingMode,
        weight: m.weight,
        createdAt: m.createdAt,
        syncedAt: Value(DateTime.now()),
      );
}
