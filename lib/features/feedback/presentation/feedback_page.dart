import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/loading_view.dart';
import '../../adjudicators/application/adjudicator_providers.dart';
import '../../adjudicators/domain/adjudicator.dart';
import '../../auth/application/auth_providers.dart';
import '../../draw/application/draw_providers.dart';
import '../../draw/domain/debate.dart';
import '../../draw/domain/round.dart';
import '../../participants/application/participants_providers.dart';
import '../../participants/domain/team.dart';
import '../application/feedback_providers.dart';
import '../domain/adjudicator_feedback.dart';
import 'feedback_form_page.dart';

/// Every adjudicator with their feedback average, worst first.
///
/// Sorted by average ascending rather than alphabetically on purpose: the
/// reason a tab team opens this screen mid-tournament is to find the judge
/// who needs to come off the top rooms, and alphabetical order buries them.
class FeedbackPage extends ConsumerWidget {
  const FeedbackPage({super.key, required this.tournamentId});

  final String tournamentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final adjudicatorsAsync = ref.watch(adjudicatorListProvider(tournamentId));
    final summariesAsync = ref.watch(tournamentFeedbackSummariesProvider(tournamentId));

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/admin/tournaments/$tournamentId'),
        ),
        title: const Text('Adjudicator feedback'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh averages',
            // The per-adjudicator counts come from a one-shot fan-out rather
            // than a live stream, so they need an explicit nudge after new
            // feedback lands.
            onPressed: () => ref.invalidate(tournamentFeedbackSummariesProvider(tournamentId)),
          ),
        ],
      ),
      body: adjudicatorsAsync.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView(message: 'Could not load adjudicators.\n$error'),
        data: (adjudicators) {
          if (adjudicators.isEmpty) {
            return const Center(child: Text('Add adjudicators before collecting feedback.'));
          }

          final summaries = summariesAsync.valueOrNull ?? const <String, FeedbackSummary>{};
          final sorted = [...adjudicators]..sort((a, b) {
              final aAvg = summaries[a.id]?.averageScore;
              final bAvg = summaries[b.id]?.averageScore;
              // No feedback yet sorts last: it isn't a low score, it's an
              // absence of information, and mixing the two would misread as
              // "these are the worst judges".
              if (aAvg == null && bAvg == null) return a.name.compareTo(b.name);
              if (aAvg == null) return 1;
              if (bAvg == null) return -1;
              final byAverage = aAvg.compareTo(bAvg);
              return byAverage != 0 ? byAverage : a.name.compareTo(b.name);
            });

          final total = summaries.values.fold<int>(0, (sum, s) => sum + s.count);

          return Column(
            children: [
              if (summariesAsync.isLoading) const LinearProgressIndicator(minHeight: 2),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '$total submission(s) across ${adjudicators.length} adjudicator(s)',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                  itemCount: sorted.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final adjudicator = sorted[index];
                    final summary = summaries[adjudicator.id];
                    return Card(
                      margin: EdgeInsets.zero,
                      child: ListTile(
                        title: Text(adjudicator.name),
                        subtitle: Text(
                          summary == null || !summary.hasFeedback
                              ? 'No feedback yet'
                              : '${summary.count} submission(s), '
                                  '${summary.commentCount} with comments',
                        ),
                        trailing: _AverageBadge(average: summary?.averageScore),
                        onTap: () => context.go(
                          '/admin/tournaments/$tournamentId/feedback/${adjudicator.id}',
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _AverageBadge extends StatelessWidget {
  const _AverageBadge({required this.average});

  final double? average;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (average == null) {
      return Text('—', style: Theme.of(context).textTheme.titleMedium);
    }
    // Below 3 is "did not meet expectations" on the form's own scale, so it
    // gets the error colour - the threshold is the wording, not a guess.
    final low = average! < 3;
    return Chip(
      backgroundColor: low ? scheme.errorContainer : scheme.secondaryContainer,
      label: Text(average!.toStringAsFixed(1)),
    );
  }
}

/// One adjudicator's feedback in full, plus manual entry for paper forms.
class AdjudicatorFeedbackPage extends ConsumerWidget {
  const AdjudicatorFeedbackPage({
    super.key,
    required this.tournamentId,
    required this.adjudicatorId,
  });

  final String tournamentId;
  final String adjudicatorId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final adjudicatorAsync = ref.watch(adjudicatorByIdFutureProvider(adjudicatorId));
    final feedbackAsync = ref.watch(feedbackForAdjudicatorProvider(adjudicatorId));
    final summary = ref.watch(feedbackSummaryProvider(adjudicatorId));
    final profile = ref.watch(currentUserProfileProvider).valueOrNull;
    final canManage = profile?.isAdminOf(tournamentId) ?? false;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/admin/tournaments/$tournamentId/feedback'),
        ),
        title: adjudicatorAsync.when(
          data: (adjudicator) => Text(adjudicator?.name ?? 'Feedback'),
          loading: () => const Text('Feedback'),
          error: (_, __) => const Text('Feedback'),
        ),
      ),
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              onPressed: () => _addManually(context, ref, adjudicatorAsync.valueOrNull),
              icon: const Icon(Icons.add),
              label: const Text('Enter a paper form'),
            )
          : null,
      body: feedbackAsync.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView(message: 'Could not load feedback.\n$error'),
        data: (feedback) {
          final teams = ref.watch(teamListProvider(tournamentId)).valueOrNull ?? const <Team>[];
          final teamsById = {for (final t in teams) t.id: t};
          final adjudicators =
              ref.watch(adjudicatorListProvider(tournamentId)).valueOrNull ?? const <Adjudicator>[];
          final adjudicatorsById = {for (final a in adjudicators) a.id: a};
          final rounds = ref.watch(roundListProvider(tournamentId)).valueOrNull ?? const <Round>[];
          final roundsById = {for (final r in rounds) r.id: r};

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _Stat(
                        label: 'Average',
                        value: summary.averageScore?.toStringAsFixed(2) ?? '—',
                      ),
                      _Stat(label: 'Submissions', value: '${summary.count}'),
                      _Stat(
                        label: 'Test score',
                        value: adjudicatorAsync.valueOrNull?.testScore.toStringAsFixed(1) ?? '—',
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Feedback never changes a test score automatically - adjust it by hand on '
                'the adjudicator if you decide it should move.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 24),
              if (feedback.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Center(child: Text('No feedback has been submitted yet.')),
                )
              else
                for (final item in feedback)
                  _FeedbackCard(
                    feedback: item,
                    roundName: roundsById[item.roundId]?.name ?? 'Unknown round',
                    sourceLabel: _sourceLabel(item, teamsById, adjudicatorsById),
                    canManage: canManage,
                    onDelete: () => ref
                        .read(feedbackRepositoryProvider)
                        .delete(adjudicatorId, item.id),
                  ),
            ],
          );
        },
      ),
    );
  }

  String _sourceLabel(
    AdjudicatorFeedback feedback,
    Map<String, Team> teamsById,
    Map<String, Adjudicator> adjudicatorsById,
  ) {
    return switch (feedback.source) {
      FeedbackSource.team =>
        teamsById[feedback.sourceTeamId]?.reference ?? 'A team',
      FeedbackSource.adjudicator =>
        adjudicatorsById[feedback.sourceAdjudicatorId]?.name ?? 'An adjudicator',
    };
  }

  /// Paper forms are still the norm at plenty of tournaments, so an admin can
  /// enter one on someone else's behalf. Which room it was is picked from the
  /// rooms this adjudicator actually judged - typing a debate id would be a
  /// guaranteed source of misfiled feedback.
  Future<void> _addManually(
    BuildContext context,
    WidgetRef ref,
    Adjudicator? target,
  ) async {
    if (target == null) return;
    final messenger = ScaffoldMessenger.of(context);

    final rounds = ref.read(roundListProvider(tournamentId)).valueOrNull ?? const <Round>[];
    final judged = <(Round, Debate)>[];
    for (final round in rounds) {
      final debates = await ref.read(debateRepositoryProvider).fetchAllForRounds(
            tournamentId,
            [round.id],
          );
      for (final debate in debates) {
        if (debate.panel.any((p) => p.adjudicatorId == adjudicatorId)) {
          judged.add((round, debate));
        }
      }
    }

    if (judged.isEmpty) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('${target.name} has not been allocated to any room yet.'),
        ),
      );
      return;
    }

    if (!context.mounted) return;
    final choice = await showDialog<_ManualSource>(
      context: context,
      builder: (context) => _ManualSourceDialog(
        tournamentId: tournamentId,
        targetAdjudicatorId: adjudicatorId,
        judged: judged,
      ),
    );
    if (choice == null || !context.mounted) return;

    await showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: 520,
          height: 620,
          child: FeedbackFormPage(
            tournamentId: tournamentId,
            targetAdjudicatorId: adjudicatorId,
            roundId: choice.roundId,
            debateId: choice.debateId,
            source: choice.source,
            sourceAdjudicatorId: choice.sourceAdjudicatorId,
            sourceTeamId: choice.sourceTeamId,
            onSubmitted: () => Navigator.of(context).pop(),
          ),
        ),
      ),
    );
    ref.invalidate(tournamentFeedbackSummariesProvider(tournamentId));
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(value, style: Theme.of(context).textTheme.headlineSmall),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}

class _FeedbackCard extends StatelessWidget {
  const _FeedbackCard({
    required this.feedback,
    required this.roundName,
    required this.sourceLabel,
    required this.canManage,
    required this.onDelete,
  });

  final AdjudicatorFeedback feedback;
  final String roundName;
  final String sourceLabel;
  final bool canManage;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor:
                      feedback.score < 3 ? scheme.errorContainer : scheme.secondaryContainer,
                  child: Text('${feedback.score}'),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(sourceLabel, style: Theme.of(context).textTheme.titleSmall),
                      Text(
                        '$roundName  -  from ${feedback.source.label.toLowerCase()}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (feedback.confidential)
                  Tooltip(
                    message: 'Confidential - tab team only',
                    child: Icon(Icons.lock_outline, size: 18, color: scheme.error),
                  ),
                if (canManage)
                  IconButton(
                    icon: const Icon(Icons.delete_outline),
                    tooltip: 'Delete this feedback',
                    onPressed: onDelete,
                  ),
              ],
            ),
            if (feedback.hasComments) ...[
              const SizedBox(height: 8),
              Text(feedback.comments),
            ],
          ],
        ),
      ),
    );
  }
}

/// Which room, and who the feedback came from.
class _ManualSource {
  const _ManualSource({
    required this.roundId,
    required this.debateId,
    required this.source,
    this.sourceAdjudicatorId,
    this.sourceTeamId,
  });

  final String roundId;
  final String debateId;
  final FeedbackSource source;
  final String? sourceAdjudicatorId;
  final String? sourceTeamId;
}

class _ManualSourceDialog extends ConsumerStatefulWidget {
  const _ManualSourceDialog({
    required this.tournamentId,
    required this.targetAdjudicatorId,
    required this.judged,
  });

  final String tournamentId;
  final String targetAdjudicatorId;
  final List<(Round, Debate)> judged;

  @override
  ConsumerState<_ManualSourceDialog> createState() => _ManualSourceDialogState();
}

class _ManualSourceDialogState extends ConsumerState<_ManualSourceDialog> {
  late (Round, Debate) _room = widget.judged.first;
  String? _sourceKey;

  @override
  Widget build(BuildContext context) {
    final teams = ref.watch(teamListProvider(widget.tournamentId)).valueOrNull ?? const <Team>[];
    final teamsById = {for (final t in teams) t.id: t};
    final adjudicators = ref.watch(adjudicatorListProvider(widget.tournamentId)).valueOrNull ??
        const <Adjudicator>[];
    final adjudicatorsById = {for (final a in adjudicators) a.id: a};

    final debate = _room.$2;
    // Both kinds of source in one list, keyed by a "type:id" string so a team
    // and an adjudicator can never collide on a bare id.
    final options = <(String key, String label)>[
      for (final entry in debate.teams)
        ('team:${entry.teamId}', teamsById[entry.teamId]?.reference ?? 'Unknown team'),
      for (final panellist in debate.panel)
        if (panellist.adjudicatorId != widget.targetAdjudicatorId)
          (
            'adj:${panellist.adjudicatorId}',
            '${adjudicatorsById[panellist.adjudicatorId]?.name ?? 'Unknown'} '
                '(${panellist.role.label})',
          ),
    ];
    if (_sourceKey != null && !options.any((o) => o.$1 == _sourceKey)) _sourceKey = null;

    return AlertDialog(
      title: const Text('Where is this feedback from?'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButtonFormField<String>(
              initialValue: '${_room.$1.id}|${_room.$2.id}',
              decoration: const InputDecoration(labelText: 'Room'),
              items: [
                for (final (round, roomDebate) in widget.judged)
                  DropdownMenuItem(
                    value: '${round.id}|${roomDebate.id}',
                    child: Text(
                      '${round.name} - '
                      '${roomDebate.teams.map((t) => teamsById[t.teamId]?.reference ?? '?').join(' v ')}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (value) {
                if (value == null) return;
                setState(() {
                  _room = widget.judged.firstWhere(
                    (pair) => '${pair.$1.id}|${pair.$2.id}' == value,
                  );
                  _sourceKey = null;
                });
              },
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _sourceKey,
              decoration: const InputDecoration(labelText: 'Submitted by'),
              items: [
                for (final (key, label) in options)
                  DropdownMenuItem(value: key, child: Text(label)),
              ],
              onChanged: (value) => setState(() => _sourceKey = value),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _sourceKey == null
              ? null
              : () {
                  final key = _sourceKey!;
                  final isTeam = key.startsWith('team:');
                  final id = key.substring(key.indexOf(':') + 1);
                  Navigator.of(context).pop(
                    _ManualSource(
                      roundId: _room.$1.id,
                      debateId: _room.$2.id,
                      source: isTeam ? FeedbackSource.team : FeedbackSource.adjudicator,
                      sourceTeamId: isTeam ? id : null,
                      sourceAdjudicatorId: isTeam ? null : id,
                    ),
                  );
                },
          child: const Text('Next'),
        ),
      ],
    );
  }
}
