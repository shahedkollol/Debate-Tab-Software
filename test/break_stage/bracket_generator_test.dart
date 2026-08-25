import 'package:debate_tab_app/features/ballots/domain/ballot.dart';
import 'package:debate_tab_app/features/break_stage/domain/bracket_generator.dart';
import 'package:debate_tab_app/features/draw/domain/debate.dart';
import 'package:debate_tab_app/features/draw/domain/debate_side.dart';
import 'package:debate_tab_app/features/tournaments/domain/tournament.dart';
import 'package:flutter_test/flutter_test.dart';

/// Seeds 1..n as team ids, so a room's contents can be asserted by number
/// instead of by opaque string.
List<String> seeds(int n) => [for (var i = 1; i <= n; i++) 't$i'];

int seedOf(String teamId) => int.parse(teamId.substring(1));

void main() {
  group('isValidBreakSize', () {
    test('BP accepts 4 x a power of two and nothing else', () {
      for (final size in [4, 8, 16, 32, 64]) {
        expect(BracketGenerator.isValidBreakSize(size, TournamentFormat.bp), isTrue,
            reason: '$size should be playable in BP');
      }
      // 12 is the one people actually try: three rooms folds to 1.5.
      for (final size in [0, 2, 3, 6, 12, 20, 24, 48]) {
        expect(BracketGenerator.isValidBreakSize(size, TournamentFormat.bp), isFalse,
            reason: '$size should be rejected in BP');
      }
    });

    test('AP accepts powers of two', () {
      for (final size in [2, 4, 8, 16, 32]) {
        expect(BracketGenerator.isValidBreakSize(size, TournamentFormat.ap), isTrue);
      }
      for (final size in [0, 1, 3, 6, 12]) {
        expect(BracketGenerator.isValidBreakSize(size, TournamentFormat.ap), isFalse);
      }
    });

    test('every size the UI offers is a size the generator accepts', () {
      for (final format in TournamentFormat.values) {
        for (final size in BracketGenerator.validBreakSizes(format)) {
          expect(BracketGenerator.isValidBreakSize(size, format), isTrue,
              reason: '$size offered for $format but rejected');
        }
      }
    });
  });

  group('roundsNeeded', () {
    test('BP counts down to the grand final', () {
      expect(BracketGenerator.roundsNeeded(4, TournamentFormat.bp), 1);
      expect(BracketGenerator.roundsNeeded(8, TournamentFormat.bp), 2);
      expect(BracketGenerator.roundsNeeded(16, TournamentFormat.bp), 3);
      expect(BracketGenerator.roundsNeeded(32, TournamentFormat.bp), 4);
    });

    test('AP needs one more round than BP for the same field', () {
      expect(BracketGenerator.roundsNeeded(8, TournamentFormat.ap), 3);
      expect(BracketGenerator.roundsNeeded(16, TournamentFormat.ap), 4);
    });
  });

  test('roundNameFor names by room count, not team count', () {
    expect(BracketGenerator.roundNameFor(1), 'Grand Final');
    expect(BracketGenerator.roundNameFor(2), 'Semifinals');
    expect(BracketGenerator.roundNameFor(4), 'Quarterfinals');
    expect(BracketGenerator.roundNameFor(8), 'Octofinals');
    expect(BracketGenerator.roundNameFor(3), 'Elimination (3 rooms)');
  });

  group('pairSeeded - BP', () {
    const generator = BracketGenerator();

    test('a 32-team break folds four bands into eight level rooms', () {
      final rooms = generator.pairSeeded(
        teamIdsBySeed: seeds(32),
        format: TournamentFormat.bp,
      );

      expect(rooms, hasLength(8));

      // The documented example: room 1 is 1/16/17/32, room 8 is 8/9/24/25.
      expect(rooms.first.teams.map((t) => seedOf(t.teamId)), [1, 16, 17, 32]);
      expect(rooms.last.teams.map((t) => seedOf(t.teamId)), [8, 9, 24, 25]);

      // The property that matters more than any single room: every room sums
      // to the same seed total, which is what "no group of death" means.
      final sums = rooms
          .map((r) => r.teams.fold<int>(0, (acc, t) => acc + seedOf(t.teamId)))
          .toSet();
      expect(sums, hasLength(1));
      expect(sums.single, 66);
    });

    test('every team appears exactly once', () {
      final rooms = generator.pairSeeded(
        teamIdsBySeed: seeds(16),
        format: TournamentFormat.bp,
      );
      final placed = rooms.expand((r) => r.teams).map((t) => t.teamId).toList();
      expect(placed, hasLength(16));
      expect(placed.toSet(), hasLength(16));
    });

    test('sides are filled in seed order within a room', () {
      final rooms = generator.pairSeeded(
        teamIdsBySeed: seeds(4),
        format: TournamentFormat.bp,
      );
      expect(rooms.single.teams.map((t) => t.side),
          [DebateSide.og, DebateSide.oo, DebateSide.cg, DebateSide.co]);
    });

    test('a short field gets a flagged room rather than losing teams', () {
      final rooms = generator.pairSeeded(
        teamIdsBySeed: seeds(6),
        format: TournamentFormat.bp,
      );
      expect(rooms, hasLength(2));
      expect(rooms.first.teams, hasLength(4));
      expect(rooms.last.teams, hasLength(2));
      expect(rooms.last.warnings, isNotEmpty);
      // No team is silently dropped - that's the whole point of the remainder
      // room existing at all.
      expect(rooms.expand((r) => r.teams).map((t) => t.teamId).toSet(), hasLength(6));
    });

    test('a field smaller than one room produces nothing', () {
      expect(
        generator.pairSeeded(teamIdsBySeed: seeds(3), format: TournamentFormat.bp),
        isEmpty,
      );
    });
  });

  group('pairSeeded - AP', () {
    const generator = BracketGenerator();

    test('an 8-team break folds 1-vs-8, 2-vs-7 inward', () {
      final rooms = generator.pairSeeded(
        teamIdsBySeed: seeds(8),
        format: TournamentFormat.ap,
      );
      expect(rooms, hasLength(4));
      expect(
        rooms.map((r) => r.teams.map((t) => seedOf(t.teamId)).toList()),
        [
          [1, 8],
          [2, 7],
          [3, 6],
          [4, 5],
        ],
      );
      expect(rooms.first.teams.map((t) => t.side), [DebateSide.gov, DebateSide.opp]);
    });
  });

  group('advance', () {
    const generator = BracketGenerator();

    Debate bpRoom(String id, List<int> seedNumbers) {
      final sides = TournamentFormat.bp.sides;
      return Debate(
        id: id,
        roundId: 'r_octo',
        teams: [
          for (var i = 0; i < seedNumbers.length; i++)
            DebateTeamEntry(teamId: 't${seedNumbers[i]}', side: sides[i]),
        ],
      );
    }

    Ballot bpBallot(String debateId, Map<int, int> pointsBySeed, {bool discarded = false}) {
      return Ballot(
        id: 'b_$debateId',
        debateId: debateId,
        discarded: discarded,
        teamScores: [
          for (final entry in pointsBySeed.entries)
            TeamScoreEntry(
              teamId: 't${entry.key}',
              points: entry.value,
              win: entry.value == 3,
            ),
        ],
        speakerScores: const [],
      );
    }

    test('BP advances the top two per room, re-seeded by break seed', () {
      final debates = [bpRoom('d1', [1, 16, 17, 32]), bpRoom('d2', [8, 9, 24, 25])];
      final ballots = [
        // 32 takes the room, 1 squeaks second: the underdog advances.
        bpBallot('d1', {32: 3, 1: 2, 17: 1, 16: 0}),
        bpBallot('d2', {24: 3, 9: 2, 8: 1, 25: 0}),
      ];

      final result = generator.advance(
        debates: debates,
        confirmedBallots: ballots,
        seedByTeamId: {for (final id in seeds(32)) id: seedOf(id)},
        format: TournamentFormat.bp,
      );

      expect(result.isComplete, isTrue);
      // Sorted by original break seed, not by how they placed in the room -
      // 1 comes first despite having come second.
      expect(result.teamIdsBySeed.map(seedOf), [1, 9, 24, 32]);
    });

    test('AP advances only the winner', () {
      final sides = TournamentFormat.ap.sides;
      final debates = [
        Debate(
          id: 'd1',
          roundId: 'r_semi',
          teams: [
            DebateTeamEntry(teamId: 't1', side: sides[0]),
            DebateTeamEntry(teamId: 't4', side: sides[1]),
          ],
        ),
      ];
      final ballots = [
        const Ballot(
          id: 'b1',
          debateId: 'd1',
          teamScores: [
            TeamScoreEntry(teamId: 't1', points: 0, win: false),
            TeamScoreEntry(teamId: 't4', points: 1, win: true),
          ],
          speakerScores: [],
        ),
      ];

      final result = generator.advance(
        debates: debates,
        confirmedBallots: ballots,
        seedByTeamId: const {'t1': 1, 't4': 4},
        format: TournamentFormat.ap,
      );

      expect(result.teamIdsBySeed, ['t4']);
      expect(result.isComplete, isTrue);
    });

    test('a room with no ballot is reported unresolved, not guessed', () {
      final debates = [bpRoom('d1', [1, 16, 17, 32]), bpRoom('d2', [8, 9, 24, 25])];
      final result = generator.advance(
        debates: debates,
        confirmedBallots: [bpBallot('d1', {1: 3, 16: 2, 17: 1, 32: 0})],
        seedByTeamId: {for (final id in seeds(32)) id: seedOf(id)},
        format: TournamentFormat.bp,
      );

      expect(result.isComplete, isFalse);
      expect(result.unresolvedDebateIds, ['d2']);
      // The resolved room still contributes, so the caller can show a partial
      // picture while saying it's partial.
      expect(result.teamIdsBySeed.map(seedOf), [1, 16]);
    });

    test('a discarded ballot does not resolve its room', () {
      final debates = [bpRoom('d1', [1, 16, 17, 32])];
      final result = generator.advance(
        debates: debates,
        confirmedBallots: [
          bpBallot('d1', {1: 3, 16: 2, 17: 1, 32: 0}, discarded: true),
        ],
        seedByTeamId: {for (final id in seeds(32)) id: seedOf(id)},
        format: TournamentFormat.bp,
      );
      expect(result.unresolvedDebateIds, ['d1']);
      expect(result.teamIdsBySeed, isEmpty);
    });

    test('a team with no known seed sorts last instead of throwing', () {
      final debates = [bpRoom('d1', [1, 16, 17, 32])];
      final result = generator.advance(
        debates: debates,
        confirmedBallots: [bpBallot('d1', {32: 3, 1: 2, 17: 1, 16: 0})],
        // 32 deliberately missing: a team edited out of the break after the
        // bracket was drawn.
        seedByTeamId: const {'t1': 1},
        format: TournamentFormat.bp,
      );
      expect(result.teamIdsBySeed, ['t1', 't32']);
    });
  });
}
