import '../../ballots/data/ballot_repository.dart';
import '../../ballots/domain/ballot.dart';
import '../../ballots/domain/points_calculator.dart';
import '../../draw/data/debate_repository.dart';
import '../../draw/data/round_repository.dart';
import '../../draw/domain/round.dart';
import '../../participants/data/team_repository.dart';
import '../../participants/domain/team.dart';
import '../../tournaments/domain/tournament.dart';
import '../domain/standings_calculator.dart';

class StandingsService {
  StandingsService({
    required this.roundRepository,
    required this.debateRepository,
    required this.ballotRepository,
    required this.teamRepository,
  });

  final RoundRepository roundRepository;
  final DebateRepository debateRepository;
  final BallotRepository ballotRepository;
  final TeamRepository teamRepository;

  /// Confirmed, non-discarded ballots from every PRELIMINARY round only -
  /// shared by both standings computation and Draw's bracket-by-points
  /// step, so the two never compute points two different ways.
  Future<List<Ballot>> fetchPrelimBallots(String tournamentId) async {
    final allRounds = await roundRepository.watchByTournament(tournamentId).first;
    final prelimRoundIds = allRounds
        .where((r) => r.stage == RoundStage.preliminary)
        .map((r) => r.id)
        .toList();
    final debates = await debateRepository.fetchAllForRounds(tournamentId, prelimRoundIds);
    return ballotRepository.fetchConfirmedForDebates(tournamentId, debates);
  }

  /// team.id -> current point total. Replaces the old stubbed-at-0
  /// placeholder in DrawService, and is the same implementation
  /// DrawService itself calls directly (via computePointsFromBallots) -
  /// this method exists on StandingsService too just for convenience when
  /// something already has a StandingsService in hand.
  Future<Map<String, int>> computeCurrentPoints(String tournamentId, List<Team> teams) async {
    final ballots = await fetchPrelimBallots(tournamentId);
    return computePointsFromBallots(ballots, teams);
  }

  Future<({List<TeamStanding> teams, List<SpeakerStanding> speakers})> computeStandings({
    required String tournamentId,
    required List<Team> teams,
    required TournamentFormat format,
  }) async {
    final ballots = await fetchPrelimBallots(tournamentId);
    const calculator = StandingsCalculator();
    return (
      teams: calculator.computeTeamStandings(
        teams: teams,
        prelimBallots: ballots,
        format: format,
      ),
      speakers: calculator.computeSpeakerStandings(teams: teams, prelimBallots: ballots),
    );
  }
}
