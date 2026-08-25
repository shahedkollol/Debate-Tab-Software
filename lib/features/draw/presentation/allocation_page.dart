import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/loading_view.dart';
import '../../adjudicators/application/adjudicator_providers.dart';
import '../../adjudicators/domain/adjudicator.dart';
import '../../availability/application/availability_providers.dart';
import '../../availability/domain/round_availability.dart';
import '../../participants/application/participants_providers.dart';
import '../../participants/domain/team.dart';
import '../application/draw_providers.dart';
import '../domain/allocation_helper.dart';
import '../domain/allocation_service.dart';
import '../domain/debate.dart';

class AllocationPage extends ConsumerWidget {
  const AllocationPage({super.key, required this.tournamentId, required this.roundId});

  final String tournamentId;
  final String roundId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final debatesAsync = ref.watch(debateListProvider((tournamentId, roundId)));
    final adjudicatorsAsync = ref.watch(adjudicatorListProvider(tournamentId));
    final teamsAsync = ref.watch(teamListProvider(tournamentId));
    // Availability is a convenience here, not a gate: if it hasn't loaded
    // yet, treat everyone as present rather than blocking the whole page on
    // one small doc.
    final availability = ref.watch(roundAvailabilityProvider((tournamentId, roundId))).valueOrNull ??
        RoundAvailability(tournamentId: tournamentId, roundId: roundId);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/admin/tournaments/$tournamentId/draw/$roundId'),
        ),
        title: const Text('Allocate adjudicators'),
      ),
      body: debatesAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(message: 'Could not load the draw.\n$e'),
        data: (debates) {
          if (debates.isEmpty) {
            return const Center(child: Text('Generate a draw for this round first.'));
          }
          return adjudicatorsAsync.when(
            loading: () => const LoadingView(),
            error: (e, _) => ErrorView(message: 'Could not load adjudicators.\n$e'),
            data: (adjudicators) {
              return teamsAsync.when(
                loading: () => const LoadingView(),
                error: (e, _) => ErrorView(message: 'Could not load teams.\n$e'),
                data: (teams) {
                  final teamsById = {for (final t in teams) t.id: t};
                  final adjudicatorsById = {for (final a in adjudicators) a.id: a};
                  final absent = adjudicators
                      .where((a) => !availability.isAdjudicatorAvailable(a.id))
                      .toList();

                  return Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: FilledButton.icon(
                          onPressed: adjudicators.isEmpty
                              ? null
                              : () => _autoAllocate(
                                    ref,
                                    debates,
                                    adjudicators,
                                    teamsById,
                                    availability.unavailableAdjudicatorIds,
                                  ),
                          icon: const Icon(Icons.auto_awesome),
                          label: const Text('Auto-allocate chairs'),
                        ),
                      ),
                      if (absent.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.secondaryContainer,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${absent.length} adjudicator${absent.length == 1 ? "" : "s"} '
                              'marked unavailable this round and will be skipped: '
                              '${absent.map((a) => a.name).join(", ")}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ),
                      Expanded(
                        child: ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                          itemCount: debates.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final debate = debates[index];
                            return _RoomAllocationCard(
                              tournamentId: tournamentId,
                              debate: debate,
                              teamsById: teamsById,
                              adjudicators: adjudicators,
                              adjudicatorsById: adjudicatorsById,
                              availability: availability,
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

  Future<void> _autoAllocate(
    WidgetRef ref,
    List<Debate> debates,
    List<Adjudicator> adjudicators,
    Map<String, Team> teamsById,
    Set<String> unavailableAdjudicatorIds,
  ) async {
    final updated = const AllocationService().autoAllocateChairs(
      debates: debates,
      adjudicators: adjudicators,
      teamsById: teamsById,
      unavailableAdjudicatorIds: unavailableAdjudicatorIds,
    );
    final repository = ref.read(debateRepositoryProvider);
    for (final debate in updated) {
      await repository.update(tournamentId, debate);
    }
  }
}

class _RoomAllocationCard extends ConsumerWidget {
  const _RoomAllocationCard({
    required this.tournamentId,
    required this.debate,
    required this.teamsById,
    required this.adjudicators,
    required this.adjudicatorsById,
    required this.availability,
  });

  final String tournamentId;
  final Debate debate;
  final Map<String, Team> teamsById;
  final List<Adjudicator> adjudicators;
  final Map<String, Adjudicator> adjudicatorsById;
  final RoundAvailability availability;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final entry in debate.teams)
                  Text(
                    teamsById[entry.teamId]?.reference ?? 'Unknown',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (debate.panel.isEmpty)
              Text('No panel assigned', style: Theme.of(context).textTheme.bodySmall)
            else
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final entry in debate.panel)
                    InputChip(
                      label: Text(
                        '${entry.role.label}: ${adjudicatorsById[entry.adjudicatorId]?.name ?? "Unknown"}',
                      ),
                      onPressed: () => _changeRole(ref, entry),
                      onDeleted: () => _remove(ref, entry),
                    ),
                ],
              ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => _showAddDialog(context, ref),
                icon: const Icon(Icons.person_add_alt_1, size: 18),
                label: const Text('Add adjudicator'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _saveDebate(WidgetRef ref, Debate updated) {
    return ref.read(debateRepositoryProvider).update(tournamentId, updated);
  }

  Future<void> _remove(WidgetRef ref, DebateAdjudicatorEntry entry) {
    final updatedPanel =
        debate.panel.where((p) => p.adjudicatorId != entry.adjudicatorId).toList();
    return _saveDebate(ref, debate.copyWith(panel: updatedPanel));
  }

  Future<void> _changeRole(WidgetRef ref, DebateAdjudicatorEntry entry) async {
    const roles = AdjudicatorRole.values;
    final nextIndex = (roles.indexOf(entry.role) + 1) % roles.length;
    final updatedPanel = [
      for (final p in debate.panel)
        if (p.adjudicatorId == entry.adjudicatorId)
          DebateAdjudicatorEntry(adjudicatorId: p.adjudicatorId, role: roles[nextIndex])
        else
          p,
    ];
    await _saveDebate(ref, debate.copyWith(panel: updatedPanel));
  }

  Future<void> _showAddDialog(BuildContext context, WidgetRef ref) async {
    const checker = AllocationConflictChecker();
    final alreadyOnPanel = debate.panel.map((p) => p.adjudicatorId).toSet();
    // Unavailable adjudicators are listed but sunk to the bottom and labelled,
    // not hidden: an admin who knows someone turned up after all should be
    // able to place them without first going back to edit availability.
    final candidates = adjudicators.where((a) => !alreadyOnPanel.contains(a.id)).toList()
      ..sort((a, b) {
        final aOut = availability.isAdjudicatorAvailable(a.id) ? 0 : 1;
        final bOut = availability.isAdjudicatorAvailable(b.id) ? 0 : 1;
        return aOut != bOut ? aOut.compareTo(bOut) : a.name.compareTo(b.name);
      });

    final selected = await showDialog<Adjudicator>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add adjudicator'),
        content: SizedBox(
          width: 360,
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final candidate in candidates)
                Builder(
                  builder: (context) {
                    final conflict = checker.checkConflict(
                      candidate: candidate,
                      debate: debate,
                      teamsById: teamsById,
                      adjudicatorsById: adjudicatorsById,
                    );
                    final unavailable = !availability.isAdjudicatorAvailable(candidate.id);
                    final notes = [
                      if (unavailable) 'Marked unavailable this round',
                      if (conflict == ConflictLevel.direct)
                        'Direct conflict'
                      else if (conflict == ConflictLevel.institutional)
                        'Institutional conflict',
                    ];
                    return ListTile(
                      leading: Icon(
                        unavailable ? Icons.event_busy : Icons.circle,
                        size: unavailable ? 16 : 12,
                        color: switch (conflict) {
                          ConflictLevel.direct => Colors.red,
                          ConflictLevel.institutional => Colors.orange,
                          ConflictLevel.none =>
                            unavailable ? Theme.of(context).disabledColor : Colors.transparent,
                        },
                      ),
                      title: Text(
                        candidate.name,
                        style: unavailable
                            ? TextStyle(color: Theme.of(context).disabledColor)
                            : null,
                      ),
                      subtitle: notes.isNotEmpty
                          ? Text(notes.join(' - '), style: const TextStyle(fontSize: 11))
                          : null,
                      onTap: () => Navigator.of(context).pop(candidate),
                    );
                  },
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );

    if (selected == null) return;

    final role = debate.panel.isEmpty ? AdjudicatorRole.chair : AdjudicatorRole.panellist;
    final updatedPanel = [
      ...debate.panel,
      DebateAdjudicatorEntry(adjudicatorId: selected.id, role: role),
    ];
    await _saveDebate(ref, debate.copyWith(panel: updatedPanel));
  }
}
