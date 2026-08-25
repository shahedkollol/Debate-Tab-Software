import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/loading_view.dart';
import '../../tournaments/application/tournament_providers.dart';
import '../../tournaments/domain/tournament.dart';

/// Public tab site landing page: no sign-in required, and nothing here needs
/// one - firestore.rules makes tournament metadata world-readable so a link
/// can be handed to competitors without an account.
class PublicHomePage extends ConsumerWidget {
  const PublicHomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tournamentsAsync = ref.watch(tournamentListProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tournaments'),
        actions: [
          TextButton.icon(
            onPressed: () => context.go('/login'),
            icon: const Icon(Icons.login),
            label: const Text('Tab team sign in'),
          ),
        ],
      ),
      body: tournamentsAsync.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView(message: 'Could not load tournaments.\n$error'),
        data: (tournaments) {
          if (tournaments.isEmpty) {
            return const Center(child: Text('No tournaments have been published yet.'));
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: tournaments.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final tournament = tournaments[index];
              return Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  title: Text(tournament.name),
                  subtitle: Text(tournament.format.label),
                  trailing: const Icon(Icons.chevron_right),
                  // Slug, not id: this is the URL people paste into a group
                  // chat, so it should read like a name.
                  onTap: () => context.go('/public/${tournament.slug}'),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
