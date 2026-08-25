import '../../ballots/domain/ballot.dart';
import '../../draw/domain/debate.dart';
import '../../draw/domain/debate_side.dart';
import '../../draw/domain/draw_generator.dart';
import '../../tournaments/domain/tournament.dart';

/// Builds knockout rooms from break seeds and works out who advances. Pure -
/// takes seeds and ballots as plain values, returns rooms - so the folding
/// arithmetic below can be checked without a database.
class BracketGenerator {
  const BracketGenerator();

  /// A break size is playable only if it folds down to exactly one final
  /// with no byes: BP needs 4 x a power of two (4, 8, 16, 32, 64), AP needs
  /// a power of two (2, 4, 8, ...). Odd sizes like a 12-team BP break aren't
  /// rejected out of malice - they'd need partial-bye rounds, which this
  /// doesn't implement, and silently generating a broken bracket would be
  /// worse than saying so.
  static bool isValidBreakSize(int size, TournamentFormat format) {
    if (size < format.teamsPerRoom) return false;
    if (size % format.teamsPerRoom != 0) return false;
    final rooms = size ~/ format.teamsPerRoom;
    return _isPowerOfTwo(rooms);
  }

  /// Every legal break size up to 64, largest first - what the UI offers so
  /// an admin can't type an unplayable number in the first place.
  static List<int> validBreakSizes(TournamentFormat format) {
    final sizes = <int>[];
    for (var rooms = 1; rooms <= 16; rooms *= 2) {
      sizes.add(rooms * format.teamsPerRoom);
    }
    return sizes.reversed.toList();
  }

  /// How many elimination rounds a break of this size needs, counting the
  /// grand final. A 32-team BP break: 8 rooms, 4, 2, 1 - four rounds.
  static int roundsNeeded(int breakSize, TournamentFormat format) {
    var rooms = breakSize ~/ format.teamsPerRoom;
    var count = 0;
    while (rooms >= 1) {
      count++;
      if (rooms == 1) break;
      rooms ~/= 2;
    }
    return count;
  }

  /// Named by how many rooms run, not by how many teams are left, because
  /// that's the number that's the same in both formats: one room is always
  /// the grand final, two rooms are always semifinals.
  static String roundNameFor(int roomCount) {
    switch (roomCount) {
      case 1:
        return 'Grand Final';
      case 2:
        return 'Semifinals';
      case 4:
        return 'Quarterfinals';
      case 8:
        return 'Octofinals';
      case 16:
        return 'Double Octofinals';
      case 32:
        return 'Triple Octofinals';
      default:
        return 'Elimination ($roomCount rooms)';
    }
  }

  /// Pairs a field that's already in seed order (best first) into rooms.
  ///
  /// BP folds four bands: the field splits into quarters, and room i takes
  /// band 1's i-th team, band 2's i-th from the *end*, band 3's i-th, and
  /// band 4's i-th from the end. For a 32-team break (8 rooms) that puts
  /// seeds 1/16/17/32 together and 8/9/24/25 together - every room summing
  /// to the same total, which is the point: no room is a group of death and
  /// no room is free.
  ///
  /// AP folds once, the familiar tennis bracket: 1-vs-N, 2-vs-(N-1), and so
  /// on inward.
  ///
  /// The simplification worth naming: real BP tournaments often randomise
  /// positions within an elimination room, or let teams choose. Here the
  /// strongest remaining seed takes OG and the rest fill OO/CG/CO in seed
  /// order - deterministic, so regenerating a bracket gives the same rooms,
  /// and adjustable by hand on the draw page afterward.
  List<DrawnRoom> pairSeeded({
    required List<String> teamIdsBySeed,
    required TournamentFormat format,
  }) {
    final sides = format.sides;
    final roomSize = sides.length;
    final fieldSize = teamIdsBySeed.length;
    if (fieldSize < roomSize) return const [];

    final roomCount = fieldSize ~/ roomSize;
    final rooms = <DrawnRoom>[];

    for (var i = 0; i < roomCount; i++) {
      final picks = <String>[];
      for (var band = 0; band < roomSize; band++) {
        // Even-numbered bands read forward, odd-numbered bands read
        // backward - that alternation is the "fold", and it's what makes
        // the seed sums come out level.
        final indexInBand = band.isEven ? i : roomCount - 1 - i;
        picks.add(teamIdsBySeed[band * roomCount + indexInBand]);
      }
      rooms.add(
        DrawnRoom(
          bracketPoints: 0, // not a points bracket - see replaceEliminationDraw
          teams: [
            for (var s = 0; s < picks.length; s++)
              DebateTeamEntry(teamId: picks[s], side: sides[s]),
          ],
        ),
      );
    }

    // Any teams left over when the field isn't a clean multiple of the room
    // size (only reachable from a short break, which BreakCalculator already
    // warned about) get their own undersized room rather than vanishing.
    final placed = roomCount * roomSize;
    if (placed < fieldSize) {
      final remainder = teamIdsBySeed.sublist(placed);
      rooms.add(
        DrawnRoom(
          bracketPoints: 0,
          teams: [
            for (var s = 0; s < remainder.length && s < sides.length; s++)
              DebateTeamEntry(teamId: remainder[s], side: sides[s]),
          ],
          warnings: ['Short room - not enough teams to fill the bracket.'],
        ),
      );
    }

    return rooms;
  }

  /// Who goes through from one elimination round, in seed order.
  ///
  /// BP: the top two in each room (3 and 2 points on the ballot). AP: the
  /// winner. Ballots are matched to rooms by debate id, and a room with no
  /// confirmed ballot yet contributes nobody - so calling this early gives a
  /// short list rather than a guessed one, and the caller reports that.
  ///
  /// Re-seeded by original break seed, not by how they did in the knockout
  /// round: that's what keeps the bracket a bracket. The 1 seed keeps meeting
  /// the weakest survivors as long as it keeps winning.
  BracketAdvancement advance({
    required List<Debate> debates,
    required List<Ballot> confirmedBallots,
    required Map<String, int> seedByTeamId,
    required TournamentFormat format,
  }) {
    final ballotsByDebate = <String, Ballot>{};
    for (final ballot in confirmedBallots) {
      if (ballot.discarded) continue;
      ballotsByDebate[ballot.debateId] = ballot;
    }

    final advancing = <String>[];
    final unresolved = <String>[];

    for (final debate in debates) {
      final ballot = ballotsByDebate[debate.id];
      if (ballot == null) {
        unresolved.add(debate.id);
        continue;
      }
      final scores = [...ballot.teamScores]..sort((a, b) => b.points.compareTo(a.points));
      final takeCount = format == TournamentFormat.bp ? 2 : 1;
      final winners = scores.take(takeCount).map((s) => s.teamId).toList();
      if (winners.length < takeCount) {
        unresolved.add(debate.id);
        continue;
      }
      advancing.addAll(winners);
    }

    advancing.sort((a, b) {
      final aSeed = seedByTeamId[a] ?? 1 << 30;
      final bSeed = seedByTeamId[b] ?? 1 << 30;
      return aSeed.compareTo(bSeed);
    });

    return BracketAdvancement(teamIdsBySeed: advancing, unresolvedDebateIds: unresolved);
  }

  static bool _isPowerOfTwo(int n) => n > 0 && (n & (n - 1)) == 0;
}

class BracketAdvancement {
  const BracketAdvancement({required this.teamIdsBySeed, required this.unresolvedDebateIds});

  final List<String> teamIdsBySeed;

  /// Rooms with no confirmed ballot yet. Non-empty means the next round
  /// can't be drawn in full, which the caller surfaces rather than papering
  /// over with a partial bracket.
  final List<String> unresolvedDebateIds;

  bool get isComplete => unresolvedDebateIds.isEmpty;
}
