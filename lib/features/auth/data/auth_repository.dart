import '../../../core/services/sync_service.dart';
import 'firebase_auth_repository.dart';
import 'supabase_auth_repository.dart';

enum AuthProviderType { supabase, firebase }

/// Façade qui écrit simultanément dans Supabase et Firebase.
///
/// [providerOrder] détermine la priorité des providers.
/// Le premier de la liste est le provider principal :
///   - ses données sont retournées par [getProfile]
///   - [isLoggedIn] vérifie sa session
///
/// Ordre par défaut : Supabase → Firebase.
/// Pour inverser : AuthRepository.providerOrder = [AuthProviderType.firebase, AuthProviderType.supabase]
class AuthRepository {
  static List<AuthProviderType> providerOrder = [
    AuthProviderType.supabase,
    AuthProviderType.firebase,
  ];

  final _supabase = SupabaseAuthRepository();
  final _firebase = FirebaseAuthRepository();

  AuthProviderType get _primary => providerOrder.first;

  /// Inscription : crée les comptes et insère les profils en parallèle.
  Future<void> register({
    required String name,
    required String email,
    required String phone,
    required String address,
    required String country,
    required String region,
    required String password,
    required String loginMethod,
  }) async {
    // Étape 1 : création simultanée des comptes auth
    final (supabaseUser, firebaseCredential) = await (
      _supabase.createUser(email: email, password: password),
      _firebase.createUser(email: email, password: password),
    ).wait;

    // Étape 2 : insertion simultanée des profils
    await (
      _supabase.insertProfile(
        userId: supabaseUser.id,
        name: name,
        email: email,
        phone: phone,
        address: address,
        country: country,
        region: region,
        loginMethod: loginMethod,
      ),
      _firebase.insertProfile(
        userId: firebaseCredential.user!.uid,
        name: name,
        email: email,
        phone: phone,
        address: address,
        country: country,
        region: region,
        loginMethod: loginMethod,
      ),
    ).wait;
  }

  /// Connexion simultanée sur les deux providers.
  Future<void> loginWithEmail({
    required String email,
    required String password,
  }) async {
    await (
      _supabase.loginWithEmail(email: email, password: password),
      _firebase.loginWithEmail(email: email, password: password),
    ).wait;
  }

  /// Met à jour le profil dans les deux providers.
  ///
  /// - En ligne : mise à jour simultanée Supabase + Firebase.
  /// - Hors ligne : Firebase écrit localement et synchronise à la reconnexion
  ///   (persistance native). Supabase est mis en queue via [SyncService]
  ///   et rejoué automatiquement dès que la connexion est rétablie.
  Future<void> updateProfile(Map<String, dynamic> data) async {
    final supabaseId = _supabase.currentUser?.id;
    final firebaseId = _firebase.currentUser?.uid;
    final online = await SyncService.isOnline();

    if (online) {
      // En ligne : les deux providers en parallèle
      final futures = <Future<void>>[];
      if (supabaseId != null) {
        futures.add(_supabase.updateProfile(userId: supabaseId, data: data));
      }
      if (firebaseId != null) {
        futures.add(_firebase.updateProfile(userId: firebaseId, data: data));
      }
      await Future.wait(futures);
    } else {
      // Hors ligne : Firebase persiste localement, Supabase en queue
      if (firebaseId != null) {
        await _firebase.updateProfile(userId: firebaseId, data: data);
      }
      if (supabaseId != null) {
        await SyncService.instance.enqueue(supabaseId, data);
      }
    }
  }

  /// Déconnexion des deux providers simultanément.
  Future<void> signOut() async {
    await (_supabase.signOut(), _firebase.signOut()).wait;
  }

  /// Récupère le profil depuis le provider principal.
  Future<Map<String, dynamic>> getProfile() => switch (_primary) {
        AuthProviderType.supabase => _supabase.getProfile(),
        AuthProviderType.firebase => _firebase.getProfile(),
      };

  /// Vérifie si un utilisateur est connecté sur le provider principal.
  bool get isLoggedIn => switch (_primary) {
        AuthProviderType.supabase => _supabase.currentUser != null,
        AuthProviderType.firebase => _firebase.currentUser != null,
      };
}
