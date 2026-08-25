import '../../ballots/data/ballot_repository.dart';
import '../../draw/data/debate_repository.dart';
import '../../draw/data/round_repository.dart';
import '../../draw/domain/round.dart';
import '../../participants/data/team_repository.dart';
import '../../standings/domain/standings_calculator.dart';
import '../../tournaments/domain/tournament.dart';
import '../domain/public_standings_release.dart';
import 'public_release_repository.dart';

/// What was published, so the admin gets a specific confirmation rather than
/// "done" - the round list is the part they need to check.
class PublishOutcome {
  const PublishOutcome({
    required this.includedRoundNames,
    required this.withheldRoundNames,
    required this.teamCount,
  });

  final List<String> includedRoundNames;

  /// Rounds deliberately left out, and why matters: a silent round or a round
  /// whose results aren't released yet. Reported so an admin who expected a
  /// round to appear finds out here rather than from a competitor.
  final List<String> withheldRoundNames;

  final int teamCount;
}

class PublicReleaseService {
  PublicReleaseService({
    required this.releaseRepository,
    required this.roundRepository,
    required this.debateRepository,
    required this.ballotRepository,
    required this.teamRepository,
  });

  final PublicReleaseRepository releaseRepository;
  final RoundRepository roundRepository;
  final DebateRepository debateRepository;
  final BallotRepository ballotRepository;
  final TeamRepository teamRepository;

  /// Recomputes the public standings from released prelim results and saves
  /// the snapshot.
  ///
  /// The round filter is the whole point of this method, and it is stricter
  /// than the admin standings screen on purpose:
  ///   - preliminary only, because elimination rounds don't feed the table
  ///   - `resultsReleased`, because an unreleased round's results are not
  ///     public information
  ///   - not `silent`, because a silent round exists precisely so that teams
  ///     can't infer the break from it
  ///
  /// The admin screen shows everything including silent rounds; this shows
  /// only what an admin has agreed to publish. Computing both from the same
  /// StandingsCalculator is what keeps them consistent where they overlap.
  Future<PublishOutcome> publishStandings({
    required String tournamentId,
    required TournamentFormat format,
  }) async {
    final allRounds = await roundRepository.watchByTournament(tournamentId).first;
    final prelims = allRounds.where((r) => r.stage == RoundStage.preliminary).toList();
    final included = prelims.where((r) => r.resultsReleased && !r.silent).toList();
    final withheld = prelims.where((r) => !r.resultsReleased || r.silent).toList();

    final teams = await teamRepository.watchByTournament(tournamentId).first;
    final debates = await debateRepository.fetchAllForRounds(
      tournamentId,
      included.map((r) => r.id).toList(),
    );
    final ballots = await ballotRepository.fetchConfirmedForDebates(tournamentId, debates);

    const calculator = StandingsCalculator();
    final teamStandings = calculator.computeTeamStandings(
      teams: teams,
      prelimBallots: ballots,
      format: format,
    );
    final speakerStandings =
        calculator.computeSpeakerStandings(teams: teams, prelimBallots: ballots);

    final teamsById = {for (final t in teams) t.id: t};
    final teamNameBySpeakerId = <String, String>{
      for (final team in teams)
        for (final speaker in team.speakers) speaker.id: team.reference,
    };

    final release = PublicStandingsRelease(
      teams: [
        for (final standing in teamStandings)
          PublicTeamRow(
            rank: standing.rank,
            teamName: teamsById[standing.teamId]?.reference ?? 'Unknown team',
            points: standing.points,
            speakerScoreTotal: standing.speakerScoreTotal,
          ),
      ],
      speakers: [
        for (final standing in speakerStandings)
          PublicSpeakerRow(
            rank: standing.rank,
            name: standing.name,
            teamName: teamNameBySpeakerId[standing.speakerId] ?? '',
            totalScore: standing.totalScore,
          ),
      ],
      includedRoundNames: [for (final round in included) round.name],
    );

    await releaseRepository.saveStandings(tournamentId, release);

    return PublishOutcome(
      includedRoundNames: [for (final round in included) round.name],
      withheldRoundNames: [for (final round in withheld) round.name],
      teamCount: release.teams.length,
    );
  }

  Future<void> unpublishStandings(String tournamentId) {
    return releaseRepository.deleteStandings(tournamentId);
  }
}
