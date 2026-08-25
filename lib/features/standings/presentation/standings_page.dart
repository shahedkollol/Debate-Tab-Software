import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/loading_view.dart';
import '../../auth/application/auth_providers.dart';
import '../../participants/application/participants_providers.dart';
import '../../participants/domain/team.dart';
import '../../public/application/public_providers.dart';
import '../../tournaments/application/tournament_providers.dart';
import '../../tournaments/domain/tournament.dart';
import '../application/standings_providers.dart';

class StandingsPage extends ConsumerWidget {
  const StandingsPage({super.key, required this.tournamentId});

  final String tournamentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(currentUserProfileProvider).valueOrNull;
    final canManage = profile?.isAdminOf(tournamentId) ?? false;

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => context.go('/admin/tournaments/$tournamentId'),
          ),
          title: const Text('Standings'),
          bottom: const TabBar(tabs: [Tab(text: 'Teams'), Tab(text: 'Speakers')]),
        ),
        body: Column(
          children: [
            if (canManage) _PublishBar(tournamentId: tournamentId),
            Expanded(
              child: TabBarView(
                children: [
                  _TeamStandingsTab(tournamentId: tournamentId),
                  _SpeakerStandingsTab(tournamentId: tournamentId),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Publishing is a separate, explicit action rather than something the public
/// site derives live. This bar exists so an admin can see, without leaving the
/// screen, that the table competitors are looking at is a snapshot and which
/// round it stops at - the two things that go wrong in practice are publishing
/// too early and forgetting to republish after a round.
class _PublishBar extends ConsumerStatefulWidget {
  const _PublishBar({required this.tournamentId});

  final String tournamentId;

  @override
  ConsumerState<_PublishBar> createState() => _PublishBarState();
}

class _PublishBarState extends ConsumerState<_PublishBar> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final releaseAsync = ref.watch(publicStandingsProvider(widget.tournamentId));
    final release = releaseAsync.valueOrNull;
    final published = release != null && !release.isEmpty;

    final String status;
    if (release == null) {
      status = 'Not published to the public site.';
    } else if (release.isEmpty) {
      status = 'Published, but the snapshot is empty.';
    } else if (release.includedRoundNames.isEmpty) {
      status = 'Published with no rounds counted.';
    } else {
      status = 'Public site shows ${release.teams.length} teams after '
          '${release.includedRoundNames.last}.';
    }

    return Container(
      width: double.infinity,
      color: published ? scheme.secondaryContainer : scheme.surfaceContainerHighest,
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Row(
        children: [
          Icon(
            published ? Icons.public : Icons.public_off,
            size: 18,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(status, style: Theme.of(context).textTheme.bodySmall),
          ),
          if (_busy)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else ...[
            TextButton(
              onPressed: _publish,
              child: Text(published ? 'Republish' : 'Publish'),
            ),
            if (published)
              TextButton(
                onPressed: _unpublish,
                child: const Text('Unpublish'),
              ),
          ],
        ],
      ),
    );
  }

  Future<void> _publish() async {
    final tournament = ref.read(tournamentByIdProvider(widget.tournamentId)).valueOrNull;
    if (tournament == null) return;

    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final outcome = await ref.read(publicReleaseServiceProvider).publishStandings(
            tournamentId: widget.tournamentId,
            format: tournament.format,
          );
      if (!mounted) return;
      // The withheld list is the important half of this message. Silent and
      // unreleased rounds are excluded by design, and an admin who expected
      // them to count needs to learn that here, not from a competitor.
      final withheld = outcome.withheldRoundNames.isEmpty
          ? ''
          : ' Withheld: ${outcome.withheldRoundNames.join(', ')}.';
      final included = outcome.includedRoundNames.isEmpty
          ? 'No rounds counted - nothing is released yet.'
          : 'Published ${outcome.teamCount} teams from '
              '${outcome.includedRoundNames.join(', ')}.';
      messenger.showSnackBar(
        SnackBar(content: Text('$included$withheld'), duration: const Duration(seconds: 6)),
      );
    } catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text('Could not publish.\n$error')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _unpublish() async {
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Unpublish standings?'),
        content: const Text(
          'The Standings tab on the public site will go back to "not published '
          'yet". The underlying results are untouched, so you can publish again '
          'at any time.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Unpublish'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _busy = true);
    try {
      await ref.read(publicReleaseServiceProvider).unpublishStandings(widget.tournamentId);
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Standings removed from the public site.')),
      );
    } catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text('Could not unpublish.\n$error')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

class _TeamStandingsTab extends ConsumerWidget {
  const _TeamStandingsTab({required this.tournamentId});

  final String tournamentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tournamentAsync = ref.watch(tournamentByIdProvider(tournamentId));

    return tournamentAsync.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(message: 'Could not load tournament.\n$e'),
      data: (tournament) {
        if (tournament == null) return const Center(child: Text('Tournament not found.'));
        final standingsAsync = ref.watch(
          standingsProvider((tournamentId: tournamentId, format: tournament.format)),
        );
        final teams = ref.watch(teamListProvider(tournamentId)).valueOrNull ?? const <Team>[];
        final teamsById = {for (final t in teams) t.id: t};

        return standingsAsync.when(
          loading: () => const LoadingView(),
          error: (e, _) => ErrorView(message: 'Could not compute standings.\n$e'),
          data: (result) {
            if (result.teams.isEmpty) {
              return const Center(child: Text('No confirmed results yet.'));
            }
            final isBp = tournament.format == TournamentFormat.bp;
            return SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columns: [
                  const DataColumn(label: Text('Rank')),
                  const DataColumn(label: Text('Team')),
                  const DataColumn(label: Text('Pts'), numeric: true),
                  const DataColumn(label: Text('Spk'), numeric: true),
                  if (isBp) const DataColumn(label: Text('1sts'), numeric: true),
                  if (isBp) const DataColumn(label: Text('2nds'), numeric: true),
                  const DataColumn(label: Text('StdDev'), numeric: true),
                ],
                rows: [
                  for (final standing in result.teams)
                    DataRow(
                      cells: [
                        DataCell(Text('${standing.rank}')),
                        DataCell(Text(teamsById[standing.teamId]?.reference ?? 'Unknown')),
                        DataCell(Text('${standing.points}')),
                        DataCell(Text(standing.speakerScoreTotal.toStringAsFixed(1))),
                        if (isBp) DataCell(Text('${standing.firsts}')),
                        if (isBp) DataCell(Text('${standing.seconds}')),
                        DataCell(Text(standing.speakerScoreStdDev.toStringAsFixed(2))),
                      ],
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _SpeakerStandingsTab extends ConsumerWidget {
  const _SpeakerStandingsTab({required this.tournamentId});

  final String tournamentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tournamentAsync = ref.watch(tournamentByIdProvider(tournamentId));

    return tournamentAsync.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(message: 'Could not load tournament.\n$e'),
      data: (tournament) {
        if (tournament == null) return const Center(child: Text('Tournament not found.'));
        final standingsAsync = ref.watch(
          standingsProvider((tournamentId: tournamentId, format: tournament.format)),
        );

        return standingsAsync.when(
          loading: () => const LoadingView(),
          error: (e, _) => ErrorView(message: 'Could not compute standings.\n$e'),
          data: (result) {
            if (result.speakers.isEmpty) {
              return const Center(child: Text('No confirmed results yet.'));
            }
            return SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columns: const [
                  DataColumn(label: Text('Rank')),
                  DataColumn(label: Text('Speaker')),
                  DataColumn(label: Text('Total'), numeric: true),
                ],
                rows: [
                  for (final standing in result.speakers)
                    DataRow(
                      cells: [
                        DataCell(Text('${standing.rank}')),
                        DataCell(Text(standing.name)),
                        DataCell(Text(standing.totalScore.toStringAsFixed(1))),
                      ],
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
