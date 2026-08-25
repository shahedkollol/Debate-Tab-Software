import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/loading_view.dart';
import '../application/auth_providers.dart';

/// Wraps the routes that nobody signs in to reach - the public tab site and
/// the `/judge/{id}/{token}` portal - and makes sure a Firebase session of
/// *some* kind exists before their first Firestore read.
///
/// Why this exists: `firestore.rules` used to say `allow read: if true` on
/// rounds, debates, motions, teams and the rest of the tournament structure,
/// purely because these two flows had no session to check. They now require
/// `isSignedIn()`, and this widget is what satisfies it - it signs the visitor
/// in anonymously.
///
/// Be clear about what that does and doesn't buy, because it is easy to
/// overstate: an anonymous session is not an identity and not a permission.
/// The web API key needed to mint one is embedded in the client and public, so
/// a determined scraper can still get a token. What changed is that reading the
/// database now takes a Firebase client handshake rather than a bare
/// unauthenticated REST GET, and that `isRegistered()` can now be spelled
/// separately from "has a session" - which is what keeps ballots and feedback
/// out of anonymous reach. **App Check** is the piece that would make this a
/// real boundary; see the note on the `debates` rule.
///
/// The gate deliberately does *not* redirect or show a login prompt when
/// sign-in fails. A tab site that says "couldn't connect, retry" is a better
/// outcome for a spectator than one that bounces them to a login form they
/// have no account for.
class PublicSessionGate extends ConsumerStatefulWidget {
  const PublicSessionGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<PublicSessionGate> createState() => _PublicSessionGateState();
}

class _PublicSessionGateState extends ConsumerState<PublicSessionGate> {
  bool _signingIn = false;
  Object? _error;

  Future<void> _ensureSession() async {
    if (_signingIn) return;
    _signingIn = true;
    try {
      // Repository-side no-op if a session already exists, which is what stops
      // an admin visiting /public from being silently swapped onto a throwaway
      // anonymous uid.
      await ref.read(authRepositoryProvider).ensureAnonymousSession();
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      _signingIn = false;
    }
  }

  void _retry() {
    setState(() => _error = null);
    // No explicit _ensureSession() call: clearing the error rebuilds, the
    // stream is still reporting null, and build starts a fresh attempt.
  }

  @override
  Widget build(BuildContext context) {
    // authStateChangesProvider, not registeredUserProvider: here the question
    // really is "does any session exist", and an anonymous one is the answer
    // we are hoping for.
    final authState = ref.watch(authStateChangesProvider);

    return authState.when(
      // Firebase restoring a persisted session. Waiting matters on web, where
      // currentUser is null for a moment before persistence resolves - signing
      // in during that window would race the restore and could replace a real
      // account with an anonymous one.
      loading: () => const Scaffold(body: LoadingView()),
      error: (error, _) => Scaffold(
        body: ErrorView(message: 'Could not reach the tournament server.\n$error'),
      ),
      data: (fb.User? user) {
        if (user != null) return widget.child;

        if (_error != null) {
          return Scaffold(
            body: ErrorView(
              message: 'Could not start a session for the public site.\n'
                  'If this keeps happening, anonymous sign-in may be disabled '
                  'for this Firebase project.\n$_error',
              onRetry: _retry,
            ),
          );
        }

        // Signed out, no error yet: start a session. Scheduled off the frame
        // because build must stay side-effect free - calling setState (via the
        // catch above) during build would throw. _signingIn keeps repeated
        // builds from stacking sign-in calls.
        Future.microtask(_ensureSession);
        return const Scaffold(body: LoadingView());
      },
    );
  }
}
