import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/loading_view.dart';
import '../../auth/application/auth_providers.dart';
import '../../draw/application/draw_providers.dart';
import '../../draw/domain/round.dart';
import '../../participants/application/participants_providers.dart';
import '../../participants/domain/team.dart';
import '../../tournaments/application/tournament_providers.dart';
import '../../tournaments/domain/tournament.dart';
import '../application/break_providers.dart';
import '../domain/break_category.dart';
import '../domain/bracket_generator.dart';
import 'break_page.dart';

/// One break category: its seeded teams, and the controls that turn them into
/// a knockout bracket. The three actions are deliberately separate steps
/// rather than one button, because each is a decision an admin makes at a
/// different moment - compute the break, announce it, then generate rounds.
class BreakCategoryPage extends ConsumerWidget {
  const BreakCategoryPage({
    super.key,
    required this.tournamentId,
    required this.categoryId,
  });

  final String tournamentId;
  final String categoryId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categoryAsync = ref.watch(breakCategoryByIdProvider((tournamentId, categoryId)));
    final tournamentAsync = ref.watch(tournamentByIdProvider(tournamentId));
    final profile = ref.watch(currentUserProfileProvider).valueOrNull;
    final canManage = profile?.isAdminOf(tournamentId) ?? false;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/admin/tournaments/$tournamentId/break'),
        ),
        title: categoryAsync.when(
          data: (category) => Text(category?.name ?? 'Break'),
          loading: () => const Text('Break'),
          error: (_, __) => const Text('Break'),
        ),
        actions: [
          if (canManage)
            PopupMenuButton<String>(
              onSelected: (value) => _onMenu(context, ref, value, categoryAsync.valueOrNull,
                  tournamentAsync.valueOrNull?.format ?? TournamentFormat.bp),
              itemBuilder: (context) => const [
                PopupMenuItem(value: 'edit', child: Text('Edit category')),
                PopupMenuItem(value: 'delete', child: Text('Delete category')),
              ],
            ),
        ],
      ),
      body: categoryAsync.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView(message: 'Could not load this category.\n$error'),
        data: (category) {
          if (category == null) {
            return const Center(child: Text('This break category no longer exists.'));
          }
          return tournamentAsync.when(
            loading: () => const LoadingView(),
            error: (error, _) => ErrorView(message: 'Could not load the tournament.\n$error'),
            data: (tournament) {
              if (tournament == null) {
                return const Center(child: Text('Tournament not found.'));
              }
              return _CategoryBody(
                category: category,
                format: tournament.format,
                canManage: canManage,
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _onMenu(
    BuildContext context,
    WidgetRef ref,
    String value,
    BreakCategory? category,
    TournamentFormat format,
  ) async {
    if (category == null) return;
    switch (value) {
      case 'edit':
        final teams = ref.read(teamListProvider(tournamentId)).valueOrNull ?? const <Team>[];
        final updated = await showDialog<BreakCategory>(
          context: context,
          builder: (context) => BreakCategoryDialog(
            tournamentId: tournamentId,
            format: format,
            existing: category,
            teams: teams.where((t) => t.type == TeamType.normal).toList(),
          ),
        );
        if (updated != null) await ref.read(breakRepositoryProvider).update(updated);
      case 'delete':
        final router = GoRouter.of(context);
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text('Delete ${category.name}?'),
            content: Text(
              category.roundsGenerated
                  ? 'This deletes the category, its break, and every elimination round it '
                      'generated - including any ballots entered in those rounds. '
                      'Preliminary rounds are not affected. This cannot be undone.'
                  : 'This deletes the category and its computed break. This cannot be undone.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Delete'),
              ),
            ],
          ),
        );
        if (confirmed != true) return;
        // Rounds first: if this fails, the category is still there and the
        // admin can retry. Deleting the category first would leave
        // elimination rounds pointing at a breakCategoryId that no longer
        // exists, with nothing in the UI able to reach them.
        await ref.read(roundRepositoryProvider).deleteEliminationRoundsFor(
              tournamentId: tournamentId,
              breakCategoryId: category.id,
            );
        await ref.read(breakRepositoryProvider).delete(tournamentId, category.id);
        router.go('/admin/tournaments/$tournamentId/break');
    }
  }
}

class _CategoryBody extends ConsumerWidget {
  const _CategoryBody({
    required this.category,
    required this.format,
    required this.canManage,
  });

  final BreakCategory category;
  final TournamentFormat format;
  final bool canManage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final teams = ref.watch(teamListProvider(category.tournamentId)).valueOrNull ?? const <Team>[];
    final teamsById = {for (final t in teams) t.id: t};
    final rounds = ref.watch(roundListProvider(category.tournamentId)).valueOrNull ?? const <Round>[];
    final eliminationRounds = rounds.where((r) => r.breakCategoryId == category.id).toList()
      ..sort((a, b) => (a.eliminationSeq ?? 0).compareTo(b.eliminationSeq ?? 0));

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        if (canManage) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: () => _computeBreak(context, ref),
                icon: const Icon(Icons.calculate_outlined),
                label: Text(category.isComputed ? 'Recompute break' : 'Compute break'),
              ),
              OutlinedButton.icon(
                onPressed: category.isComputed ? () => _generateRounds(context, ref) : null,
                icon: const Icon(Icons.account_tree_outlined),
                label: Text(
                  category.roundsGenerated ? 'Regenerate rounds' : 'Generate elimination rounds',
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
        ],
        if (category.warnings.isNotEmpty) ...[
          Card(
            margin: EdgeInsets.zero,
            color: Theme.of(context).colorScheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.warning_amber_rounded, size: 18),
                      const SizedBox(width: 8),
                      Text(
                        'Check before announcing',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (final warning in category.warnings)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text('- $warning'),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
        if (!category.isComputed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Center(
              child: Text(
                'The break has not been computed yet.\n\nIt is calculated from confirmed '
                'preliminary results, so run it once every prelim ballot is in.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          )
        else ...[
          Text('Breaking teams', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Card(
            margin: EdgeInsets.zero,
            child: Column(
              children: [
                for (final entry in category.entries)
                  ListTile(
                    dense: true,
                    leading: SizedBox(
                      width: 32,
                      child: Text(
                        '${entry.seed}',
                        style: Theme.of(context).textTheme.titleMedium,
                        textAlign: TextAlign.center,
                      ),
                    ),
                    title: Text(teamsById[entry.teamId]?.reference ?? 'Unknown team'),
                    subtitle: Text(
                      '${entry.points} points - '
                      '${entry.speakerScoreTotal.toStringAsFixed(1)} speaks - rank ${entry.rank}',
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 24),
        ],
        if (eliminationRounds.isNotEmpty) ...[
          Text('Elimination rounds', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final round in eliminationRounds)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: CircleAvatar(child: Text('${(round.eliminationSeq ?? 0) + 1}')),
                title: Text(round.name),
                subtitle: Text(
                  round.drawGenerated ? 'Draw generated' : 'Waiting on the previous round',
                ),
                trailing: canManage && !round.drawGenerated && (round.eliminationSeq ?? 0) > 0
                    ? TextButton(
                        onPressed: () => _drawNext(context, ref, eliminationRounds, round),
                        child: const Text('Draw'),
                      )
                    : const Icon(Icons.chevron_right),
                onTap: () => context.go(
                  '/admin/tournaments/${category.tournamentId}/draw/${round.id}',
                ),
              ),
            ),
        ],
      ],
    );
  }

  Future<void> _computeBreak(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);

    if (category.roundsGenerated) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Recompute the break?'),
          content: const Text(
            'Elimination rounds have already been generated from the current break. '
            'Recomputing changes the seeds but does not redraw those rounds - you will '
            'need to regenerate them afterward, which discards any ballots already '
            'entered in them.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Recompute'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    try {
      final result = await ref.read(breakServiceProvider).computeBreak(
            category: category,
            format: format,
          );
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            result.hasWarnings
                ? '${result.entries.length} teams break, with '
                    '${result.warnings.length} thing(s) to check.'
                : '${result.entries.length} teams break, no problems found.',
          ),
        ),
      );
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text('Could not compute the break.\n$error')));
    }
  }

  Future<void> _generateRounds(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          category.roundsGenerated ? 'Regenerate elimination rounds?' : 'Generate elimination rounds?',
        ),
        content: Text(
          category.roundsGenerated
              ? 'This deletes every elimination round already created for ${category.name}, '
                  'along with their rooms and any ballots entered in them, and builds the '
                  'bracket again from the current seeds. Preliminary rounds are untouched.'
              : 'This creates '
                  '${BracketGenerator.roundsNeeded(category.entries.length, format)} '
                  'elimination round(s) for ${category.name} and draws the first one from '
                  'the break seeds.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(category.roundsGenerated ? 'Regenerate' : 'Generate'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      final outcome = await ref.read(breakServiceProvider).generateEliminationRounds(
            category: category,
            format: format,
          );
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            outcome.hasWarnings
                ? '${outcome.roundName} drawn with ${outcome.roomCount} room(s) - '
                    '${outcome.warnings.first}'
                : '${outcome.roundName} drawn with ${outcome.roomCount} room(s).',
          ),
        ),
      );
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not generate the bracket.\n$error')),
      );
    }
  }

  Future<void> _drawNext(
    BuildContext context,
    WidgetRef ref,
    List<Round> eliminationRounds,
    Round target,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final previous = eliminationRounds.firstWhere(
      (r) => (r.eliminationSeq ?? 0) == (target.eliminationSeq ?? 0) - 1,
      orElse: () => target,
    );
    if (previous.id == target.id) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not find the round before this one.')),
      );
      return;
    }

    try {
      final outcome = await ref.read(breakServiceProvider).drawNextRound(
            category: category,
            previousRound: previous,
            format: format,
          );
      messenger.showSnackBar(
        SnackBar(content: Text('${outcome.roundName} drawn with ${outcome.roomCount} room(s).')),
      );
    } catch (error) {
      // StateError's message carries the specific reason (usually
      // unconfirmed ballots), which is exactly what the admin needs to see.
      final message = error is StateError ? error.message : '$error';
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  }
}
