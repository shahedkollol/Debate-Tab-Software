import '../../participants/domain/team.dart';
import '../../standings/domain/standings_calculator.dart';
import 'break_category.dart';

class BreakResult {
  const BreakResult({required this.entries, required this.warnings});

  final List<BreakEntry> entries;

  /// Things an admin must look at before announcing. Never fatal - the break
  /// is still returned - because the fix for most of these (a tie at the cut
  /// line, an odd break size) is a human decision, not something the
  /// software should make silently or refuse to proceed on.
  final List<String> warnings;

  bool get hasWarnings => warnings.isNotEmpty;
}

/// Turns final standings into a seeded break. Pure: no Firestore, no
/// Riverpod, no clock - same rule the draw and standings algorithms follow,
/// so the seeding logic can be unit-tested against hand-built standings.
class BreakCalculator {
  const BreakCalculator();

  BreakResult computeBreak({
    required BreakCategory category,
    required List<TeamStanding> standings,
    required Map<String, Team> teamsById,
  }) {
    final warnings = <String>[];

    // Standings arrive already sorted best-first by StandingsCalculator, and
    // that order is preserved here rather than re-sorted: the break has to
    // agree with the published standings exactly, including their tiebreak
    // order, or the two screens contradict each other.
    final candidates = <TeamStanding>[];
    for (final standing in standings) {
      final team = teamsById[standing.teamId];
      // A team missing from the map was deleted after results were entered.
      // Skipped rather than crashing, but called out - the standings and the
      // team list are out of step and someone should know.
      if (team == null) {
        warnings.add('A team in the standings no longer exists and was skipped.');
        continue;
      }
      // Swing teams exist to fill a room and byes are placeholders; neither
      // is a real entry, so neither can break, regardless of results.
      if (team.type != TeamType.normal) continue;
      if (!category.isEligible(team.id)) continue;
      candidates.add(standing);
    }

    if (candidates.length < category.breakSize) {
      warnings.add(
        'Only ${candidates.length} eligible team(s) for a break of ${category.breakSize} - '
        'the bracket will be short.',
      );
    }

    final cut = candidates.length < category.breakSize ? candidates.length : category.breakSize;
    final broken = candidates.take(cut).toList();

    // A tie *across* the cut line is the case that can't be resolved
    // automatically: two teams are genuinely equal on every tiebreaker and
    // only one can break. Flagged by name so the admin can apply whatever
    // their rules say (usually a coin toss or a head-to-head check).
    if (cut > 0 && cut < candidates.length) {
      final lastIn = candidates[cut - 1];
      final firstOut = candidates[cut];
      if (lastIn.rank == firstOut.rank) {
        final tied = candidates
            .where((s) => s.rank == lastIn.rank)
            .map((s) => teamsById[s.teamId]?.reference ?? s.teamId)
            .join(', ');
        warnings.add(
          'Tie on the break line at rank ${lastIn.rank}: $tied. '
          'Only ${cut - candidates.where((s) => s.rank < lastIn.rank).length} of them can break - '
          'resolve this by hand before announcing.',
        );
      }
    }

    return BreakResult(
      entries: [
        for (var i = 0; i < broken.length; i++)
          BreakEntry(
            seed: i + 1,
            teamId: broken[i].teamId,
            points: broken[i].points,
            speakerScoreTotal: broken[i].speakerScoreTotal,
            rank: broken[i].rank,
          ),
      ],
      warnings: warnings,
    );
  }
}
