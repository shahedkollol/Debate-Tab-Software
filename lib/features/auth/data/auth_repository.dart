import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;

import '../domain/app_user.dart';

/// Thin wrapper around Firebase Auth and the `users/{uid}` Firestore doc.
/// Keeping this as a single repository means the rest of the app never
/// talks to `FirebaseAuth.instance` or `FirebaseFirestore.instance` directly.
class AuthRepository {
  AuthRepository(this._auth, this._firestore);

  final fb.FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  Stream<fb.User?> authStateChanges() => _auth.authStateChanges();

  fb.User? get currentFirebaseUser => _auth.currentUser;

  /// Creates a throwaway anonymous session so the public tab site and the
  /// judge portal can read tournament structure under rules that require
  /// `isSignedIn()`. Called by `PublicSessionGate`, not by any screen.
  ///
  /// **No-op when a session already exists.** `signInAnonymously()` on a
  /// signed-in account would replace it with a fresh anonymous user, silently
  /// logging an admin out just for visiting `/public` to check their own tab
  /// site. The guard is the entire reason this wrapper exists rather than
  /// calling Firebase directly.
  ///
  /// An anonymous session is not an identity. `firestore.rules` gives it reads
  /// of tournament structure only - never ballots, never feedback, never a
  /// write - via `isRegistered()`, and the rest of this app treats it as
  /// signed out (see `registeredUserProvider`).
  Future<void> ensureAnonymousSession() async {
    if (_auth.currentUser != null) return;
    await _auth.signInAnonymously();
  }

  Future<fb.UserCredential> signInWithEmail({
    required String email,
    required String password,
  }) {
    return _auth.signInWithEmailAndPassword(email: email, password: password);
  }

  /// Creates the Firebase Auth account, then the matching `users/{uid}`
  /// profile doc in the same call - isSuperAdmin: false and an empty
  /// tournamentRoles map, always. firestore.rules independently enforces
  /// this too (a self-write can't set isSuperAdmin true or pre-fill roles),
  /// so this isn't the only thing standing between a new account and
  /// elevated access - just the normal path there.
  Future<fb.UserCredential> registerWithEmail({
    required String email,
    required String password,
    required String displayName,
  }) async {
    final credential = await _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
    final uid = credential.user!.uid;
    final profile = AppUser(
      uid: uid,
      email: email,
      displayName: displayName,
      isSuperAdmin: false,
      tournamentRoles: const {},
    );
    await _firestore.collection('users').doc(uid).set(profile.initialFirestoreDoc());
    return credential;
  }

  Future<void> sendPasswordReset(String email) {
    return _auth.sendPasswordResetEmail(email: email);
  }

  Future<void> signOut() => _auth.signOut();

  /// One-off fetch, used e.g. right after sign-in.
  Future<AppUser?> fetchUserProfile(String uid) async {
    final doc = await _firestore.collection('users').doc(uid).get();
    if (!doc.exists) return null;
    return AppUser.fromFirestore(uid, doc.data()!);
  }

  /// Live stream, used by the router redirect and any screen that needs to
  /// react immediately if an admin changes this user's role.
  Stream<AppUser?> watchUserProfile(String uid) {
    return _firestore.collection('users').doc(uid).snapshots().map(
          (doc) => doc.exists ? AppUser.fromFirestore(uid, doc.data()!) : null,
        );
  }
}
