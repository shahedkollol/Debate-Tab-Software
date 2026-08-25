import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/loading_view.dart';
import '../../auth/application/auth_providers.dart';
import '../../draw/application/draw_providers.dart';
import '../../draw/domain/debate.dart';
import '../../motions/application/motion_providers.dart';
import '../../participants/application/participants_providers.dart';
import '../../participants/domain/team.dart';
import '../../tournaments/application/tournament_providers.dart';
import '../../tournaments/domain/tournament.dart';
import '../application/ballot_providers.dart';
import '../domain/ballot.dart';
import '../domain/speech_scoring.dart';

class _SpeechSlot {
  _SpeechSlot({required this.teamId, required this.speechType, this.speakerId})
      : scoreController = TextEditingController();

  final String teamId;
  final SpeechType speechType;
  String? speakerId;
  final TextEditingController scoreController;
  bool discardedFromRanking = false;
}

class BallotFormPage extends ConsumerStatefulWidget {
  const BallotFormPage({
    super.key,
    required this.tournamentId,
    required this.roundId,
    required this.debateId,
    this.judgeAdjudicatorId,
    this.judgeToken,
  });

  final String tournamentId;
  final String roundId;
  final String debateId;

  /// Set only when reached via /judge/{id}/{token} instead of the admin
  /// route - both present or both null, never one alone. When set, the
  /// submission includes these so firestore.rules can verify the token
  /// without requiring a signed-in session at all.
  final String? judgeAdjudicatorId;
  final String? judgeToken;

  @override
  ConsumerState<BallotFormPage> createState() => _BallotFormPageState();
}

class _BallotFormPageState extends ConsumerState<BallotFormPage> {
  final List<_SpeechSlot> _slots = [];
  bool _slotsBuilt = false;

  String? _motionId;
  final List<String?> _rankAssignments = [null, null, null, null];
  String? _winningTeamId;

  bool _isSubmitting = false;
  String? _errorText;

  @override
  void dispose() {
    for (final slot in _slots) {
      slot.scoreController.dispose();
    }
    super.dispose();
  }

  void _buildSlots(List<Team> debateTeams, TournamentFormat format) {
    if (_slotsBuilt) return;
    _slotsBuilt = true;
    for (final team in debateTeams) {
      for (final speaker in team.speakers) {
        _slots.add(
          _SpeechSlot(teamId: team.id, speechType: SpeechType.substantive, speakerId: speaker.id),
        );
      }
      if (format.hasReplySpeeches) {
        _slots.add(_SpeechSlot(teamId: team.id, speechType: SpeechType.reply));
      }
    }
  }

  bool _isDuplicate(_SpeechSlot slot) {
    if (slot.speechType != SpeechType.substantive || slot.speakerId == null) return false;
    final count = _slots
        .where((s) =>
            s.teamId == slot.teamId &&
            s.speechType == SpeechType.substantive &&
            s.speakerId == slot.speakerId)
        .length;
    return count > 1;
  }

  List<TeamScoreEntry> _buildTeamScores(TournamentFormat format) {
    if (format == TournamentFormat.bp) {
      const pointsByRank = [3, 2, 1, 0];
      return [
        for (var rank = 0; rank < 4; rank++)
          if (_rankAssignments[rank] != null)
            TeamScoreEntry(
              teamId: _rankAssignments[rank]!,
              points: pointsByRank[rank],
              win: rank == 0,
            ),
      ];
    } else {
      final teamIds = _slots.map((s) => s.teamId).toSet();
      return [
        for (final teamId in teamIds)
          TeamScoreEntry(
            teamId: teamId,
            points: teamId == _winningTeamId ? 1 : 0,
            win: teamId == _winningTeamId,
          ),
      ];
    }
  }

  String? _validateAndBuildError(TournamentFormat format) {
    if (format == TournamentFormat.bp) {
      if (_rankAssignments.contains(null)) return 'Assign a place (1st-4th) to every team.';
      if (_rankAssignments.toSet().length != 4) return 'Each team needs a distinct place.';
    } else {
      if (_winningTeamId == null) return 'Select the winning team.';
    }

    for (final slot in _slots) {
      if (slot.speakerId == null) {
        return 'Every speech needs a speaker assigned.';
      }
      final score = double.tryParse(slot.scoreController.text);
      final range = format.rangeFor(slot.speechType);
      if (score == null || !range.contains(score)) {
        return 'Scores must be between ${range.label} for '
            '${slot.speechType == SpeechType.reply ? "reply" : "constructive"} speeches.';
      }
    }
    return null;
  }

  Future<void> _submit(TournamentFormat format) async {
    final error = _validateAndBuildError(format);
    if (error != null) {
      setState(() => _errorText = error);
      return;
    }
    setState(() {
      _errorText = null;
      _isSubmitting = true;
    });

    final speakerScores = [
      for (final slot in _slots)
        SpeakerScoreEntry(
          speakerId: slot.speakerId!,
          teamId: slot.teamId,
          speechType: slot.speechType,
          score: double.parse(slot.scoreController.text),
          discardedFromRanking: slot.discardedFromRanking,
        ),
    ];

    // registeredUserProvider, not FirebaseAuth.currentUser: judges now reach
    // this page with an anonymous session (PublicSessionGate), so currentUser
    // would hand the audit trail a throwaway uid - indistinguishable from a
    // real account's, identifying nobody, and different on every device. A
    // judge submission is identified by submitterAdjudicatorId + token, which
    // travel with the write and are what firestore.rules actually checks; this
    // field stays 'unknown' for them, as it was before anonymous auth.
    final uid = ref.read(registeredUserProvider).valueOrNull?.uid;

    try {
      await ref.read(ballotRepositoryProvider).submit(
            tournamentId: widget.tournamentId,
            roundId: widget.roundId,
            debateId: widget.debateId,
            submitterUid: uid ?? 'unknown',
            submitterAdjudicatorId: widget.judgeAdjudicatorId,
            submitterToken: widget.judgeToken,
            ballot: Ballot(
              id: '',
              debateId: widget.debateId,
              motionId: _motionId,
              teamScores: _buildTeamScores(format),
              speakerScores: speakerScores,
            ),
          );
      if (mounted) {
        if (widget.judgeAdjudicatorId != null) {
          context.go('/judge/${widget.judgeAdjudicatorId}/${widget.judgeToken}');
        } else {
          context.go(
            '/admin/tournaments/${widget.tournamentId}/draw/${widget.roundId}/ballot/${widget.debateId}',
          );
        }
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tournamentAsync = ref.watch(tournamentByIdProvider(widget.tournamentId));
    final debatesAsync = ref.watch(debateListProvider((widget.tournamentId, widget.roundId)));
    final teamsAsync = ref.watch(teamListProvider(widget.tournamentId));
    final motionsAsync = ref.watch(motionListProvider(widget.tournamentId));

    return Scaffold(
      appBar: AppBar(title: const Text('Submit ballot')),
      body: tournamentAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(message: 'Could not load tournament.\n$e'),
        data: (tournament) {
          if (tournament == null) return const Center(child: Text('Tournament not found.'));

          return debatesAsync.when(
            loading: () => const LoadingView(),
            error: (e, _) => ErrorView(message: 'Could not load the room.\n$e'),
            data: (debates) {
              Debate? debate;
              for (final d in debates) {
                if (d.id == widget.debateId) {
                  debate = d;
                  break;
                }
              }
              if (debate == null) return const Center(child: Text('Room not found.'));

              return teamsAsync.when(
                loading: () => const LoadingView(),
                error: (e, _) => ErrorView(message: 'Could not load teams.\n$e'),
                data: (allTeams) {
                  final teamsById = {for (final t in allTeams) t.id: t};
                  final debateTeams = [
                    for (final entry in debate!.teams)
                      if (teamsById[entry.teamId] != null) teamsById[entry.teamId]!,
                  ];

                  _buildSlots(debateTeams, tournament.format);

                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          motionsAsync.when(
                            loading: () => const LinearProgressIndicator(),
                            error: (_, __) => const Text('Could not load motions'),
                            data: (motions) => DropdownButtonFormField<String?>(
                              initialValue: _motionId,
                              decoration: const InputDecoration(labelText: 'Motion'),
                              items: [
                                const DropdownMenuItem(value: null, child: Text('Not selected')),
                                ...motions.map(
                                  (m) => DropdownMenuItem(
                                    value: m.id,
                                    child: Text(m.text, overflow: TextOverflow.ellipsis),
                                  ),
                                ),
                              ],
                              onChanged: (value) => setState(() => _motionId = value),
                            ),
                          ),
                          const SizedBox(height: 20),
                          Text('Result', style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 8),
                          if (tournament.format == TournamentFormat.bp)
                            _buildBpRanking(debateTeams)
                          else
                            _buildApWinner(debateTeams),
                          const SizedBox(height: 24),
                          Text('Speaker scores', style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 8),
                          for (final team in debateTeams)
                            _buildTeamSpeeches(team, tournament.format),
                          if (_errorText != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              _errorText!,
                              style: TextStyle(color: Theme.of(context).colorScheme.error),
                            ),
                          ],
                          const SizedBox(height: 20),
                          FilledButton(
                            onPressed: _isSubmitting ? null : () => _submit(tournament.format),
                            child: _isSubmitting
                                ? const SizedBox(
                                    height: 18,
                                    width: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Text('Submit ballot'),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildBpRanking(List<Team> debateTeams) {
    const labels = ['1st', '2nd', '3rd', '4th'];
    return Column(
      children: [
        for (var rank = 0; rank < 4; rank++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: DropdownButtonFormField<String?>(
              initialValue: _rankAssignments[rank],
              decoration: InputDecoration(labelText: '${labels[rank]} place'),
              items: debateTeams
                  .map((t) => DropdownMenuItem(value: t.id, child: Text(t.reference)))
                  .toList(),
              onChanged: (value) => setState(() => _rankAssignments[rank] = value),
            ),
          ),
      ],
    );
  }

  Widget _buildApWinner(List<Team> debateTeams) {
    return SegmentedButton<String>(
      segments:
          debateTeams.map((t) => ButtonSegment(value: t.id, label: Text(t.reference))).toList(),
      selected: _winningTeamId == null ? {} : {_winningTeamId!},
      emptySelectionAllowed: true,
      onSelectionChanged: (selection) {
        setState(() => _winningTeamId = selection.isEmpty ? null : selection.first);
      },
    );
  }

  Widget _buildTeamSpeeches(Team team, TournamentFormat format) {
    final teamSlots = _slots.where((s) => s.teamId == team.id).toList();

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(team.reference, style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            for (final slot in teamSlots) _buildSlotRow(slot, team, format),
          ],
        ),
      ),
    );
  }

  Widget _buildSlotRow(_SpeechSlot slot, Team team, TournamentFormat format) {
    final duplicate = _isDuplicate(slot);
    final range = format.rangeFor(slot.speechType);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                flex: 3,
                child: DropdownButtonFormField<String>(
                  initialValue: slot.speakerId,
                  decoration: InputDecoration(
                    labelText: slot.speechType == SpeechType.reply ? 'Reply speaker' : 'Speaker',
                  ),
                  items: team.speakers
                      .map((s) => DropdownMenuItem(value: s.id, child: Text(s.name)))
                      .toList(),
                  onChanged: (value) => setState(() => slot.speakerId = value),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: TextFormField(
                  controller: slot.scoreController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: range.label),
                ),
              ),
            ],
          ),
          if (duplicate)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text(
                  'Covering for an absent teammate \u2014 discard from this '
                  "speaker's personal ranking",
                  style: TextStyle(fontSize: 12.5),
                ),
                value: slot.discardedFromRanking,
                onChanged: (value) => setState(() => slot.discardedFromRanking = value ?? false),
              ),
            ),
        ],
      ),
    );
  }
}
