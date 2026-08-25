import 'debate.dart';
import 'debate_side.dart';
import 'draw_generator.dart';

/// How many times has each team held each side, across every past debate
/// this tournament? Feeds DrawGenerator's BP position-balancing step.
/// Unlike points (see draw_providers.dart), this works correctly right now
/// - side history lives on the Debate document itself, no dependency on
/// Ballots existing.
Map<String, Map<DebateSide, int>> computePositionHistory(List<Debate> pastDebates) {
  final history = <String, Map<DebateSide, int>>{};
  for (final debate in pastDebates) {
    for (final entry in debate.teams) {
      final teamHistory = history.putIfAbsent(entry.teamId, () => {});
      teamHistory[entry.side] = (teamHistory[entry.side] ?? 0) + 1;
    }
  }
  return history;
}

/// Every pair of teams that has already shared a room this tournament,
/// keyed via DrawGenerator.matchupKey so lookups match regardless of
/// argument order.
Set<String> computePastMatchupKeys(List<Debate> pastDebates) {
  final keys = <String>{};
  for (final debate in pastDebates) {
    final teamIds = debate.teams.map((t) => t.teamId).toList();
    for (var i = 0; i < teamIds.length; i++) {
      for (var j = i + 1; j < teamIds.length; j++) {
        keys.add(DrawGenerator.matchupKey(teamIds[i], teamIds[j]));
      }
    }
  }
  return keys;
}
