import 'package:supabase_flutter/supabase_flutter.dart';
import 'colis_model.dart';

class SupabaseColisRepository {
  final _client = Supabase.instance.client;

  String? get _userId => _client.auth.currentUser?.id;

  Future<List<ColisModel>> fetchAll() async {
    final uid = _userId;
    if (uid == null) return [];
    final rows = await _client
        .from('colis')
        .select()
        .eq('user_id', uid)
        .order('created_at', ascending: false);
    return rows
        .map((r) => ColisModel.fromMap(r['id'] as String, r))
        .toList();
  }

  Future<void> insert(String id, Map<String, dynamic> data) async {
    final uid = _userId;
    if (uid == null) return;
    await _client.from('colis').insert({
      'id': id,
      'user_id': uid,
      ...data,
    });
  }

  Future<void> update(String id, Map<String, dynamic> data) async {
    await _client.from('colis').update(data).eq('id', id);
  }

  Future<void> delete(String id) async {
    await _client.from('colis').delete().eq('id', id);
  }
}
