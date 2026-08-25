import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';

import 'app.dart';
import 'core/widgets/startup_error_app.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Path URLs instead of go_router's default `/#/route` hash form. This app's
  // whole distribution model is links handed to people who have no account -
  // a judge's private ballot URL, a public draw pasted into a group chat - and
  // `/#/judge/...` both looks broken and breaks when anything strips the
  // fragment. firebase.json already rewrites `**` to /index.html, which is the
  // server-side half of this and exists for no other reason.
  //
  // No-op off the web (flutter_web_plugins ships a non-web implementation), so
  // this needs no platform guard. Must run before runApp, since the router
  // reads the initial location from the URL on first build.
  usePathUrlStrategy();

  // Guarded, not bare. An exception thrown out of main() means runApp is never
  // reached and the app renders a blank white window - no message, no spinner,
  // nothing, with the reason visible only in the browser's dev console. That
  // failure mode is indistinguishable from a build so broken it produced no
  // output, and the overwhelmingly common cause is mundane: the placeholder
  // firebase_options.dart is still in place because `flutterfire configure`
  // hasn't been run. Render the reason instead of a white void.
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (error, stackTrace) {
    debugPrint('Firebase initialization failed: $error');
    debugPrintStack(stackTrace: stackTrace);
    runApp(StartupErrorApp(error: error));
    return;
  }

  runApp(const ProviderScope(child: DebateTabApp()));
}
