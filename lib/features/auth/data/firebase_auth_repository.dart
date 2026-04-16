import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class FirebaseAuthRepository {
  final _auth = FirebaseAuth.instance;
  final _firestore = FirebaseFirestore.instance;

  Future<UserCredential> createUser({
    required String email,
    required String password,
  }) async {
    return await _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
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
    await _firestore.collection('users').doc(userId).set({
      'full_name': name,
      'email': email,
      'phone': phone,
      'address': address,
      'country': country,
      'region': region,
      'login_method': loginMethod,
      'created_at': FieldValue.serverTimestamp(),
    });
  }

  Future<UserCredential> loginWithEmail({
    required String email,
    required String password,
  }) async {
    return await _auth.signInWithEmailAndPassword(
      email: email,
      password: password,
    );
  }

  Future<void> updateProfile({
    required String userId,
    required Map<String, dynamic> data,
  }) async {
    await _firestore.collection('users').doc(userId).update(data);
  }

  Future<void> signOut() => _auth.signOut();

  Future<Map<String, dynamic>> getProfile() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw Exception('Aucun utilisateur connecté.');
    final doc = await _firestore.collection('users').doc(uid).get();
    if (!doc.exists) throw Exception('Profil introuvable.');
    return doc.data()!;
  }

  User? get currentUser => _auth.currentUser;
}
