import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/loading_view.dart';
import '../../adjudicators/application/adjudicator_providers.dart';
import '../../draw/application/draw_providers.dart';
import '../../participants/application/participants_providers.dart';
import '../../participants/domain/team.dart';
import '../application/feedback_providers.dart';
import '../domain/adjudicator_feedback.dart';

/// The feedback form, shared by the session-less judge portal and by an admin
/// entering paper forms.
///
/// The source is fixed by the caller rather than chosen here: a judge filling
/// this in is always the source, and an admin has already picked who the
/// feedback came from before opening it. That removes the one field people
/// most reliably get wrong.
class FeedbackFormPage extends ConsumerStatefulWidget {
  const FeedbackFormPage({
    super.key,
    required this.tournamentId,
    required this.targetAdjudicatorId,
    required this.roundId,
    required this.debateId,
    required this.source,
    this.sourceAdjudicatorId,
    this.sourceTeamId,
    this.judgeToken,
    this.onSubmitted,
  });

  final String tournamentId;

  /// The adjudicator being rated.
  final String targetAdjudicatorId;
  final String roundId;
  final String debateId;

  final FeedbackSource source;
  final String? sourceAdjudicatorId;
  final String? sourceTeamId;

  /// Present only on the /judge/{id}/{token} path. When set, it travels into
  /// the document so firestore.rules can authorize the create without a
  /// signed-in session - see AdjudicatorFeedback's class comment.
  final String? judgeToken;

  /// Called after a successful submit, so the caller decides where to go
  /// next. The judge portal pops back to its room list; an admin dialog
  /// closes itself.
  final VoidCallback? onSubmitted;

  @override
  ConsumerState<FeedbackFormPage> createState() => _FeedbackFormPageState();
}

class _FeedbackFormPageState extends ConsumerState<FeedbackFormPage> {
  final _commentsController = TextEditingController();
  int _score = 4;
  bool _confidential = false;
  bool _submitting = false;
  String? _error;

  static const _scoreLabels = <int, String>{
    1: 'Well below expectations',
    2: 'Below expectations',
    3: 'Met expectations',
    4: 'Above expectations',
    5: 'Excellent',
  };

  @override
  void dispose() {
    _commentsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final targetAsync = ref.watch(adjudicatorByIdFutureProvider(widget.targetAdjudicatorId));

    return Scaffold(
      appBar: AppBar(title: const Text('Adjudicator feedback')),
      body: targetAsync.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView(message: 'Could not load that adjudicator.\n$error'),
        data: (target) {
          if (target == null) {
            return const Center(child: Text('That adjudicator no longer exists.'));
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              Text('Feedback on', style: Theme.of(context).textTheme.labelMedium),
              Text(target.name, style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 4),
              _RoomLine(
                tournamentId: widget.tournamentId,
                roundId: widget.roundId,
                debateId: widget.debateId,
              ),
              const SizedBox(height: 24),
              Text('Overall', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              // Discrete buttons rather than a slider: a 1-5 judgement is a
              // choice between five named things, and a slider invites people
              // to leave it wherever it started.
              SegmentedButton<int>(
                segments: [
                  for (var i = AdjudicatorFeedback.minScore;
                      i <= AdjudicatorFeedback.maxScore;
                      i++)
                    ButtonSegment(value: i, label: Text('$i')),
                ],
                selected: {_score},
                onSelectionChanged: (selection) =>
                    setState(() => _score = selection.first),
              ),
              const SizedBox(height: 8),
              Text(
                _scoreLabels[_score] ?? '',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _commentsController,
                minLines: 4,
                maxLines: 8,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Comments',
                  alignLabelWithHint: true,
                  helperText: 'What they did well, and what would help them improve.',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Confidential'),
                subtitle: const Text('For the tab team only - not to be passed on'),
                value: _confidential,
                onChanged: (value) => setState(() => _confidential = value),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _submitting ? null : _submit,
                icon: _submitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.send_outlined),
                label: Text(_submitting ? 'Submitting...' : 'Submit feedback'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
    });

    final feedback = AdjudicatorFeedback(
      id: '',
      adjudicatorId: widget.targetAdjudicatorId,
      tournamentRef: widget.tournamentId,
      roundId: widget.roundId,
      debateId: widget.debateId,
      source: widget.source,
      sourceAdjudicatorId: widget.sourceAdjudicatorId,
      sourceTeamId: widget.sourceTeamId,
      score: _score,
      comments: _commentsController.text.trim(),
      confidential: _confidential,
      // Only the judge path sends these; an admin's create is authorized by
      // their session instead.
      submitterAdjudicatorId: widget.judgeToken == null ? null : widget.sourceAdjudicatorId,
      submitterToken: widget.judgeToken,
    );

    try {
      await ref.read(feedbackRepositoryProvider).submit(feedback);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Feedback submitted. Thank you.')),
      );
      widget.onSubmitted?.call();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = 'Could not submit that feedback.\n$error';
      });
    }
  }
}

/// "Round 3 - Alpha vs Beta", so the person filling this in can confirm they
/// are rating the right room before they type anything.
class _RoomLine extends ConsumerWidget {
  const _RoomLine({
    required this.tournamentId,
    required this.roundId,
    required this.debateId,
  });

  final String tournamentId;
  final String roundId;
  final String debateId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final round = ref.watch(roundByIdProvider((tournamentId, roundId))).valueOrNull;
    final debates =
        ref.watch(debateListProvider((tournamentId, roundId))).valueOrNull ?? const [];
    final teams = ref.watch(teamListProvider(tournamentId)).valueOrNull ?? const <Team>[];
    final teamsById = {for (final t in teams) t.id: t};

    final matchup = debates
        .where((d) => d.id == debateId)
        .firstOrNull
        ?.teams
        .map((t) => teamsById[t.teamId]?.reference ?? 'Unknown')
        .join(' vs ');

    return Text(
      [round?.name, matchup].whereType<String>().join('  -  '),
      style: Theme.of(context).textTheme.bodySmall,
    );
  }
}
