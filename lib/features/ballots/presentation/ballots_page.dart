import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/loading_view.dart';
import '../../auth/application/auth_providers.dart';
import '../../participants/application/participants_providers.dart';
import '../../participants/domain/team.dart';
import '../application/ballot_providers.dart';
import '../domain/ballot.dart';

class BallotsPage extends ConsumerWidget {
  const BallotsPage({
    super.key,
    required this.tournamentId,
    required this.roundId,
    required this.debateId,
  });

  final String tournamentId;
  final String roundId;
  final String debateId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ballotsAsync = ref.watch(ballotListProvider((tournamentId, roundId, debateId)));
    final teams = ref.watch(teamListProvider(tournamentId)).valueOrNull ?? const <Team>[];
    final teamsById = {for (final t in teams) t.id: t};
    final profile = ref.watch(currentUserProfileProvider).valueOrNull;
    final canManage = profile?.isAdminOf(tournamentId) ?? false;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/admin/tournaments/$tournamentId/draw/$roundId'),
        ),
        title: const Text('Ballots'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.go(
          '/admin/tournaments/$tournamentId/draw/$roundId/ballot/$debateId/new',
        ),
        icon: const Icon(Icons.add),
        label: const Text('Submit ballot'),
      ),
      body: ballotsAsync.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView(message: 'Could not load ballots.\n$error'),
        data: (ballots) {
          if (ballots.isEmpty) {
            return const Center(child: Text('No ballots submitted for this room yet.'));
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
            itemCount: ballots.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final ballot = ballots[index];
              final winner = ballot.teamScores.where((t) => t.win).map(
                    (t) => teamsById[t.teamId]?.reference ?? 'Unknown',
                  );
              return Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  title: Text('Ballot ${index + 1}'),
                  subtitle: Text(
                    winner.isEmpty
                        ? 'No winner recorded'
                        : 'Winner: ${winner.join(", ")}'
                            '${ballot.discarded ? " \u00b7 Discarded" : ""}',
                  ),
                  trailing: canManage
                      ? FilterChip(
                          label: Text(ballot.confirmed ? 'Confirmed' : 'Confirm'),
                          selected: ballot.confirmed,
                          onSelected: ballot.confirmed
                              ? null
                              : (_) => _confirm(ref, ballots, ballot),
                        )
                      : (ballot.confirmed ? const Chip(label: Text('Confirmed')) : null),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _confirm(WidgetRef ref, List<Ballot> allBallots, Ballot toConfirm) async {
    final repository = ref.read(ballotRepositoryProvider);
    // Only one ballot should be the official result for a debate - unconfirm
    // any sibling that was previously marked confirmed before confirming
    // this one, so standings never sum two "confirmed" ballots for the
    // same room.
    for (final other in allBallots) {
      if (other.id != toConfirm.id && other.confirmed) {
        await repository.setConfirmed(
          tournamentId: tournamentId,
          roundId: roundId,
          debateId: debateId,
          ballotId: other.id,
          confirmed: false,
        );
      }
    }
    await repository.setConfirmed(
      tournamentId: tournamentId,
      roundId: roundId,
      debateId: debateId,
      ballotId: toConfirm.id,
      confirmed: true,
    );
  }
}
