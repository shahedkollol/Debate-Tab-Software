import 'package:debate_tab_app/features/draw/domain/draw_generator.dart';
import 'package:debate_tab_app/features/draw/domain/debate_side.dart';
import 'package:debate_tab_app/features/participants/domain/team.dart';
import 'package:debate_tab_app/features/tournaments/domain/tournament.dart';
import 'package:flutter_test/flutter_test.dart';

Team team(String id, {String? institution, String? reference}) {
  return Team(
    id: id,
    tournamentRef: 'tourn',
    // Reference matters: it's the deterministic tiebreak inside a bracket, so
    // tests that care about ordering set it explicitly.
    reference: reference ?? id,
    institutionId: institution,
    type: TeamType.normal,
    speakers: const [],
  );
}

/// n teams named t1..tn, all on the same points unless [points] says
/// otherwise, no institutions and no history.
List<Team> teams(int n) => [for (var i = 1; i <= n; i++) team('t$i')];

Map<String, int> allOn(int value, List<Team> list) =>
    {for (final t in list) t.id: value};

extension _RoomX on DrawnRoom {
  // `this.` is load-bearing: inside an extension body a bare `teams` resolves
  // to the top-level helper above, not to DrawnRoom's field.
  Set<String> get teamIds => this.teams.map((e) => e.teamId).toSet();
  String? sideOf(String teamId) =>
      this.teams.where((e) => e.teamId == teamId).map((e) => e.side.name).firstOrNull;
}

void main() {
  const generator = DrawGenerator();

  group('room size and bracketing', () {
    test('BP puts four teams per room, AP two', () {
      final list = teams(8);

      final bp = generator.generate(
        teams: list,
        format: TournamentFormat.bp,
        currentPoints: allOn(0, list),
        positionHistory: const {},
        pastMatchupKeys: const {},
      );
      expect(bp.rooms, hasLength(2));
      expect(bp.rooms.every((r) => r.teams.length == 4), isTrue);

      final ap = generator.generate(
        teams: list,
        format: TournamentFormat.ap,
        currentPoints: allOn(0, list),
        positionHistory: const {},
        pastMatchupKeys: const {},
      );
      expect(ap.rooms, hasLength(4));
      expect(ap.rooms.every((r) => r.teams.length == 2), isTrue);
    });

    test('every team is drawn exactly once', () {
      final list = teams(12);
      final result = generator.generate(
        teams: list,
        format: TournamentFormat.bp,
        currentPoints: {
          for (var i = 1; i <= 12; i++) 't$i': i <= 4 ? 6 : (i <= 8 ? 3 : 0),
        },
        positionHistory: const {},
        pastMatchupKeys: const {},
      );

      final drawn = result.rooms.expand((r) => r.teams.map((e) => e.teamId)).toList();
      expect(drawn, hasLength(12));
      expect(drawn.toSet(), list.map((t) => t.id).toSet());
    });

    test('teams on the same points are drawn together', () {
      final list = teams(8);
      final result = generator.generate(
        teams: list,
        format: TournamentFormat.bp,
        // t1-t4 on 6 points, t5-t8 on 3.
        currentPoints: {for (var i = 1; i <= 8; i++) 't$i': i <= 4 ? 6 : 3},
        positionHistory: const {},
        pastMatchupKeys: const {},
      );

      expect(result.rooms, hasLength(2));
      final top = result.rooms.firstWhere((r) => r.bracketPoints == 6);
      expect(top.teamIds, {'t1', 't2', 't3', 't4'});
      final bottom = result.rooms.firstWhere((r) => r.bracketPoints == 3);
      expect(bottom.teamIds, {'t5', 't6', 't7', 't8'});
    });

    test('brackets come out highest-points first', () {
      final list = teams(12);
      final result = generator.generate(
        teams: list,
        format: TournamentFormat.bp,
        currentPoints: {
          for (var i = 1; i <= 12; i++) 't$i': i <= 4 ? 3 : (i <= 8 ? 9 : 6),
        },
        positionHistory: const {},
        pastMatchupKeys: const {},
      );

      expect(result.rooms.map((r) => r.bracketPoints), [9, 6, 3]);
    });
  });

  group('pull-ups', () {
    test('an odd bracket pulls up from the bracket below to fill the room', () {
      // 6 on top points, 6 below. The top bracket needs 2 more to make 2 whole
      // BP rooms, so two teams come up.
      final list = teams(12);
      final result = generator.generate(
        teams: list,
        format: TournamentFormat.bp,
        currentPoints: {for (var i = 1; i <= 12; i++) 't$i': i <= 6 ? 3 : 0},
        positionHistory: const {},
        pastMatchupKeys: const {},
      );

      final topRooms = result.rooms.where((r) => r.bracketPoints == 3).toList();
      expect(topRooms, hasLength(2));
      expect(topRooms.every((r) => r.teams.length == 4), isTrue);

      final pulledUp = topRooms
          .expand((r) => r.teamIds)
          .where((id) => int.parse(id.substring(1)) > 6)
          .toList();
      expect(pulledUp, hasLength(2));
    });

    test('the highest-placed teams in the lower bracket are the ones pulled up', () {
      // t7 sorts above t8 within the 0-point bracket (reference tiebreak on
      // equal points), so t7 goes up first.
      final list = [
        for (var i = 1; i <= 6; i++) team('t$i', reference: 'r$i'),
        team('t7', reference: 'r7'),
        team('t8', reference: 'r8'),
        team('t9', reference: 'r9'),
        team('t10', reference: 'r10'),
      ];
      final result = generator.generate(
        teams: list,
        format: TournamentFormat.bp,
        currentPoints: {for (final t in list) t.id: int.parse(t.id.substring(1)) <= 6 ? 3 : 0},
        positionHistory: const {},
        pastMatchupKeys: const {},
      );

      final topTeams =
          result.rooms.where((r) => r.bracketPoints == 3).expand((r) => r.teamIds).toSet();
      expect(topTeams.contains('t7'), isTrue);
      expect(topTeams.contains('t8'), isTrue);
      // t9/t10 stay in their own bracket - only as many as needed come up.
      expect(topTeams.contains('t9'), isFalse);
    });

    test('pull-ups are spread across rooms, not stacked into one', () {
      // WUDC bans putting every pull-up in the same room. With 6 on 3 points
      // and 2 pulled up, round-robin chunking has to land one pull-up in each
      // of the two top rooms.
      final list = teams(8);
      final result = generator.generate(
        teams: list,
        format: TournamentFormat.bp,
        currentPoints: {for (var i = 1; i <= 8; i++) 't$i': i <= 6 ? 3 : 0},
        positionHistory: const {},
        pastMatchupKeys: const {},
      );

      final topRooms = result.rooms.where((r) => r.bracketPoints == 3).toList();
      expect(topRooms, hasLength(2));
      for (final room in topRooms) {
        final pullUps =
            room.teamIds.where((id) => int.parse(id.substring(1)) > 6).length;
        expect(pullUps, 1);
      }
    });

    test('a bracket that cannot fill its rooms splits evenly across them', () {
      // 6 teams all on the same points, so there is no bracket below to pull
      // from. The room count is ceil(6/4) = 2, and round-robin chunking deals
      // teams out one room at a time, so the shortfall is shared: two rooms of
      // three rather than one full room and one of two.
      //
      // Pinning the even split deliberately. It's the better of the two for a
      // real tournament - a 3-team BP room is at least debatable, a 2-team one
      // is barely a debate - and an admin fixes it properly by registering a
      // swing team. What matters is that the draw comes out complete.
      final list = teams(6);
      final result = generator.generate(
        teams: list,
        format: TournamentFormat.bp,
        currentPoints: allOn(0, list),
        positionHistory: const {},
        pastMatchupKeys: const {},
      );

      final sizes = result.rooms.map((r) => r.teams.length).toList()..sort();
      expect(sizes, [3, 3]);
      final drawn = result.rooms.expand((r) => r.teamIds).toSet();
      expect(drawn, hasLength(6));
    });

    test('a short room gets sides in order rather than being left blank', () {
      final list = teams(2);
      final result = generator.generate(
        teams: list,
        format: TournamentFormat.bp,
        currentPoints: allOn(0, list),
        positionHistory: const {},
        pastMatchupKeys: const {},
      );

      final room = result.rooms.single;
      expect(room.teams.map((e) => e.side), [DebateSide.og, DebateSide.oo]);
    });
  });

  group('sides', () {
    test('a BP room fills all four sides, once each', () {
      final list = teams(4);
      final result = generator.generate(
        teams: list,
        format: TournamentFormat.bp,
        currentPoints: allOn(0, list),
        positionHistory: const {},
        pastMatchupKeys: const {},
      );

      expect(
        result.rooms.single.teams.map((e) => e.side).toSet(),
        {DebateSide.og, DebateSide.oo, DebateSide.cg, DebateSide.co},
      );
    });

    test('an AP room fills gov and opp, not the BP sides', () {
      final list = teams(2);
      final result = generator.generate(
        teams: list,
        format: TournamentFormat.ap,
        currentPoints: allOn(0, list),
        positionHistory: const {},
        pastMatchupKeys: const {},
      );

      expect(
        result.rooms.single.teams.map((e) => e.side).toSet(),
        {DebateSide.gov, DebateSide.opp},
      );
    });

    test('position history pushes a team away from a side it has had before', () {
      // t1 has sat in OG three times and never in CO; the other three are
      // fresh. Minimizing total history cost has to move t1 out of OG.
      final list = teams(4);
      final result = generator.generate(
        teams: list,
        format: TournamentFormat.bp,
        currentPoints: allOn(0, list),
        positionHistory: const {
          't1': {DebateSide.og: 3},
        },
        pastMatchupKeys: const {},
      );

      expect(result.rooms.single.sideOf('t1'), isNot('og'));
    });

    test('with every team short of one position, nobody is given a repeat', () {
      // Each team has done three of the four positions. There's exactly one
      // assignment with zero cost, and the brute-force search has to find it.
      final list = teams(4);
      final result = generator.generate(
        teams: list,
        format: TournamentFormat.bp,
        currentPoints: allOn(0, list),
        positionHistory: const {
          't1': {DebateSide.oo: 1, DebateSide.cg: 1, DebateSide.co: 1},
          't2': {DebateSide.og: 1, DebateSide.cg: 1, DebateSide.co: 1},
          't3': {DebateSide.og: 1, DebateSide.oo: 1, DebateSide.co: 1},
          't4': {DebateSide.og: 1, DebateSide.oo: 1, DebateSide.cg: 1},
        },
        pastMatchupKeys: const {},
      );

      final room = result.rooms.single;
      expect(room.sideOf('t1'), 'og');
      expect(room.sideOf('t2'), 'oo');
      expect(room.sideOf('t3'), 'cg');
      expect(room.sideOf('t4'), 'co');
    });

    test('no history means the room is still assigned deterministically', () {
      final list = teams(4);
      List<String> run() {
        final result = generator.generate(
          teams: list,
          format: TournamentFormat.bp,
          currentPoints: allOn(0, list),
          positionHistory: const {},
          pastMatchupKeys: const {},
        );
        return result.rooms.single.teams.map((e) => '${e.teamId}:${e.side.name}').toList();
      }

      // Same inputs twice must give the same draw - the generator has no
      // randomness, and an admin regenerating a draw shouldn't see it shuffle.
      expect(run(), run());
    });
  });

  group('conflict avoidance', () {
    test('swaps two same-institution teams apart when another room can take one', () {
      // t1 and t2 share an institution and start in the same room (indices 0
      // and 2 of the bracket land in room 0 under round-robin chunking with
      // two rooms). A swap within the bracket can separate them.
      final list = [
        team('t1', institution: 'oxford'),
        team('t2', institution: 'oxford'),
        team('t3'),
        team('t4'),
        team('t5'),
        team('t6'),
        team('t7'),
        team('t8'),
      ];
      final result = generator.generate(
        teams: list,
        format: TournamentFormat.bp,
        currentPoints: allOn(0, list),
        positionHistory: const {},
        pastMatchupKeys: const {},
      );

      final together = result.rooms.any((r) => r.teamIds.containsAll({'t1', 't2'}));
      expect(together, isFalse);
      expect(result.hasWarnings, isFalse);
    });

    test('warns instead of failing when a clash cannot be avoided', () {
      // Five teams from the same institution across two rooms: at least one
      // room must contain two of them, so this is unresolvable by any swap.
      final list = [
        for (var i = 1; i <= 5; i++) team('t$i', institution: 'oxford'),
        for (var i = 6; i <= 8; i++) team('t$i'),
      ];
      final result = generator.generate(
        teams: list,
        format: TournamentFormat.bp,
        currentPoints: allOn(0, list),
        positionHistory: const {},
        pastMatchupKeys: const {},
      );

      expect(result.hasWarnings, isTrue);
      final warnings = result.rooms.expand((r) => r.warnings).toList();
      expect(warnings.any((w) => w.contains('Could not avoid a clash')), isTrue);
      // Still a complete draw - the round has to be runnable.
      expect(result.rooms.expand((r) => r.teamIds).toSet(), hasLength(8));
    });

    test('teams with no institution are never treated as clashing', () {
      // Both institutionId null must not read as "same institution".
      final list = teams(8);
      final result = generator.generate(
        teams: list,
        format: TournamentFormat.bp,
        currentPoints: allOn(0, list),
        positionHistory: const {},
        pastMatchupKeys: const {},
      );
      expect(result.hasWarnings, isFalse);
    });

    test('a past matchup is treated as a clash and swapped apart', () {
      final list = teams(8);
      // Whichever room t1 lands in, t2 must not be in it.
      final result = generator.generate(
        teams: list,
        format: TournamentFormat.bp,
        currentPoints: allOn(0, list),
        positionHistory: const {},
        pastMatchupKeys: {DrawGenerator.matchupKey('t1', 't2')},
      );

      final together = result.rooms.any((r) => r.teamIds.containsAll({'t1', 't2'}));
      expect(together, isFalse);
    });

    test('a single-room bracket cannot swap, so its clash is left alone', () {
      // Nowhere to move anyone to. The draw still has to come out complete;
      // the admin fixes it by hand.
      final list = [
        team('t1', institution: 'oxford'),
        team('t2', institution: 'oxford'),
        team('t3'),
        team('t4'),
      ];
      final result = generator.generate(
        teams: list,
        format: TournamentFormat.bp,
        currentPoints: allOn(0, list),
        positionHistory: const {},
        pastMatchupKeys: const {},
      );

      expect(result.rooms, hasLength(1));
      expect(result.rooms.single.teams, hasLength(4));
    });
  });

  group('matchupKey', () {
    test('is the same whichever way round the two teams are given', () {
      expect(DrawGenerator.matchupKey('a', 'b'), DrawGenerator.matchupKey('b', 'a'));
    });

    test('distinguishes different pairs', () {
      expect(
        DrawGenerator.matchupKey('a', 'b'),
        isNot(DrawGenerator.matchupKey('a', 'c')),
      );
    });
  });

  test('an empty team list produces an empty draw rather than throwing', () {
    final result = generator.generate(
      teams: const [],
      format: TournamentFormat.bp,
      currentPoints: const {},
      positionHistory: const {},
      pastMatchupKeys: const {},
    );
    expect(result.rooms, isEmpty);
    expect(result.hasWarnings, isFalse);
  });

  test('a team missing from currentPoints is treated as being on zero', () {
    final list = teams(4);
    final result = generator.generate(
      teams: list,
      format: TournamentFormat.bp,
      currentPoints: const {'t1': 0},
      positionHistory: const {},
      pastMatchupKeys: const {},
    );

    expect(result.rooms.single.bracketPoints, 0);
    expect(result.rooms.single.teams, hasLength(4));
  });
}
