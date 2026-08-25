import '../../adjudicators/domain/adjudicator.dart';
import '../../participants/domain/team.dart';
import 'debate.dart';

/// Two-tier only (direct + institutional) - doesn't yet track "already
/// judged this team in an earlier round," which real Tabbycat also flags
/// as a softer third-tier warning. A reasonable scope cut for a first
/// version; the history-tracking pattern already exists in
/// draw_history.dart if this gets added later.
enum ConflictLevel { none, institutional, direct }

class AllocationConflictChecker {
  const AllocationConflictChecker();

  ConflictLevel checkConflict({
    required Adjudicator candidate,
    required Debate debate,
    required Map<String, Team> teamsById,
    required Map<String, Adjudicator> adjudicatorsById,
  }) {
    final debateTeams = [
      for (final entry in debate.teams)
        if (teamsById[entry.teamId] != null) teamsById[entry.teamId]!,
    ];

    for (final team in debateTeams) {
      if (candidate.conflicts.teamIds.contains(team.id)) return ConflictLevel.direct;
    }

    // Adjudicator-adjudicator conflicts are checked both directions - a
    // conflict entered on either person's own list should count, since
    // conflicts are inherently mutual even if only recorded once.
    for (final entry in debate.panel) {
      if (candidate.conflicts.adjudicatorIds.contains(entry.adjudicatorId)) {
        return ConflictLevel.direct;
      }
      final other = adjudicatorsById[entry.adjudicatorId];
      if (other != null && other.conflicts.adjudicatorIds.contains(candidate.id)) {
        return ConflictLevel.direct;
      }
    }

    for (final team in debateTeams) {
      if (team.institutionId != null &&
          candidate.conflicts.institutionIds.contains(team.institutionId)) {
        return ConflictLevel.institutional;
      }
      // Same-institution-as-the-adjudicator is an inherent bias concern
      // even without an explicit conflict entry - standard debate norm,
      // not just something admins have to remember to list by hand.
      if (candidate.institutionId != null && team.institutionId == candidate.institutionId) {
        return ConflictLevel.institutional;
      }
    }

    return ConflictLevel.none;
  }
}
