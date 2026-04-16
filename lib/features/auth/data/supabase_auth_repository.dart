import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseAuthRepository {
  final _client = Supabase.instance.client;

  Future<User> createUser({
    required String email,
    required String password,
  }) async {
    final response = await _client.auth.signUp(email: email, password: password);
    final user = response.user;
    if (user == null) throw Exception('Échec création compte Supabase.');
    return user;
  }

  Future<void> insertProfile({
    required String userId,
    required String name,
    required String email,
    required String phone,
    required String address,
    required String country,
    required String region,
    required String loginMethod,
  }) async {
    await _client.from('profiles').insert({
      'id': userId,
      'full_name': name,
      'email': email,
      'phone': phone,
      'address': address,
      'country': country,
      'region': region,
      'login_method': loginMethod,
    });
  }

  Future<User> loginWithEmail({
    required String email,
    required String password,
  }) async {
    final response = await _client.auth.signInWithPassword(
      email: email,
      password: password,
    );
    final user = response.user;
    if (user == null) throw Exception('Identifiants Supabase incorrects.');
    return user;
  }

  Future<void> updateProfile({
    required String userId,
    required Map<String, dynamic> data,
  }) async {
    await _client.from('profiles').update(data).eq('id', userId);
  }

  Future<void> signOut() => _client.auth.signOut();

  Future<Map<String, dynamic>> getProfile() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw Exception('Aucun utilisateur connecté.');
    return await _client.from('profiles').select().eq('id', userId).single();
  }

  User? get currentUser => _client.auth.currentUser;
}
