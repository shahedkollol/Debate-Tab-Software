import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/loading_view.dart';
import '../../auth/application/auth_providers.dart';
import '../../draw/application/draw_providers.dart';
import '../../draw/domain/debate.dart';
import '../../draw/domain/debate_side.dart';
import '../../draw/domain/round.dart';
import '../../participants/application/participants_providers.dart';
import '../../participants/domain/team.dart';
import '../../venues/application/venue_providers.dart';
import '../../venues/domain/venue.dart';
import '../application/ballot_providers.dart';
import '../domain/ballot.dart';

// ---------------------------------------------------------------------------
// Ballots overview — two tabs, both complete.
// ---------------------------------------------------------------------------

class BallotsIndexPage extends ConsumerWidget {
  const BallotsIndexPage({super.key, required this.tournamentId});

  final String tournamentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Ballots'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => context.go('/admin/tournaments/$tournamentId'),
          ),
          bottom: const TabBar(tabs: [
            Tab(text: 'By round'),
            Tab(text: 'Audit'),
          ]),
        ),
        body: TabBarView(
          children: [
            _ByRoundTab(tournamentId: tournamentId),
            _AuditTab(tournamentId: tournamentId),
          ],
        ),
      ),
    );
  }
}

// ============================= BY ROUND TAB ================================

class _ByRoundTab extends ConsumerWidget {
  const _ByRoundTab({required this.tournamentId});

  final String tournamentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref.watch(roundListProvider(tournamentId)).when(
          loading: () => const LoadingView(),
          error: (e, _) => ErrorView(message: 'Could not load rounds.\n$e'),
          data: (rounds) {
            if (rounds.isEmpty) {
              return const Center(child: Text('No rounds yet.'));
            }
            return ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: rounds.length,
              itemBuilder: (context, index) {
                final round = rounds[index];
                return _RoundExpansionTile(
                  tournamentId: tournamentId,
                  round: round,
                );
              },
            );
          },
        );
  }
}

/// One round as an expandable section. Collapsed: round name + summary chip.
/// Expanded: every debate room with teams, venue, and ballot status.
class _RoundExpansionTile extends ConsumerWidget {
  const _RoundExpansionTile({
    required this.tournamentId,
    required this.round,
  });

  final String tournamentId;
  final Round round;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final debatesAsync =
        ref.watch(debateListProvider((tournamentId, round.id)));
    final teams =
        ref.watch(teamListProvider(tournamentId)).valueOrNull ?? const <Team>[];
    final teamsById = {for (final t in teams) t.id: t};
    final venues = ref.watch(venueListProvider(tournamentId)).valueOrNull ??
        const <Venue>[];
    final venuesById = {for (final v in venues) v.id: v};

    return debatesAsync.when(
      loading: () => ListTile(
        title: Text(round.name),
        subtitle: const Text('Loading…'),
      ),
      error: (e, _) => ListTile(
        title: Text(round.name),
        subtitle: Text('Error: $e'),
      ),
      data: (debates) {
        if (debates.isEmpty) {
          return ListTile(
            title: Text(round.name),
            subtitle: const Text('No draw generated'),
            trailing: Chip(
              label: const Text('0 rooms'),
              backgroundColor:
                  Theme.of(context).colorScheme.surfaceContainerHighest,
            ),
          );
        }

        return ExpansionTile(
          title: Text(round.name),
          subtitle: Text(
            '${round.stage.label}  ·  ${debates.length} room${debates.length == 1 ? '' : 's'}',
          ),
          trailing: _RoundBallotSummaryChip(
            tournamentId: tournamentId,
            round: round,
            debates: debates,
          ),
          children: [
            for (final debate in debates)
              _ByRoundDebateCard(
                tournamentId: tournamentId,
                roundId: round.id,
                debate: debate,
                teamsById: teamsById,
                venuesById: venuesById,
              ),
            const SizedBox(height: 8),
          ],
        );
      },
    );
  }
}

/// Shows "X / Y confirmed" as a chip next to the expansion arrow.
class _RoundBallotSummaryChip extends ConsumerWidget {
  const _RoundBallotSummaryChip({
    required this.tournamentId,
    required this.round,
    required this.debates,
  });

  final String tournamentId;
  final Round round;
  final List<Debate> debates;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FutureBuilder<int>(
      future: _countConfirmed(ref),
      builder: (context, snap) {
        final confirmed = snap.data ?? 0;
        final total = debates.length;
        final allDone = confirmed == total && total > 0;
        return Chip(
          avatar: Icon(
            allDone ? Icons.check_circle : Icons.pending_outlined,
            size: 18,
            color: allDone
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).colorScheme.outline,
          ),
          label: Text('$confirmed / $total'),
        );
      },
    );
  }

  Future<int> _countConfirmed(WidgetRef ref) async {
    final ballotRepo = ref.read(ballotRepositoryProvider);
    final confirmed =
        await ballotRepo.fetchConfirmedForDebates(tournamentId, debates);
    // Count unique debates that have at least one confirmed ballot.
    return confirmed.map((b) => b.debateId).toSet().length;
  }
}

/// One room in the "By round" tab: teams, venue, ballot status icon, tap to
/// navigate to the per-room ballot page.
class _ByRoundDebateCard extends ConsumerWidget {
  const _ByRoundDebateCard({
    required this.tournamentId,
    required this.roundId,
    required this.debate,
    required this.teamsById,
    required this.venuesById,
  });

  final String tournamentId;
  final String roundId;
  final Debate debate;
  final Map<String, Team> teamsById;
  final Map<String, Venue> venuesById;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ballotsAsync = ref.watch(
      ballotListProvider((tournamentId, roundId, debate.id)),
    );

    final teamNames = debate.teams
        .map((e) =>
            '${e.side.shortLabel}: ${teamsById[e.teamId]?.reference ?? "?"}')
        .join('  ·  ');
    final venueName = debate.venueId != null
        ? venuesById[debate.venueId]?.name ?? 'Unknown venue'
        : null;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Card(
        margin: EdgeInsets.zero,
        child: ListTile(
          onTap: () => context.go(
            '/admin/tournaments/$tournamentId/draw/$roundId/ballot/${debate.id}',
          ),
          title: Text(teamNames, style: const TextStyle(fontSize: 13)),
          subtitle: venueName != null ? Text(venueName) : null,
          trailing: ballotsAsync.when(
            loading: () => const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            error: (_, __) => const Tooltip(
              message: 'Could not load ballots',
              child: Icon(Icons.error_outline, color: Colors.red),
            ),
            data: (ballots) => _ballotStatusIcon(context, ballots),
          ),
        ),
      ),
    );
  }

  Widget _ballotStatusIcon(BuildContext context, List<Ballot> ballots) {
    if (ballots.isEmpty) {
      return Tooltip(
        message: 'No ballots submitted',
        child: Icon(Icons.cancel_outlined,
            color: Theme.of(context).colorScheme.error),
      );
    }
    final hasConfirmed = ballots.any((b) => b.confirmed && !b.discarded);
    if (hasConfirmed) {
      return Tooltip(
        message: 'Confirmed',
        child: Icon(Icons.check_circle,
            color: Theme.of(context).colorScheme.primary),
      );
    }
    return Tooltip(
      message: '${ballots.length} submitted, none confirmed',
      child: Icon(Icons.warning_amber_rounded,
          color: Theme.of(context).colorScheme.tertiary),
    );
  }
}

// =============================== AUDIT TAB =================================

class _AuditTab extends ConsumerWidget {
  const _AuditTab({required this.tournamentId});

  final String tournamentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref.watch(roundListProvider(tournamentId)).when(
          loading: () => const LoadingView(),
          error: (e, _) => ErrorView(message: 'Could not load rounds.\n$e'),
          data: (rounds) {
            if (rounds.isEmpty) {
              return const Center(child: Text('No rounds yet.'));
            }
            return ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: rounds.length,
              itemBuilder: (context, index) {
                final round = rounds[index];
                return _AuditRoundSection(
                  tournamentId: tournamentId,
                  round: round,
                );
              },
            );
          },
        );
  }
}

/// Audit view of one round. Fetches *all* ballots (not just confirmed) and
/// groups them by debate for the full submission trail.
class _AuditRoundSection extends ConsumerStatefulWidget {
  const _AuditRoundSection({
    required this.tournamentId,
    required this.round,
  });

  final String tournamentId;
  final Round round;

  @override
  ConsumerState<_AuditRoundSection> createState() => _AuditRoundSectionState();
}

class _AuditRoundSectionState extends ConsumerState<_AuditRoundSection> {
  Future<_AuditRoundData>? _dataFuture;

  @override
  void initState() {
    super.initState();
    _dataFuture = _fetchData();
  }

  Future<_AuditRoundData> _fetchData() async {
    final debateRepo = ref.read(debateRepositoryProvider);
    final ballotRepo = ref.read(ballotRepositoryProvider);
    final debates = await debateRepo.fetchAllForRounds(
      widget.tournamentId,
      [widget.round.id],
    );
    final allBallots = await ballotRepo.fetchAllForDebates(
      widget.tournamentId,
      debates,
    );
    // Group ballots by debateId.
    final grouped = <String, List<Ballot>>{};
    for (final b in allBallots) {
      grouped.putIfAbsent(b.debateId, () => []).add(b);
    }
    return _AuditRoundData(debates: debates, ballotsByDebate: grouped);
  }

  void _refresh() {
    setState(() {
      _dataFuture = _fetchData();
    });
  }

  @override
  Widget build(BuildContext context) {
    final teams =
        ref.watch(teamListProvider(widget.tournamentId)).valueOrNull ??
            const <Team>[];
    final teamsById = {for (final t in teams) t.id: t};
    final venues =
        ref.watch(venueListProvider(widget.tournamentId)).valueOrNull ??
            const <Venue>[];
    final venuesById = {for (final v in venues) v.id: v};
    final profile = ref.watch(currentUserProfileProvider).valueOrNull;
    final canManage = profile?.isAdminOf(widget.tournamentId) ?? false;

    return FutureBuilder<_AuditRoundData>(
      future: _dataFuture,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return ListTile(
            title: Text(widget.round.name),
            subtitle: const Text('Loading…'),
          );
        }
        if (snap.hasError) {
          return ListTile(
            title: Text(widget.round.name),
            subtitle: Text('Error: ${snap.error}'),
          );
        }

        final data = snap.data!;
        final debates = data.debates;
        final ballotsByDebate = data.ballotsByDebate;

        // Compute summary stats.
        final totalDebates = debates.length;
        final allBallots = ballotsByDebate.values.expand((b) => b).toList();
        final confirmedCount =
            allBallots.where((b) => b.confirmed && !b.discarded).length;
        final discardedCount = allBallots.where((b) => b.discarded).length;
        final pendingCount =
            allBallots.where((b) => !b.confirmed && !b.discarded).length;
        final debatesWithConfirmed = ballotsByDebate.entries
            .where((e) => e.value.any((b) => b.confirmed && !b.discarded))
            .length;
        final missingCount = totalDebates - debatesWithConfirmed;

        if (debates.isEmpty) {
          return ListTile(
            title: Text(widget.round.name),
            subtitle: const Text('No draw generated'),
          );
        }

        return ExpansionTile(
          title: Text(widget.round.name),
          subtitle: Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              _statChip(
                  context,
                  Icons.check_circle,
                  '$confirmedCount confirmed',
                  Theme.of(context).colorScheme.primary),
              _statChip(
                  context,
                  Icons.pending_outlined,
                  '$pendingCount pending',
                  Theme.of(context).colorScheme.tertiary),
              if (discardedCount > 0)
                _statChip(
                    context,
                    Icons.delete_outline,
                    '$discardedCount discarded',
                    Theme.of(context).colorScheme.error),
              if (missingCount > 0)
                _statChip(
                    context,
                    Icons.cancel_outlined,
                    '$missingCount room${missingCount == 1 ? '' : 's'} missing',
                    Theme.of(context).colorScheme.error),
            ],
          ),
          children: [
            for (final debate in debates)
              _AuditDebateCard(
                tournamentId: widget.tournamentId,
                roundId: widget.round.id,
                debate: debate,
                ballots: ballotsByDebate[debate.id] ?? const [],
                teamsById: teamsById,
                venuesById: venuesById,
                canManage: canManage,
                onChanged: _refresh,
              ),
            const SizedBox(height: 8),
          ],
        );
      },
    );
  }

  Widget _statChip(
      BuildContext context, IconData icon, String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 3),
        Text(label, style: TextStyle(fontSize: 12, color: color)),
      ],
    );
  }
}

class _AuditRoundData {
  const _AuditRoundData({required this.debates, required this.ballotsByDebate});
  final List<Debate> debates;
  final Map<String, List<Ballot>> ballotsByDebate;
}

/// Audit view of one debate room: lists every ballot with full metadata and
/// admin actions.
class _AuditDebateCard extends StatelessWidget {
  const _AuditDebateCard({
    required this.tournamentId,
    required this.roundId,
    required this.debate,
    required this.ballots,
    required this.teamsById,
    required this.venuesById,
    required this.canManage,
    required this.onChanged,
  });

  final String tournamentId;
  final String roundId;
  final Debate debate;
  final List<Ballot> ballots;
  final Map<String, Team> teamsById;
  final Map<String, Venue> venuesById;
  final bool canManage;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final teamNames = debate.teams
        .map((e) =>
            '${e.side.shortLabel}: ${teamsById[e.teamId]?.reference ?? "?"}')
        .join('  ·  ');
    final venueName =
        debate.venueId != null ? venuesById[debate.venueId]?.name : null;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Room header
              Row(
                children: [
                  Expanded(
                    child: Text(teamNames,
                        style: Theme.of(context).textTheme.titleSmall),
                  ),
                  if (venueName != null)
                    Chip(
                      label:
                          Text(venueName, style: const TextStyle(fontSize: 11)),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
              if (ballots.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'No ballots submitted',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                )
              else ...[
                const Divider(height: 16),
                for (var i = 0; i < ballots.length; i++)
                  _AuditBallotRow(
                    index: i,
                    ballot: ballots[i],
                    allBallots: ballots,
                    teamsById: teamsById,
                    tournamentId: tournamentId,
                    roundId: roundId,
                    debateId: debate.id,
                    canManage: canManage,
                    onChanged: onChanged,
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// One ballot row in the audit view with full metadata and admin actions.
class _AuditBallotRow extends ConsumerWidget {
  const _AuditBallotRow({
    required this.index,
    required this.ballot,
    required this.allBallots,
    required this.teamsById,
    required this.tournamentId,
    required this.roundId,
    required this.debateId,
    required this.canManage,
    required this.onChanged,
  });

  final int index;
  final Ballot ballot;
  final List<Ballot> allBallots;
  final Map<String, Team> teamsById;
  final String tournamentId;
  final String roundId;
  final String debateId;
  final bool canManage;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final winners = ballot.teamScores
        .where((t) => t.win)
        .map((t) => teamsById[t.teamId]?.reference ?? 'Unknown')
        .toList();
    final submitterLabel = ballot.submitterUid ?? 'unknown';
    final timeLabel = ballot.submittedAt != null
        ? _formatTime(ballot.submittedAt!)
        : 'unknown time';

    Color statusColor;
    String statusLabel;
    IconData statusIcon;
    if (ballot.discarded) {
      statusColor = Theme.of(context).colorScheme.error;
      statusLabel = 'Discarded';
      statusIcon = Icons.delete_outline;
    } else if (ballot.confirmed) {
      statusColor = Theme.of(context).colorScheme.primary;
      statusLabel = 'Confirmed';
      statusIcon = Icons.check_circle;
    } else {
      statusColor = Theme.of(context).colorScheme.tertiary;
      statusLabel = 'Pending';
      statusIcon = Icons.pending_outlined;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Status icon
          Padding(
            padding: const EdgeInsets.only(top: 2, right: 8),
            child: Tooltip(
              message: statusLabel,
              child: Icon(statusIcon, size: 20, color: statusColor),
            ),
          ),
          // Ballot details
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Ballot ${index + 1}  ·  $statusLabel',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: statusColor,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  winners.isEmpty
                      ? 'No winner recorded'
                      : 'Winner: ${winners.join(", ")}',
                  style: const TextStyle(fontSize: 12.5),
                ),
                const SizedBox(height: 2),
                Text(
                  'Submitter: $submitterLabel  ·  $timeLabel',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                // Speaker score summary
                if (ballot.speakerScores.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      'Speaks: ${ballot.speakerScores.map((s) => s.score.toStringAsFixed(0)).join(', ')}',
                      style: TextStyle(
                        fontSize: 11,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          // Admin actions
          if (canManage)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Confirm / un-confirm
                if (!ballot.discarded)
                  Tooltip(
                    message: ballot.confirmed ? 'Un-confirm' : 'Confirm',
                    child: IconButton(
                      icon: Icon(
                        ballot.confirmed
                            ? Icons.check_circle
                            : Icons.check_circle_outline,
                        color: ballot.confirmed
                            ? Theme.of(context).colorScheme.primary
                            : null,
                      ),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _toggleConfirm(ref),
                    ),
                  ),
                // Discard / un-discard
                Tooltip(
                  message: ballot.discarded ? 'Restore' : 'Discard',
                  child: IconButton(
                    icon: Icon(
                      ballot.discarded
                          ? Icons.restore_from_trash
                          : Icons.delete_outline,
                      color: ballot.discarded
                          ? Theme.of(context).colorScheme.error
                          : null,
                    ),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _toggleDiscard(ref),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  /// Confirm this ballot and un-confirm any sibling that was previously
  /// confirmed, so standings never sum two confirmed ballots for the same
  /// room. Mirrors BallotsPage._confirm().
  Future<void> _toggleConfirm(WidgetRef ref) async {
    final repo = ref.read(ballotRepositoryProvider);
    if (ballot.confirmed) {
      // Un-confirm
      await repo.setConfirmed(
        tournamentId: tournamentId,
        roundId: roundId,
        debateId: debateId,
        ballotId: ballot.id,
        confirmed: false,
      );
    } else {
      // Un-confirm any sibling first
      for (final other in allBallots) {
        if (other.id != ballot.id && other.confirmed) {
          await repo.setConfirmed(
            tournamentId: tournamentId,
            roundId: roundId,
            debateId: debateId,
            ballotId: other.id,
            confirmed: false,
          );
        }
      }
      await repo.setConfirmed(
        tournamentId: tournamentId,
        roundId: roundId,
        debateId: debateId,
        ballotId: ballot.id,
        confirmed: true,
      );
    }
    onChanged();
  }

  Future<void> _toggleDiscard(WidgetRef ref) async {
    final repo = ref.read(ballotRepositoryProvider);
    await repo.setDiscarded(
      tournamentId: tournamentId,
      roundId: roundId,
      debateId: debateId,
      ballotId: ballot.id,
      discarded: !ballot.discarded,
    );
    // If we're discarding a confirmed ballot, un-confirm it too.
    if (!ballot.discarded && ballot.confirmed) {
      await repo.setConfirmed(
        tournamentId: tournamentId,
        roundId: roundId,
        debateId: debateId,
        ballotId: ballot.id,
        confirmed: false,
      );
    }
    onChanged();
  }

  String _formatTime(DateTime dt) {
    final d = dt.toLocal();
    return '${d.year}-${_pad(d.month)}-${_pad(d.day)} '
        '${_pad(d.hour)}:${_pad(d.minute)}';
  }

  String _pad(int n) => n.toString().padLeft(2, '0');
}
