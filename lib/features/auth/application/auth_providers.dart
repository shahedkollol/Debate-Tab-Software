import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/auth_repository.dart';
import '../domain/app_user.dart';

// --- Firebase SDK instances --------------------------------------------

final firebaseAuthProvider = Provider<fb.FirebaseAuth>((ref) {
  return fb.FirebaseAuth.instance;
});

final firestoreProvider = Provider<FirebaseFirestore>((ref) {
  return FirebaseFirestore.instance;
});

// --- Repository -----------------------------------------------------------

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(ref.watch(firebaseAuthProvider), ref.watch(firestoreProvider));
});

// --- Derived auth state -----------------------------------------------

/// Raw Firebase auth state: null when signed out, a User once signed in -
/// **including the anonymous sessions `PublicSessionGate` creates**, which is
/// why almost nothing should watch this directly. Watch
/// [registeredUserProvider] instead unless you specifically care whether a
/// Firestore-authorized session of any kind exists.
final authStateChangesProvider = StreamProvider<fb.User?>((ref) {
  return ref.watch(authRepositoryProvider).authStateChanges();
});

/// Auth state with anonymous sessions flattened to null: "is a real account
/// signed in?"
///
/// An anonymous session exists purely so `firestore.rules` can require
/// `isSignedIn()` on tournament structure instead of `allow read: if true`. It
/// carries no identity and has no `users/{uid}` profile, so treating it as
/// signed in would be wrong in both directions: a visitor who once opened
/// `/public` would afterwards be bounced away from `/login` as "already signed
/// in", and the router would try to route them by a profile that will never
/// arrive.
///
/// Loading and error states pass through unchanged, so this is a drop-in
/// replacement for [authStateChangesProvider] at every call site that was
/// asking the "real account?" question.
final registeredUserProvider = Provider<AsyncValue<fb.User?>>((ref) {
  return ref.watch(authStateChangesProvider).whenData(
        (user) => (user == null || user.isAnonymous) ? null : user,
      );
});

/// The signed-in user's app-level profile (role, tournament, etc.), kept
/// live so a role change by an admin takes effect without a re-login.
/// This is what `app_router.dart` reads to decide where to send someone.
///
/// Keyed off [registeredUserProvider], so an anonymous session resolves to
/// null without attempting the read. That isn't just an optimization: the
/// `users` rules require `isRegistered()`, so a `users/{anonymousUid}` listen
/// would be denied and surface as a permission error on the public site.
final currentUserProfileProvider = StreamProvider<AppUser?>((ref) {
  final firebaseUser = ref.watch(registeredUserProvider).valueOrNull;
  if (firebaseUser == null) return Stream.value(null);
  return ref.watch(authRepositoryProvider).watchUserProfile(firebaseUser.uid);
});
