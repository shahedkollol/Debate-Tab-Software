import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/loading_view.dart';
import '../../adjudicators/application/adjudicator_providers.dart';
import '../../auth/application/auth_providers.dart';
import '../../draw/application/draw_providers.dart';
import '../../participants/application/participants_providers.dart';
import '../../participants/domain/team.dart';
import '../../venues/application/venue_providers.dart';
import '../application/availability_providers.dart';
import '../domain/round_availability.dart';

/// One round's availability, three tabs deep (Teams / Adjudicators /
/// Venues). Every row defaults to available - see the note on
/// RoundAvailability for why that direction was chosen.
class AvailabilityPage extends ConsumerWidget {
  const AvailabilityPage({super.key, required this.tournamentId, required this.roundId});

  final String tournamentId;
  final String roundId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roundAsync = ref.watch(roundByIdProvider((tournamentId, roundId)));
    final availabilityAsync = ref.watch(roundAvailabilityProvider((tournamentId, roundId)));
    final profile = ref.watch(currentUserProfileProvider).valueOrNull;
    final canManage = profile?.isAdminOf(tournamentId) ?? false;

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => context.go('/admin/tournaments/$tournamentId/draw/$roundId'),
          ),
          title: roundAsync.when(
            data: (round) => Text('Availability · ${round?.name ?? ""}'.trim()),
            loading: () => const Text('Availability'),
            error: (_, __) => const Text('Availability'),
          ),
          actions: [
            if (canManage)
              IconButton(
                icon: const Icon(Icons.content_copy_outlined),
                tooltip: 'Copy from another round',
                onPressed: () => _copyFromRound(context, ref),
              ),
          ],
          bottom: const TabBar(
            tabs: [Tab(text: 'Teams'), Tab(text: 'Adjudicators'), Tab(text: 'Venues')],
          ),
        ),
        body: availabilityAsync.when(
          loading: () => const LoadingView(),
          error: (error, _) => ErrorView(message: 'Could not load availability.\n$error'),
          data: (availability) {
            return Column(
              children: [
                if (!availability.isEveryoneAvailable)
                  Material(
                    color: Theme.of(context).colorScheme.secondaryContainer,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      child: Row(
                        children: [
                          const Icon(Icons.info_outline, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${availability.absenceCount} marked unavailable for this round. '
                              'Generating the draw or allocating adjudicators will skip them.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                Expanded(
                  child: TabBarView(
                    children: [
                      _TeamsTab(
                        tournamentId: tournamentId,
                        availability: availability,
                        canManage: canManage,
                      ),
                      _AdjudicatorsTab(
                        tournamentId: tournamentId,
                        availability: availability,
                        canManage: canManage,
                      ),
                      _VenuesTab(
                        tournamentId: tournamentId,
                        availability: availability,
                        canManage: canManage,
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _copyFromRound(BuildContext context, WidgetRef ref) async {
    final rounds = ref.read(roundListProvider(tournamentId)).valueOrNull ?? const [];
    final others = rounds.where((r) => r.id != roundId).toList();
    if (others.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('There is no other round to copy from yet.')),
      );
      return;
    }

    final sourceId = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Copy availability from'),
        children: [
          for (final round in others)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(round.id),
              child: Text(round.name),
            ),
        ],
      ),
    );
    if (sourceId == null) return;

    await ref.read(availabilityRepositoryProvider).copyForward(
          tournamentId: tournamentId,
          fromRoundId: sourceId,
          toRoundId: roundId,
        );
  }
}

/// Shared row rendering for all three tabs - the only thing that differs
/// between them is which id set a toggle writes into.
class _AvailabilityList extends ConsumerWidget {
  const _AvailabilityList({
    required this.availability,
    required this.kind,
    required this.entries,
    required this.canManage,
    required this.emptyMessage,
    required this.icon,
  });

  final RoundAvailability availability;
  final AvailabilityKind kind;

  /// (id, title, subtitle) per row.
  final List<(String, String, String?)> entries;
  final bool canManage;
  final String emptyMessage;
  final IconData icon;

  Set<String> get _unavailable {
    switch (kind) {
      case AvailabilityKind.team:
        return availability.unavailableTeamIds;
      case AvailabilityKind.adjudicator:
        return availability.unavailableAdjudicatorIds;
      case AvailabilityKind.venue:
        return availability.unavailableVenueIds;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (entries.isEmpty) return Center(child: Text(emptyMessage));

    final unavailable = _unavailable;
    final availableCount = entries.length - entries.where((e) => unavailable.contains(e.$1)).length;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '$availableCount of ${entries.length} available',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              if (canManage) ...[
                TextButton(
                  onPressed: unavailable.isEmpty ? null : () => _setAll(ref, available: true),
                  child: const Text('All in'),
                ),
                TextButton(
                  onPressed: availableCount == 0 ? null : () => _setAll(ref, available: false),
                  child: const Text('All out'),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
            itemCount: entries.length,
            itemBuilder: (context, index) {
              final (id, title, subtitle) = entries[index];
              final isAvailable = !unavailable.contains(id);
              return SwitchListTile(
                secondary: Icon(
                  icon,
                  color: isAvailable ? null : Theme.of(context).disabledColor,
                ),
                title: Text(title),
                subtitle: subtitle == null ? null : Text(subtitle),
                value: isAvailable,
                onChanged: canManage ? (value) => _toggle(ref, id, value) : null,
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _toggle(WidgetRef ref, String id, bool available) {
    return ref.read(availabilityRepositoryProvider).save(
          availability.withAvailability(kind: kind, id: id, available: available),
        );
  }

  Future<void> _setAll(WidgetRef ref, {required bool available}) {
    var next = availability;
    for (final entry in entries) {
      next = next.withAvailability(kind: kind, id: entry.$1, available: available);
    }
    return ref.read(availabilityRepositoryProvider).save(next);
  }
}

class _TeamsTab extends ConsumerWidget {
  const _TeamsTab({
    required this.tournamentId,
    required this.availability,
    required this.canManage,
  });

  final String tournamentId;
  final RoundAvailability availability;
  final bool canManage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final teamsAsync = ref.watch(teamListProvider(tournamentId));

    return teamsAsync.when(
      loading: () => const LoadingView(),
      error: (error, _) => ErrorView(message: 'Could not load teams.\n$error'),
      data: (teams) {
        // Bye teams are never drawn in the first place (see DrawService), so
        // showing an availability toggle for one would be misleading.
        final drawable = teams.where((t) => t.type != TeamType.bye).toList();
        return _AvailabilityList(
          availability: availability,
          kind: AvailabilityKind.team,
          canManage: canManage,
          icon: Icons.groups_outlined,
          emptyMessage: 'No teams registered yet.',
          entries: [
            for (final team in drawable)
              (
                team.id,
                team.reference,
                team.type == TeamType.normal ? null : team.type.label,
              ),
          ],
        );
      },
    );
  }
}

class _AdjudicatorsTab extends ConsumerWidget {
  const _AdjudicatorsTab({
    required this.tournamentId,
    required this.availability,
    required this.canManage,
  });

  final String tournamentId;
  final RoundAvailability availability;
  final bool canManage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final adjudicatorsAsync = ref.watch(adjudicatorListProvider(tournamentId));

    return adjudicatorsAsync.when(
      loading: () => const LoadingView(),
      error: (error, _) => ErrorView(message: 'Could not load adjudicators.\n$error'),
      data: (adjudicators) => _AvailabilityList(
        availability: availability,
        kind: AvailabilityKind.adjudicator,
        canManage: canManage,
        icon: Icons.gavel_outlined,
        emptyMessage: 'No adjudicators registered yet.',
        entries: [
          for (final adjudicator in adjudicators)
            (
              adjudicator.id,
              adjudicator.name,
              'Score ${adjudicator.testScore.toStringAsFixed(1)}'
                  '${adjudicator.chairEligible ? "" : " · Panellist only"}',
            ),
        ],
      ),
    );
  }
}

class _VenuesTab extends ConsumerWidget {
  const _VenuesTab({
    required this.tournamentId,
    required this.availability,
    required this.canManage,
  });

  final String tournamentId;
  final RoundAvailability availability;
  final bool canManage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final venuesAsync = ref.watch(venueListProvider(tournamentId));

    return venuesAsync.when(
      loading: () => const LoadingView(),
      error: (error, _) => ErrorView(message: 'Could not load venues.\n$error'),
      data: (venues) => _AvailabilityList(
        availability: availability,
        kind: AvailabilityKind.venue,
        canManage: canManage,
        icon: Icons.place_outlined,
        emptyMessage: 'No venues added yet.',
        entries: [
          for (final venue in venues) (venue.id, venue.name, 'Priority ${venue.priority}'),
        ],
      ),
    );
  }
}
