import 'package:debate_tab_app/features/break_stage/domain/break_calculator.dart';
import 'package:debate_tab_app/features/break_stage/domain/break_category.dart';
import 'package:debate_tab_app/features/participants/domain/team.dart';
import 'package:debate_tab_app/features/standings/domain/standings_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

Team team(String id, {TeamType type = TeamType.normal, String? reference}) {
  return Team(
    id: id,
    tournamentRef: 'tourn',
    reference: reference ?? id.toUpperCase(),
    type: type,
    speakers: const [],
  );
}

/// Standings the way StandingsCalculator hands them over: already sorted
/// best-first, rank filled in. Passing them out of order would be testing a
/// contract BreakCalculator doesn't make.
TeamStanding standing(String teamId, {required int rank, int points = 0, double speaks = 0}) {
  return TeamStanding(
    teamId: teamId,
    points: points,
    speakerScoreTotal: speaks,
    firsts: 0,
    seconds: 0,
    speakerScoreStdDev: 0,
    rank: rank,
  );
}

BreakCategory category({
  required int breakSize,
  Set<String> eligible = const {},
  String name = 'Open',
}) {
  return BreakCategory(
    id: 'cat',
    tournamentId: 'tourn',
    name: name,
    breakSize: breakSize,
    eligibleTeamIds: eligible,
  );
}

void main() {
  const calculator = BreakCalculator();

  test('takes the top N in standings order and seeds them 1..N', () {
    final teams = {for (var i = 1; i <= 6; i++) 't$i': team('t$i')};
    final result = calculator.computeBreak(
      category: category(breakSize: 4),
      standings: [
        for (var i = 1; i <= 6; i++) standing('t$i', rank: i, points: 12 - i),
      ],
      teamsById: teams,
    );

    expect(result.entries.map((e) => e.teamId), ['t1', 't2', 't3', 't4']);
    expect(result.entries.map((e) => e.seed), [1, 2, 3, 4]);
    expect(result.warnings, isEmpty);
  });

  test('snapshots the standings numbers onto each entry', () {
    final result = calculator.computeBreak(
      category: category(breakSize: 1),
      standings: [standing('t1', rank: 1, points: 9, speaks: 604.5)],
      teamsById: {'t1': team('t1')},
    );

    final entry = result.entries.single;
    expect(entry.points, 9);
    expect(entry.speakerScoreTotal, 604.5);
    expect(entry.rank, 1);
  });

  test('swing and bye teams cannot break even with results', () {
    final result = calculator.computeBreak(
      category: category(breakSize: 2),
      standings: [
        standing('swing', rank: 1),
        standing('t1', rank: 2),
        standing('bye', rank: 3),
        standing('t2', rank: 4),
      ],
      teamsById: {
        'swing': team('swing', type: TeamType.swing),
        'bye': team('bye', type: TeamType.bye),
        't1': team('t1'),
        't2': team('t2'),
      },
    );

    expect(result.entries.map((e) => e.teamId), ['t1', 't2']);
    // Skipping them isn't a warning - they were never candidates.
    expect(result.warnings, isEmpty);
  });

  test('a restricted category only considers its eligible teams', () {
    final result = calculator.computeBreak(
      category: category(breakSize: 2, eligible: {'t2', 't4'}, name: 'ESL'),
      standings: [
        for (var i = 1; i <= 4; i++) standing('t$i', rank: i),
      ],
      teamsById: {for (var i = 1; i <= 4; i++) 't$i': team('t$i')},
    );

    expect(result.entries.map((e) => e.teamId), ['t2', 't4']);
    // Seeds renumber from 1 within the category, they don't inherit the
    // open-break ranking.
    expect(result.entries.map((e) => e.seed), [1, 2]);
  });

  test('an empty eligibility set means every normal team is eligible', () {
    final result = calculator.computeBreak(
      category: category(breakSize: 2),
      standings: [standing('t1', rank: 1), standing('t2', rank: 2)],
      teamsById: {'t1': team('t1'), 't2': team('t2')},
    );
    expect(result.entries, hasLength(2));
  });

  test('warns and shortens when there are fewer eligible teams than the break size', () {
    final result = calculator.computeBreak(
      category: category(breakSize: 8),
      standings: [standing('t1', rank: 1), standing('t2', rank: 2)],
      teamsById: {'t1': team('t1'), 't2': team('t2')},
    );

    expect(result.entries, hasLength(2));
    expect(result.hasWarnings, isTrue);
    expect(result.warnings.single, contains('Only 2 eligible team(s)'));
  });

  test('warns when a tie straddles the cut line, naming the teams', () {
    final result = calculator.computeBreak(
      category: category(breakSize: 2),
      standings: [
        standing('t1', rank: 1, points: 9),
        // t2 and t3 are genuinely level on every tiebreaker: same rank.
        standing('t2', rank: 2, points: 6),
        standing('t3', rank: 2, points: 6),
      ],
      teamsById: {
        't1': team('t1', reference: 'Oxford A'),
        't2': team('t2', reference: 'Cambridge B'),
        't3': team('t3', reference: 'Durham A'),
      },
    );

    expect(result.entries.map((e) => e.teamId), ['t1', 't2']);
    expect(result.hasWarnings, isTrue);
    final warning = result.warnings.single;
    expect(warning, contains('Tie on the break line at rank 2'));
    expect(warning, contains('Cambridge B'));
    expect(warning, contains('Durham A'));
    // One of the two tied teams can break, and the message has to say so -
    // that's the number the admin acts on.
    expect(warning, contains('Only 1 of them can break'));
  });

  test('no tie warning when the cut line falls between different ranks', () {
    final result = calculator.computeBreak(
      category: category(breakSize: 2),
      standings: [
        standing('t1', rank: 1),
        standing('t2', rank: 2),
        standing('t3', rank: 3),
      ],
      teamsById: {for (var i = 1; i <= 3; i++) 't$i': team('t$i')},
    );
    expect(result.warnings, isEmpty);
  });

  test('no tie warning when everyone eligible breaks anyway', () {
    // t1 and t2 are tied, but the cut is below both of them, so the tie has
    // no consequence and shouldn't be raised as one.
    final result = calculator.computeBreak(
      category: category(breakSize: 2),
      standings: [standing('t1', rank: 1), standing('t2', rank: 1)],
      teamsById: {'t1': team('t1'), 't2': team('t2')},
    );
    expect(result.entries, hasLength(2));
    expect(result.warnings, isEmpty);
  });

  test('a standing whose team was deleted is skipped and called out', () {
    final result = calculator.computeBreak(
      category: category(breakSize: 2),
      standings: [
        standing('ghost', rank: 1),
        standing('t1', rank: 2),
        standing('t2', rank: 3),
      ],
      teamsById: {'t1': team('t1'), 't2': team('t2')},
    );

    expect(result.entries.map((e) => e.teamId), ['t1', 't2']);
    expect(result.warnings.single, contains('no longer exists'));
  });

  test('empty standings produce an empty break rather than an error', () {
    final result = calculator.computeBreak(
      category: category(breakSize: 4),
      standings: const [],
      teamsById: const {},
    );
    expect(result.entries, isEmpty);
    expect(result.hasWarnings, isTrue);
  });
}
