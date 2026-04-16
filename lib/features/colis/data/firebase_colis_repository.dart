import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'colis_model.dart';

class FirebaseColisRepository {
  final _auth = FirebaseAuth.instance;
  final _firestore = FirebaseFirestore.instance;

  String? get _userId => _auth.currentUser?.uid;

  CollectionReference<Map<String, dynamic>>? get _collection {
    final uid = _userId;
    if (uid == null) return null;
    return _firestore.collection('users').doc(uid).collection('colis');
  }

  /// Stream temps réel — fonctionne hors-ligne grâce à la persistance Firestore.
  Stream<List<ColisModel>> watch() {
    final col = _collection;
    if (col == null) return const Stream.empty();
    return col
        .orderBy('created_at', descending: true)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => ColisModel.fromMap(d.id, d.data()))
            .toList());
  }

  Future<void> insert(String id, Map<String, dynamic> data) async {
    final col = _collection;
    if (col == null) return;
    await col.doc(id).set({
      ...data,
      'created_at': FieldValue.serverTimestamp(),
    });
  }

  Future<void> update(String id, Map<String, dynamic> data) async {
    await _collection?.doc(id).update(data);
  }

  Future<void> delete(String id) async {
    await _collection?.doc(id).delete();
  }
}
