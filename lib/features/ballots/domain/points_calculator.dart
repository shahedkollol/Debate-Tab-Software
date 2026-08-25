import '../../participants/domain/team.dart';
import 'ballot.dart';

/// team.id -> total points across the given confirmed ballots. Pulled out
/// as its own function specifically so both DrawService (bracket grouping
/// needs current standings) and StandingsService can call the exact same
/// logic without draw and standings needing to depend on each other -
/// both depend on ballots instead, which depends on neither.
Map<String, int> computePointsFromBallots(List<Ballot> ballots, List<Team> teams) {
  final points = {for (final t in teams) t.id: 0};
  for (final ballot in ballots) {
    for (final teamScore in ballot.teamScores) {
      if (points.containsKey(teamScore.teamId)) {
        points[teamScore.teamId] = points[teamScore.teamId]! + teamScore.points;
      }
    }
  }
  return points;
}
