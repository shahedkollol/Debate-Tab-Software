import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/loading_view.dart';
import '../../auth/application/auth_providers.dart';
import '../../participants/application/participants_providers.dart';
import '../../participants/domain/team.dart';
import '../../tournaments/application/tournament_providers.dart';
import '../../tournaments/domain/tournament.dart';
import '../../venues/application/venue_providers.dart';
import '../../venues/domain/venue.dart';
import '../application/draw_providers.dart';
import '../domain/debate.dart';
import '../domain/debate_side.dart';
import '../domain/round.dart';

class DrawPage extends ConsumerWidget {
  const DrawPage({super.key, required this.tournamentId, required this.roundId});

  final String tournamentId;
  final String roundId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roundAsync = ref.watch(roundByIdProvider((tournamentId, roundId)));
    final tournamentAsync = ref.watch(tournamentByIdProvider(tournamentId));
    final debatesAsync = ref.watch(debateListProvider((tournamentId, roundId)));
    final teamsAsync = ref.watch(teamListProvider(tournamentId));
    final profile = ref.watch(currentUserProfileProvider).valueOrNull;
    final canManage = profile?.isAdminOf(tournamentId) ?? false;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/admin/tournaments/$tournamentId/draw'),
        ),
        title: roundAsync.when(
          data: (round) => Text(round?.name ?? 'Draw'),
          loading: () => const Text('Draw'),
          error: (_, __) => const Text('Draw'),
        ),
      ),
      body: roundAsync.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView(message: 'Could not load this round.\n$error'),
        data: (round) {
          if (round == null) return const Center(child: Text('This round no longer exists.'));

          return tournamentAsync.when(
            loading: () => const LoadingView(),
            error: (error, _) => ErrorView(message: 'Could not load the tournament.\n$error'),
            data: (tournament) {
              if (tournament == null) {
                return const Center(child: Text('Tournament not found.'));
              }

              return debatesAsync.when(
                loading: () => const LoadingView(),
                error: (error, _) => ErrorView(message: 'Could not load the draw.\n$error'),
                data: (debates) {
                  final teams = teamsAsync.valueOrNull ?? const <Team>[];
                  final teamsById = {for (final t in teams) t.id: t};
                  final venues = ref.watch(venueListProvider(tournamentId)).valueOrNull ??
                      const <Venue>[];
                  final venuesById = {for (final v in venues) v.id: v};

                  return Column(
                    children: [
                      if (canManage)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              FilledButton.icon(
                                onPressed: () =>
                                    _generate(context, ref, round, tournament.format),
                                icon: const Icon(Icons.shuffle),
                                label: Text(
                                  debates.isEmpty ? 'Generate draw' : 'Regenerate draw',
                                ),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => context.go(
                                  '/admin/tournaments/$tournamentId/draw/$roundId/availability',
                                ),
                                icon: const Icon(Icons.event_available_outlined),
                                label: const Text('Availability'),
                              ),
                              if (debates.isNotEmpty)
                                OutlinedButton.icon(
                                  onPressed: () => context.go(
                                    '/admin/tournaments/$tournamentId/draw/$roundId/allocate',
                                  ),
                                  icon: const Icon(Icons.gavel_outlined),
                                  label: const Text('Allocate'),
                                ),
                            ],
                          ),
                        ),
                      Expanded(
                        child: debates.isEmpty
                            ? const Center(child: Text('No draw generated for this round yet.'))
                            : ListView.separated(
                                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                                itemCount: debates.length,
                                separatorBuilder: (_, __) => const SizedBox(height: 8),
                                itemBuilder: (context, index) {
                                  final debate = debates[index];
                                  return _DebateCard(
                                    debate: debate,
                                    teamsById: teamsById,
                                    venuesById: venuesById,
                                    canManage: canManage,
                                    onEdit: () =>
                                        _editDebate(context, ref, debate, teams, venues),
                                    onTap: () => context.go(
                                      '/admin/tournaments/$tournamentId/draw/$roundId/ballot/${debate.id}',
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
                  );
                },
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _generate(
    BuildContext context,
    WidgetRef ref,
    Round round,
    TournamentFormat format,
  ) async {
    // Captured before the first await: showing a snackbar needs a messenger,
    // and looking one up from `context` after an async gap risks doing so on
    // a context that's already been disposed.
    final messenger = ScaffoldMessenger.of(context);

    if (round.drawGenerated) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Regenerate draw?'),
          content: const Text(
            'This replaces every room currently drawn for this round, including any '
            'manual changes already made, and discards any ballots entered against '
            'those rooms. This cannot be undone.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Regenerate'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    final result = await ref.read(drawServiceProvider).generateDraw(
          tournamentId: tournamentId,
          round: round,
          format: format,
        );

    messenger.showSnackBar(
      SnackBar(
        content: Text(
          result.hasWarnings
              ? 'Draw generated with ${result.rooms.where((r) => r.warnings.isNotEmpty).length} '
                  'room(s) needing a manual look - see the warning icons below.'
              : 'Draw generated with no conflicts.',
        ),
      ),
    );
  }

  Future<void> _editDebate(
    BuildContext context,
    WidgetRef ref,
    Debate debate,
    List<Team> allTeams,
    List<Venue> allVenues,
  ) async {
    final selections = <String, String>{
      for (final entry in debate.teams) entry.side.name: entry.teamId,
    };
    var venueId = debate.venueId;

    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) {
          return AlertDialog(
            title: const Text('Edit room'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final entry in debate.teams)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: DropdownButtonFormField<String>(
                        initialValue: selections[entry.side.name],
                        decoration: InputDecoration(labelText: entry.side.shortLabel),
                        items: allTeams
                            .map((t) => DropdownMenuItem(value: t.id, child: Text(t.reference)))
                            .toList(),
                        onChanged: (value) {
                          if (value != null) {
                            setState(() => selections[entry.side.name] = value);
                          }
                        },
                      ),
                    ),
                  // Nullable on purpose: a room with no venue yet is a real
                  // state (more rooms than venues), so "No venue" has to be
                  // selectable rather than only being an initial blank.
                  DropdownButtonFormField<String?>(
                    initialValue: allVenues.any((v) => v.id == venueId) ? venueId : null,
                    decoration: const InputDecoration(labelText: 'Venue'),
                    items: [
                      const DropdownMenuItem<String?>(value: null, child: Text('No venue')),
                      for (final venue in allVenues)
                        DropdownMenuItem<String?>(value: venue.id, child: Text(venue.name)),
                    ],
                    onChanged: (value) => setState(() => venueId = value),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    );

    if (saved != true) return;

    final updatedTeams = [
      for (final entry in debate.teams)
        DebateTeamEntry(teamId: selections[entry.side.name]!, side: entry.side),
    ];
    await ref.read(debateRepositoryProvider).update(
          tournamentId,
          debate.copyWith(
            teams: updatedTeams,
            venueId: venueId,
            clearVenue: venueId == null,
          ),
        );
  }
}

class _DebateCard extends StatelessWidget {
  const _DebateCard({
    required this.debate,
    required this.teamsById,
    required this.venuesById,
    required this.canManage,
    required this.onEdit,
    required this.onTap,
  });

  final Debate debate;
  final Map<String, Team> teamsById;
  final Map<String, Venue> venuesById;
  final bool canManage;
  final VoidCallback onEdit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final details = [
      if (debate.venueId != null) venuesById[debate.venueId]?.name ?? 'Unknown venue',
      if (debate.bracket != null) 'Bracket: ${debate.bracket} points',
    ];

    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        onTap: onTap,
        title: Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final entry in debate.teams)
              Chip(
                label: Text(
                  '${entry.side.shortLabel}: ${teamsById[entry.teamId]?.reference ?? "Unknown team"}',
                ),
              ),
          ],
        ),
        subtitle: details.isEmpty ? null : Text(details.join('  -  ')),
        trailing: canManage
            ? IconButton(icon: const Icon(Icons.edit_outlined), onPressed: onEdit)
            : null,
      ),
    );
  }
}
