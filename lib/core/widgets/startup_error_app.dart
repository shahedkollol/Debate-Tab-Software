import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Shown in place of the real app when Firebase initialization fails.
///
/// Exists because the alternative is a **blank white window**: `main()` awaits
/// `Firebase.initializeApp` before `runApp`, so anything thrown there means
/// nothing ever mounts. On web the only trace is a line in the browser's dev
/// console, which makes a merely *unconfigured* app look identical to a badly
/// broken one — and that costs far more debugging time than this widget costs
/// to maintain.
///
/// Deliberately depends on nothing but Material and the theme: no Riverpod, no
/// router, no Firebase. Each of those is either unavailable at this point or is
/// the thing that just failed.
class StartupErrorApp extends StatelessWidget {
  const StartupErrorApp({super.key, required this.error});

  final Object error;

  /// True when this is the placeholder `firebase_options.dart` still in place
  /// rather than a real connection failure — by far the most common cause, and
  /// the one with a precise fix, so it gets its own message instead of being
  /// lumped in with "something went wrong".
  bool get _notConfigured =>
      error.toString().contains('firebase_options.dart is a placeholder');

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Debate Tab App',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            _notConfigured
                                ? Icons.settings_outlined
                                : Icons.cloud_off_outlined,
                            color: Theme.of(context).colorScheme.error,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _notConfigured
                                  ? 'Firebase is not connected yet'
                                  : "Couldn't reach Firebase",
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      if (_notConfigured)
                        const _NotConfiguredHelp()
                      else
                        const _InitFailedHelp(),
                      const SizedBox(height: 20),
                      Text(
                        'Error reported',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      const SizedBox(height: 6),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: SelectableText(
                          error.toString(),
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NotConfiguredHelp extends StatelessWidget {
  const _NotConfiguredHelp();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'lib/firebase_options.dart is still the placeholder committed with '
          'the project. It has no API keys in it, so there is nothing to '
          'connect to. Generate the real one:',
        ),
        SizedBox(height: 12),
        _Command('dart pub global activate flutterfire_cli'),
        _Command('flutterfire configure'),
        SizedBox(height: 12),
        Text(
          'Pick your Firebase project and select Android + Web. That rewrites '
          'firebase_options.dart with real values. Then stop the app and run '
          'it again — a hot reload will not pick this up, because it happens '
          'before the first frame.',
        ),
        SizedBox(height: 12),
        Text(
          'While you are in the Firebase console, Authentication → Sign-in '
          'method needs both Email/Password and Anonymous enabled, and '
          'Firestore Database has to be created. See README.md, Setup.',
        ),
      ],
    );
  }
}

class _InitFailedHelp extends StatelessWidget {
  const _InitFailedHelp();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'firebase_options.dart has real values, but the connection failed. '
          'Usual causes, most likely first:',
        ),
        SizedBox(height: 10),
        _Bullet('No internet connection, or a proxy blocking googleapis.com.'),
        _Bullet(
          'The Firebase project was deleted, or firebase_options.dart points '
          'at a different project than the one you configured.',
        ),
        _Bullet(
          'Firestore Database has not been created in the console yet — the '
          'project exists but has no database.',
        ),
        SizedBox(height: 10),
        Text('Re-running `flutterfire configure` fixes the middle two.'),
      ],
    );
  }
}

class _Command extends StatelessWidget {
  const _Command(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(6),
        ),
        child: SelectableText(
          text,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
        ),
      ),
    );
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('•  '),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}
