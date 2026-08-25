import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/loading_view.dart';
import '../../adjudicators/application/adjudicator_providers.dart';
import '../../adjudicators/domain/adjudicator.dart';
import '../../break_stage/application/break_providers.dart';
import '../../break_stage/domain/break_category.dart';
import '../../draw/application/draw_providers.dart';
import '../../draw/domain/debate.dart';
import '../../draw/domain/debate_side.dart';
import '../../draw/domain/round.dart';
import '../../motions/application/motion_providers.dart';
import '../../motions/domain/motion.dart';
import '../../participants/application/participants_providers.dart';
import '../../participants/domain/team.dart';
import '../../tournaments/domain/tournament.dart';
import '../../venues/application/venue_providers.dart';
import '../../venues/domain/venue.dart';
import '../application/public_providers.dart';

/// The public face of a tournament: `/public/{slug}`, four tabs, no account.
///
/// Every tab is gated by a release flag on the round or the release document,
/// never by "does the data exist". A generated-but-unreleased draw, an
/// unpublished standings table and an unannounced break all have to be
/// invisible here even though they're sitting in Firestore - that gap is the
/// entire reason those flags exist.
class PublicTournamentPage extends ConsumerWidget {
  const PublicTournamentPage({super.key, required this.slug});

  final String slug;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tournamentAsync = ref.watch(tournamentBySlugProvider(slug));

    return tournamentAsync.when(
      loading: () => const Scaffold(body: LoadingView()),
      error: (error, _) => Scaffold(
        appBar: AppBar(title: const Text('Tournament')),
        body: ErrorView(message: 'Could not load this tournament.\n$error'),
      ),
      data: (tournament) {
        if (tournament == null) {
          return Scaffold(
            appBar: AppBar(
              leading: IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => context.go('/public'),
              ),
              title: const Text('Not found'),
            ),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'No tournament is published at "$slug".',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          );
        }

        return DefaultTabController(
          length: 4,
          child: Scaffold(
            appBar: AppBar(
              leading: IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => context.go('/public'),
              ),
              title: Text(tournament.name),
              bottom: const TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: [
                  Tab(text: 'Draws'),
                  Tab(text: 'Standings'),
                  Tab(text: 'Break'),
                  Tab(text: 'Motions'),
                ],
              ),
            ),
            body: TabBarView(
              children: [
                _DrawsTab(tournament: tournament),
                _StandingsTab(tournamentId: tournament.id),
                _BreakTab(tournamentId: tournament.id),
                _MotionsTab(tournamentId: tournament.id),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DrawsTab extends ConsumerWidget {
  const _DrawsTab({required this.tournament});

  final Tournament tournament;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roundsAsync = ref.watch(roundListProvider(tournament.id));

    return roundsAsync.when(
      loading: () => const LoadingView(),
      error: (error, _) => ErrorView(message: 'Could not load rounds.\n$error'),
      data: (rounds) {
        final released = rounds.where((r) => r.drawReleased).toList();
        if (released.isEmpty) {
          return const _EmptyTab(
            icon: Icons.grid_view_outlined,
            message: 'No draws have been released yet.',
          );
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final round in released)
              _PublicRoundCard(
                tournament: tournament,
                round: round,
                // Only the latest released round starts open. That's the one
                // about to happen, and it saves a visitor from scrolling past
                // eight collapsed-but-expanded earlier rounds on a phone.
                initiallyExpanded: round.id == released.last.id,
              ),
          ],
        );
      },
    );
  }
}

class _PublicRoundCard extends ConsumerWidget {
  const _PublicRoundCard({
    required this.tournament,
    required this.round,
    required this.initiallyExpanded,
  });

  final Tournament tournament;
  final Round round;
  final bool initiallyExpanded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final debatesAsync = ref.watch(debateListProvider((tournament.id, round.id)));
    final teams = ref.watch(teamListProvider(tournament.id)).valueOrNull ?? const <Team>[];
    final teamsById = {for (final t in teams) t.id: t};
    final venues = ref.watch(venueListProvider(tournament.id)).valueOrNull ?? const <Venue>[];
    final venuesById = {for (final v in venues) v.id: v};
    final adjudicators = ref.watch(adjudicatorListProvider(tournament.id)).valueOrNull ??
        const <Adjudicator>[];
    final adjudicatorsById = {for (final a in adjudicators) a.id: a};

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ExpansionTile(
        initiallyExpanded: initiallyExpanded,
        title: Text(round.name),
        subtitle:
            round.silent ? const Text('Silent round - results are not published') : null,
        children: [
          debatesAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (error, _) => Padding(
              padding: const EdgeInsets.all(16),
              child: Text('Could not load this draw.\n$error'),
            ),
            data: (debates) {
              if (debates.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('This draw has no rooms.'),
                );
              }
              return Column(
                children: [
                  for (final debate in debates)
                    _PublicRoomTile(
                      debate: debate,
                      teamsById: teamsById,
                      venuesById: venuesById,
                      adjudicatorsById: adjudicatorsById,
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _PublicRoomTile extends StatelessWidget {
  const _PublicRoomTile({
    required this.debate,
    required this.teamsById,
    required this.venuesById,
    required this.adjudicatorsById,
  });

  final Debate debate;
  final Map<String, Team> teamsById;
  final Map<String, Venue> venuesById;
  final Map<String, Adjudicator> adjudicatorsById;

  @override
  Widget build(BuildContext context) {
    final chair = debate.panel.where((p) => p.role == AdjudicatorRole.chair).firstOrNull;
    final panelNames = debate.panel
        .map((p) => adjudicatorsById[p.adjudicatorId]?.name ?? 'TBC')
        .join(', ');

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            venuesById[debate.venueId]?.name ?? 'Venue TBC',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 4),
          // Sides spelled out rather than implied by order: a visitor reading
          // this on a phone can't be expected to know that the third row of a
          // BP room means Closing Government.
          for (final entry in debate.teams)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Row(
                children: [
                  SizedBox(
                    width: 44,
                    child: Text(
                      entry.side.shortLabel,
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  ),
                  Expanded(
                    child: Text(teamsById[entry.teamId]?.reference ?? 'Unknown team'),
                  ),
                ],
              ),
            ),
          if (debate.panel.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              chair == null
                  ? 'Panel: $panelNames'
                  : 'Chair: ${adjudicatorsById[chair.adjudicatorId]?.name ?? 'TBC'}'
                      '${debate.panel.length > 1 ? '  -  Panel: $panelNames' : ''}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          const Divider(height: 20),
        ],
      ),
    );
  }
}

class _StandingsTab extends ConsumerWidget {
  const _StandingsTab({required this.tournamentId});

  final String tournamentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final releaseAsync = ref.watch(publicStandingsProvider(tournamentId));

    return releaseAsync.when(
      loading: () => const LoadingView(),
      error: (error, _) => ErrorView(message: 'Could not load standings.\n$error'),
      data: (release) {
        if (release == null || release.isEmpty) {
          return const _EmptyTab(
            icon: Icons.bar_chart_outlined,
            message: 'Standings have not been published yet.',
          );
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (release.includedRoundNames.isNotEmpty)
              Text(
                'After ${release.includedRoundNames.last} '
                '(${release.includedRoundNames.length} round(s) counted)',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            const SizedBox(height: 16),
            Text('Teams', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Card(
              margin: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final row in release.teams)
                    ListTile(
                      dense: true,
                      leading: SizedBox(width: 28, child: Text('${row.rank}')),
                      title: Text(row.teamName),
                      trailing: Text(
                        '${row.points} pts  -  ${row.speakerScoreTotal.toStringAsFixed(1)}',
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Text('Speakers', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Card(
              margin: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final row in release.speakers)
                    ListTile(
                      dense: true,
                      leading: SizedBox(width: 28, child: Text('${row.rank}')),
                      title: Text(row.name),
                      subtitle: Text(row.teamName),
                      trailing: Text(row.totalScore.toStringAsFixed(1)),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _BreakTab extends ConsumerWidget {
  const _BreakTab({required this.tournamentId});

  final String tournamentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Announced-only, and that's enforced by firestore.rules rather than by
    // this page: an unannounced category isn't readable without a session at
    // all, so the filtering happens before the data leaves Firestore. The
    // `roundsGenerated` gate is the release signal for the break - a computed
    // break is only a draft, and generating the elimination rounds is the
    // point at which the tab team has committed to it.
    final categoriesAsync = ref.watch(announcedBreakCategoryListProvider(tournamentId));
    final teams = ref.watch(teamListProvider(tournamentId)).valueOrNull ?? const <Team>[];
    final teamsById = {for (final t in teams) t.id: t};

    return categoriesAsync.when(
      loading: () => const LoadingView(),
      error: (error, _) => ErrorView(message: 'Could not load the break.\n$error'),
      data: (announced) {
        if (announced.isEmpty) {
          return const _EmptyTab(
            icon: Icons.emoji_events_outlined,
            message: 'The break has not been announced yet.',
          );
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final category in announced)
              _PublicBreakCard(category: category, teamsById: teamsById),
          ],
        );
      },
    );
  }
}

class _PublicBreakCard extends StatelessWidget {
  const _PublicBreakCard({required this.category, required this.teamsById});

  final BreakCategory category;
  final Map<String, Team> teamsById;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(category.name, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            for (final entry in category.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    SizedBox(
                      width: 32,
                      child: Text(
                        '${entry.seed}',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    Expanded(
                      child: Text(teamsById[entry.teamId]?.reference ?? 'Unknown team'),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MotionsTab extends ConsumerWidget {
  const _MotionsTab({required this.tournamentId});

  final String tournamentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final motionsAsync = ref.watch(motionListProvider(tournamentId));
    final rounds = ref.watch(roundListProvider(tournamentId)).valueOrNull ?? const <Round>[];
    final roundsById = {for (final r in rounds) r.id: r};

    return motionsAsync.when(
      loading: () => const LoadingView(),
      error: (error, _) => ErrorView(message: 'Could not load motions.\n$error'),
      data: (motions) {
        // Two gates, both required: the motion has to be pinned to a round,
        // and that round's motion has to be released. An unassigned motion is
        // part of the tab team's private pool for later rounds - publishing it
        // would leak what's coming.
        final visible = motions
            .where((m) => m.roundId != null && (roundsById[m.roundId]?.motionReleased ?? false))
            .toList()
          ..sort((a, b) => (roundsById[a.roundId]?.roundNo ?? 0)
              .compareTo(roundsById[b.roundId]?.roundNo ?? 0));

        if (visible.isEmpty) {
          return const _EmptyTab(
            icon: Icons.forum_outlined,
            message: 'No motions have been released yet.',
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: visible.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final motion = visible[index];
            return _PublicMotionCard(
              motion: motion,
              roundName: roundsById[motion.roundId]?.name ?? '',
            );
          },
        );
      },
    );
  }
}

class _PublicMotionCard extends StatelessWidget {
  const _PublicMotionCard({required this.motion, required this.roundName});

  final Motion motion;
  final String roundName;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(roundName, style: Theme.of(context).textTheme.labelMedium),
            const SizedBox(height: 8),
            if (motion.infoSlide != null && motion.infoSlide!.trim().isNotEmpty) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Info slide', style: Theme.of(context).textTheme.labelSmall),
                    const SizedBox(height: 4),
                    Text(motion.infoSlide!),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            Text(motion.text, style: Theme.of(context).textTheme.titleMedium),
          ],
        ),
      ),
    );
  }
}

class _EmptyTab extends StatelessWidget {
  const _EmptyTab({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: scheme.outline),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
