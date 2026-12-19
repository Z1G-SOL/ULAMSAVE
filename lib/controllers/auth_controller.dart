import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/services.dart';
import 'expiry_controller.dart';

class AuthController extends ChangeNotifier {
  User? user;
  UserModel? profile;
  bool isAdmin = false, loading = true;

  AuthController() {
    FirebaseAuth.instance.authStateChanges().listen((_) => refresh());
  }

  // Static entry points so views never touch services directly.
  static final ensureUserDoc = AuthService.ensureUserDoc;
  static final google = AuthService.google;
  static final signOut = AuthService.signOut;

  bool get isGuest => user == null || user!.isAnonymous;
  bool get isSeller => profile?.role == 'seller' && profile?.shopId != null;

  /// Reloads role information from Firestore (roles are never trusted from the client).
  Future<void> refresh() async {
    final u = FirebaseAuth.instance.currentUser;
    user = u;
    profile = null;
    isAdmin = false;
    if (u == null) {
      try { await AuthService.ensureSignedIn(); } catch (_) { loading = false; notifyListeners(); }
      return;
    }
    if (!u.isAnonymous) {
      try {
        final p = await db.doc('users/${u.uid}').get();
        if (p.exists) profile = UserModel.fromDoc(p);
        isAdmin = (await db.doc('admins/${u.uid}').get()).exists;
      } catch (_) {}
    }
    loading = false;
    ExpiryController.start(uid: u.uid, shopId: isSeller ? profile!.shopId : null);
    notifyListeners();
  }
}
