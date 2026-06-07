import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/chat_user.dart';
import '../services/auth_service.dart';
import '../services/notification_service.dart';

class AuthProviderModel extends ChangeNotifier {
  final AuthService _authService = AuthService();
  ChatUser? _user;
  bool _isLoading = false;
  String? _error;

  ChatUser? get user => _user;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get isLoggedIn => _user != null;

  AuthProviderModel() {
    _authService.authStateChanges.listen(_onAuthStateChanged);
    _checkCurrentUser();
  }

  Future<void> _checkCurrentUser() async {
    final firebaseUser = _authService.currentUser;
    if (firebaseUser != null) {
      _user = await _authService.getOrCreateUser(firebaseUser);
      notifyListeners();
    }
  }

  void _onAuthStateChanged(User? firebaseUser) {
    if (firebaseUser == null) {
      _user = null;
    } else {
      _authService.getOrCreateUser(firebaseUser).then((u) {
        if (u != null) {
          _user = u;
          NotificationService().initialize();
        }
        notifyListeners();
      });
    }
    notifyListeners();
  }

  Future<bool> signInWithGoogle() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final result = await _authService.signInWithGoogle();
      if (result != null) {
        _user = result;
        _isLoading = false;
        notifyListeners();
        NotificationService().initialize();
        return true;
      }
      _error = 'Google sign in failed';
    } catch (e) {
      _error = e.toString();
    }

    _isLoading = false;
    notifyListeners();
    return false;
  }

  Future<void> signOut() async {
    await _authService.signOut();
    _user = null;
    notifyListeners();
  }

  Future<void> setUser(ChatUser user) async {
    _user = user;
    notifyListeners();
  }
}
