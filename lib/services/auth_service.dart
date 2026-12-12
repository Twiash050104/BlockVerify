import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/enums.dart';
import '../models/user_model.dart';

/// Friendly, user-facing error message. Never let a raw FirebaseException
/// reach the UI (brief section 38).
class AuthException implements Exception {
  AuthException(this.message);
  final String message;

  @override
  String toString() => message;
}

class AuthService {
  AuthService({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = auth ?? FirebaseAuth.instance,
      _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  Stream<User?> get authStateChanges => _auth.authStateChanges();

  User? get currentUser => _auth.currentUser;

  CollectionReference<Map<String, dynamic>> get _usersRef =>
      _firestore.collection('users');

  Future<UserModel> register({
    required String name,
    required String email,
    required String password,
    required UserRole role,
  }) async {
    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final uid = credential.user!.uid;

      final profile = UserModel(
        uid: uid,
        name: name.trim(),
        email: email.trim(),
        role: role,
        createdAt: DateTime.now(),
      );

      await _usersRef.doc(uid).set(profile.toMap());
      await credential.user!.updateDisplayName(name.trim());

      return profile;
    } on FirebaseAuthException catch (e) {
      throw AuthException(_messageForAuthCode(e.code));
    } catch (_) {
      throw AuthException('Registration failed. Please try again.');
    }
  }

  Future<UserModel> login({required String email, required String password}) async {
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final profile = await getUserProfile(credential.user!.uid);
      if (profile == null) {
        throw AuthException('No profile found for this account.');
      }
      return profile;
    } on FirebaseAuthException catch (e) {
      throw AuthException(_messageForAuthCode(e.code));
    } on AuthException {
      rethrow;
    } catch (_) {
      throw AuthException('Login failed. Please check your connection and try again.');
    }
  }

  Future<void> logout() => _auth.signOut();

  Future<UserModel?> getUserProfile(String uid) async {
    final doc = await _usersRef.doc(uid).get();
    if (!doc.exists) return null;
    return UserModel.fromFirestore(doc);
  }

  Stream<UserModel?> userProfileStream(String uid) {
    return _usersRef.doc(uid).snapshots().map((doc) {
      if (!doc.exists) return null;
      return UserModel.fromFirestore(doc);
    });
  }

  /// Used by the manufacturer's Create Shipment form to pick a destination
  /// Hub and a Customer from registered accounts.
  Future<List<UserModel>> listUsersByRole(UserRole role) async {
    final snapshot = await _usersRef.where('role', isEqualTo: role.storageValue).get();
    return snapshot.docs.map(UserModel.fromFirestore).toList();
  }

  String _messageForAuthCode(String code) {
    switch (code) {
      case 'invalid-email':
        return 'That email address looks invalid.';
      case 'user-disabled':
        return 'This account has been disabled.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Incorrect email or password.';
      case 'email-already-in-use':
        return 'An account already exists for that email.';
      case 'weak-password':
        return 'Please choose a stronger password (at least 6 characters).';
      case 'network-request-failed':
        return 'Network error. Please check your connection and try again.';
      case 'too-many-requests':
        return 'Too many attempts. Please wait a moment and try again.';
      default:
        return 'Something went wrong. Please try again.';
    }
  }
}
