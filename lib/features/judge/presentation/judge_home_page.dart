import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/loading_view.dart';
import '../../adjudicators/application/adjudicator_providers.dart';
import '../../adjudicators/domain/adjudicator.dart';
import '../../draw/application/draw_providers.dart';
import '../../draw/domain/debate.dart';
import '../../draw/domain/round.dart';
import '../../participants/application/participants_providers.dart';
import '../../participants/domain/team.dart';

/// No Firebase Auth session exists on this whole screen and everything
/// under it - identity comes entirely from the token in the URL matching
/// adjudicator.privateUrlToken. See the security note on that field for
/// the trade-off this accepts.
class JudgeHomePage extends ConsumerWidget {
  const JudgeHomePage({super.key, required this.adjudicatorId, required this.token});

  final String adjudicatorId;
  final String token;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final adjudicatorAsync = ref.watch(adjudicatorByIdFutureProvider(adjudicatorId));

    return Scaffold(
      appBar: AppBar(title: const Text('Judge portal')),
      body: adjudicatorAsync.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView(message: 'Could not load your link.\n$error'),
        data: (adjudicator) {
          if (adjudicator == null || adjudicator.privateUrlToken != token) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'This link is invalid, or a newer one has replaced it. '
                  'Ask your tab team for a fresh link.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return _JudgeDebateList(adjudicator: adjudicator, token: token);
        },
      ),
    );
  }
}

class _JudgeDebateList extends ConsumerWidget {
  const _JudgeDebateList({required this.adjudicator, required this.token});

  final Adjudicator adjudicator;
  final String token;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roundsAsync = ref.watch(roundListProvider(adjudicator.tournamentRef));
    final teams =
        ref.watch(teamListProvider(adjudicator.tournamentRef)).valueOrNull ?? const <Team>[];
    final teamsById = {for (final t in teams) t.id: t};

    return roundsAsync.when(
      loading: () => const LoadingView(),
      error: (error, _) => ErrorView(message: 'Could not load rounds.\n$error'),
      data: (rounds) {
        if (rounds.isEmpty) {
          return const Center(child: Text('No rounds have been created yet.'));
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Hi, ${adjudicator.name}', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              "Rooms you're on the panel for.",
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            for (final round in rounds)
              _RoundSection(
                tournamentId: adjudicator.tournamentRef,
                round: round,
                teamsById: teamsById,
                adjudicatorId: adjudicator.id,
                token: token,
              ),
          ],
        );
      },
    );
  }
}

class _RoundSection extends ConsumerWidget {
  const _RoundSection({
    required this.tournamentId,
    required this.round,
    required this.teamsById,
    required this.adjudicatorId,
    required this.token,
  });

  final String tournamentId;
  final Round round;
  final Map<String, Team> teamsById;
  final String adjudicatorId;
  final String token;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final debatesAsync = ref.watch(debateListProvider((tournamentId, round.id)));

    return debatesAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (allDebates) {
        final myDebates = allDebates
            .where((d) => d.panel.any((p) => p.adjudicatorId == adjudicatorId))
            .toList();
        if (myDebates.isEmpty) return const SizedBox.shrink();
        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: ExpansionTile(
            title: Text(round.name),
            children: [
              for (final debate in myDebates)
                ListTile(
                  title: Text(
                    debate.teams
                        .map((t) => teamsById[t.teamId]?.reference ?? 'Unknown')
                        .join(' vs '),
                  ),
                  subtitle: Text(
                    debate.panel
                        .firstWhere((p) => p.adjudicatorId == adjudicatorId)
                        .role
                        .label,
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Only offered on panels, since there is nobody to rate
                      // in a solo room.
                      if (debate.panel.length > 1)
                        IconButton(
                          icon: const Icon(Icons.rate_review_outlined),
                          tooltip: 'Give feedback on this panel',
                          onPressed: () => _pickFeedbackTarget(context, ref, debate),
                        ),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                  onTap: () => context.go(
                    '/judge/$adjudicatorId/$token/ballot/${round.id}/${debate.id}',
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  /// Feedback is about one person, so the panel has to be narrowed down to a
  /// target before the form opens. A sheet rather than a second page: it's a
  /// two-or-three-item choice, and pushing a route for it would leave the
  /// judge with an extra back step on the way to the form.
  Future<void> _pickFeedbackTarget(
    BuildContext context,
    WidgetRef ref,
    Debate debate,
  ) async {
    final others =
        debate.panel.where((p) => p.adjudicatorId != adjudicatorId).toList();
    final adjudicators =
        ref.read(adjudicatorListProvider(tournamentId)).valueOrNull ?? const <Adjudicator>[];
    final byId = {for (final a in adjudicators) a.id: a};

    final targetId = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Who is this feedback about?'),
            ),
            for (final panellist in others)
              ListTile(
                title: Text(byId[panellist.adjudicatorId]?.name ?? 'Unknown adjudicator'),
                subtitle: Text(panellist.role.label),
                onTap: () => Navigator.of(context).pop(panellist.adjudicatorId),
              ),
          ],
        ),
      ),
    );
    if (targetId == null || !context.mounted) return;

    context.go(
      '/judge/$adjudicatorId/$token/feedback/${round.id}/${debate.id}/$targetId',
    );
  }
}
