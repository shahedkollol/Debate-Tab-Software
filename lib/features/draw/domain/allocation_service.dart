import '../../adjudicators/domain/adjudicator.dart';
import '../../participants/domain/team.dart';
import 'allocation_helper.dart';
import 'debate.dart';

/// Greedy allocation: sorts rooms by bracket (highest first), sorts
/// chair-eligible adjudicators by test score, assigns exactly one chair
/// per room, skipping anyone already used elsewhere this round or
/// flagged with a conflict.
///
/// A genuine simplification vs a full panel: this gives every room a
/// chair as a baseline, and panellists/trainees are added by hand
/// afterward on the allocation page - not the whole-draw joint
/// optimization real Tabbycat's allocator does.
class AllocationService {
  const AllocationService();

  /// [unavailableAdjudicatorIds] comes from the round's availability record.
  /// Excluded from auto-allocation entirely rather than merely deprioritized:
  /// an adjudicator who isn't at the tournament that round can't chair, so
  /// there's no score at which they'd be the right pick.
  List<Debate> autoAllocateChairs({
    required List<Debate> debates,
    required List<Adjudicator> adjudicators,
    required Map<String, Team> teamsById,
    Set<String> unavailableAdjudicatorIds = const {},
  }) {
    final adjudicatorsById = {for (final a in adjudicators) a.id: a};
    final sortedDebates = [...debates]
      ..sort((a, b) => (b.bracket ?? 0).compareTo(a.bracket ?? 0));
    final rankedChairs = adjudicators
        .where((a) => a.chairEligible && !unavailableAdjudicatorIds.contains(a.id))
        .toList()
      ..sort((a, b) => b.testScore.compareTo(a.testScore));

    final usedThisRound = <String>{};
    const checker = AllocationConflictChecker();
    final results = <Debate>[];

    for (final debate in sortedDebates) {
      Adjudicator? chosen;
      for (final candidate in rankedChairs) {
        if (usedThisRound.contains(candidate.id)) continue;
        final conflict = checker.checkConflict(
          candidate: candidate,
          debate: debate,
          teamsById: teamsById,
          adjudicatorsById: adjudicatorsById,
        );
        if (conflict == ConflictLevel.none) {
          chosen = candidate;
          break;
        }
      }
      if (chosen != null) {
        usedThisRound.add(chosen.id);
        results.add(
          debate.copyWith(
            panel: [
              DebateAdjudicatorEntry(adjudicatorId: chosen.id, role: AdjudicatorRole.chair),
            ],
          ),
        );
      } else {
        results.add(debate);
      }
    }
    return results;
  }
}
