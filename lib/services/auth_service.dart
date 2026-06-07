import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../config/constants.dart';
import '../models/chat_user.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final GoogleSignIn _googleSignIn = GoogleSignIn();
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  User? get currentUser => _auth.currentUser;
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  Future<ChatUser?> signInWithGoogle() async {
    try {
      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
      if (googleUser == null) return null;

      final GoogleSignInAuthentication googleAuth =
          await googleUser.authentication;

      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      final result = await _auth.signInWithCredential(credential);
      if (result.user != null) {
        return _createOrGetUser(result.user!);
      }
      return null;
    } catch (e) {
      debugPrint('Google sign in error: $e');
      return null;
    }
  }

  Future<ChatUser?> getOrCreateUser(User user) async {
    try {
      return await _createOrGetUser(user);
    } catch (e) {
      debugPrint('getOrCreateUser error: $e');
      return null;
    }
  }

  Future<ChatUser> _createOrGetUser(User user) async {
    final doc = await _firestore
        .collection(AppConstants.usersCollection)
        .doc(user.uid)
        .get();

    if (doc.exists) {
      return ChatUser.fromMap(doc.data()!, user.uid);
    }

    final chatUser = ChatUser(
      uid: user.uid,
      name: user.displayName ?? 'User',
      email: user.email ?? '',
      phoneNumber: user.phoneNumber ?? '',
      photoURL: user.photoURL ?? '',
    );

    await _firestore
        .collection(AppConstants.usersCollection)
        .doc(user.uid)
        .set(chatUser.toMap());

    return chatUser;
  }

  Future<void> signOut() async {
    await _googleSignIn.signOut();
    await _auth.signOut();
  }

  Future<void> updateUserStatus(bool isOnline) async {
    if (_auth.currentUser == null) return;
    await _firestore
        .collection(AppConstants.usersCollection)
        .doc(_auth.currentUser!.uid)
        .update({
      'isOnline': isOnline,
      'lastSeen': DateTime.now(),
    });
  }
}
