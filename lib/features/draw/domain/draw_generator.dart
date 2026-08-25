import '../../participants/domain/team.dart';
import '../../tournaments/domain/tournament.dart';
import 'debate.dart';
import 'debate_side.dart';

/// One drawn room, before it's saved as a Debate. Kept separate from Debate
/// itself because a draft can carry warnings that never get persisted.
class DrawnRoom {
  DrawnRoom({
    required this.bracketPoints,
    required this.teams,
    List<String>? warnings,
    this.venueId,
  }) : warnings = warnings ?? [];

  final int bracketPoints;
  final List<DebateTeamEntry> teams;

  /// Human-readable, e.g. "Could not avoid: Oxford A and Oxford B share an
  /// institution" - surfaced in the UI so the admin knows to hand-fix a
  /// specific room rather than silently trusting an imperfect draw.
  final List<String> warnings;

  /// Filled in by DrawService after generation, not by the generator: which
  /// venue this room runs in depends on what's available for the round,
  /// which is Firestore state the pure generator deliberately can't see.
  /// Mutable for the same reason `warnings` is a growable list.
  String? venueId;
}

class DrawResult {
  const DrawResult(this.rooms);

  final List<DrawnRoom> rooms;

  bool get hasWarnings => rooms.any((r) => r.warnings.isNotEmpty);
}

/// Generates one round's draw. Deliberately a plain class with no Firestore
/// or Riverpod dependency - every input is a plain value, so this can be
/// reasoned about (and eventually unit-tested) in isolation from the rest
/// of the app.
///
/// Scope, honestly stated: this covers bracket grouping, pull-ups, a
/// single pairing method (not fold/slide/random as separate configurable
/// options yet), best-effort conflict avoidance restricted to swaps within
/// the same bracket (not full cross-bracket one-up-one-down), and BP
/// position optimization done per-room (24 permutations, brute-forced -
/// not the whole-draw joint optimization Tabbycat's real Hungarian-
/// algorithm implementation does). Each simplification is called out at
/// the point it happens below.
class DrawGenerator {
  const DrawGenerator();

  static String matchupKey(String teamIdA, String teamIdB) {
    final sorted = [teamIdA, teamIdB]..sort();
    return '${sorted[0]}|${sorted[1]}';
  }

  DrawResult generate({
    required List<Team> teams,
    required TournamentFormat format,
    required Map<String, int> currentPoints,
    required Map<String, Map<DebateSide, int>> positionHistory,
    required Set<String> pastMatchupKeys,
  }) {
    final sides = format.sides;
    final roomSize = sides.length;

    // --- 1. Group into brackets by points --------------------------------
    final sorted = [...teams]..sort((a, b) {
        final pointsCompare =
            (currentPoints[b.id] ?? 0).compareTo(currentPoints[a.id] ?? 0);
        if (pointsCompare != 0) return pointsCompare;
        return a.reference.compareTo(b.reference); // stable, deterministic tie-break
      });

    final brackets = <int, List<Team>>{};
    for (final team in sorted) {
      final points = currentPoints[team.id] ?? 0;
      brackets.putIfAbsent(points, () => []).add(team);
    }
    final bracketPointValues = brackets.keys.toList()..sort((a, b) => b.compareTo(a));

    // --- 2. Resolve odd brackets by pulling up from the bracket below ----
    // "Anywhere in bracket" distribution, not "all pulled-ups in one room"
    // (the WUDC-banned option) - achieved below in step 3 via round-robin
    // chunking rather than consecutive slicing.
    for (var i = 0; i < bracketPointValues.length; i++) {
      final bracketTeams = brackets[bracketPointValues[i]]!;
      final remainder = bracketTeams.length % roomSize;
      if (remainder == 0 || i + 1 >= bracketPointValues.length) continue;

      final needed = roomSize - remainder;
      final lowerBracket = brackets[bracketPointValues[i + 1]]!;
      final pulled = lowerBracket.take(needed).toList();
      lowerBracket.removeRange(0, pulled.length);
      bracketTeams.addAll(pulled);
    }

    // --- 3. Chunk each bracket into rooms, spreading pull-ups across them
    final roomsByBracket = <int, List<List<Team>>>{};
    for (final points in bracketPointValues) {
      final bracketTeams = brackets[points]!;
      if (bracketTeams.isEmpty) continue;
      final numRooms = (bracketTeams.length / roomSize).ceil();
      final rooms = List.generate(numRooms, (_) => <Team>[]);
      for (var idx = 0; idx < bracketTeams.length; idx++) {
        rooms[idx % numRooms].add(bracketTeams[idx]);
      }
      roomsByBracket[points] = rooms;
    }

    // --- 4. Best-effort conflict avoidance (institution clash, rematch) --
    // Restricted to swaps within the same bracket - a genuine simplification
    // vs full cross-bracket one-up-one-down. Unresolved conflicts are
    // recorded as warnings rather than silently ignored or left to crash.
    final warningsByRoom = <List<Team>, List<String>>{};
    for (final points in bracketPointValues) {
      final rooms = roomsByBracket[points];
      if (rooms == null || rooms.length < 2) continue;

      for (var roomIndex = 0; roomIndex < rooms.length; roomIndex++) {
        final conflicts = _findConflicts(rooms[roomIndex], pastMatchupKeys);
        for (final conflictingTeam in conflicts) {
          // An earlier swap this loop may have already resolved this room
          // (e.g. its conflict partner got moved out) - re-check rather
          // than swapping a team that no longer needs to move.
          if (_findConflicts(rooms[roomIndex], pastMatchupKeys).isEmpty) break;

          final resolved = _trySwapAway(
            rooms: rooms,
            roomIndex: roomIndex,
            team: conflictingTeam,
            pastMatchupKeys: pastMatchupKeys,
          );
          if (!resolved && _findConflicts(rooms[roomIndex], pastMatchupKeys).isNotEmpty) {
            warningsByRoom.putIfAbsent(rooms[roomIndex], () => []).add(
                  'Could not avoid a clash involving ${conflictingTeam.reference} in this room.',
                );
          }
        }
      }
    }

    // --- 5. Assign sides, optimizing position balance for BP -------------
    final drawnRooms = <DrawnRoom>[];
    for (final points in bracketPointValues) {
      for (final roomTeams in roomsByBracket[points] ?? <List<Team>>[]) {
        if (roomTeams.isEmpty) continue;
        final entries = roomTeams.length == roomSize
            ? _assignSides(roomTeams, sides, positionHistory)
            : _assignSidesPartial(roomTeams, sides); // short room - see note below
        drawnRooms.add(
          DrawnRoom(
            bracketPoints: points,
            teams: entries,
            warnings: warningsByRoom[roomTeams] ?? [],
          ),
        );
      }
    }

    return DrawResult(drawnRooms);
  }

  List<Team> _findConflicts(List<Team> room, Set<String> pastMatchupKeys) {
    final flagged = <Team>{};
    for (var i = 0; i < room.length; i++) {
      for (var j = i + 1; j < room.length; j++) {
        final a = room[i];
        final b = room[j];
        final sameInstitution = a.institutionId != null && a.institutionId == b.institutionId;
        final rematch = pastMatchupKeys.contains(DrawGenerator.matchupKey(a.id, b.id));
        if (sameInstitution || rematch) {
          flagged.add(a);
          flagged.add(b);
        }
      }
    }
    return flagged.toList();
  }

  /// Tries swapping `team` (currently in rooms[roomIndex], which has a
  /// conflict) with some team in another room in the same bracket, only
  /// committing the swap if it removes the original conflict without
  /// creating a new one in the target room. Mutates `rooms` in place on
  /// success. Returns whether a resolving swap was found.
  bool _trySwapAway({
    required List<List<Team>> rooms,
    required int roomIndex,
    required Team team,
    required Set<String> pastMatchupKeys,
  }) {
    for (var otherIndex = 0; otherIndex < rooms.length; otherIndex++) {
      if (otherIndex == roomIndex) continue;
      final otherRoom = rooms[otherIndex];

      for (var otherPos = 0; otherPos < otherRoom.length; otherPos++) {
        final candidate = otherRoom[otherPos];
        final teamPos = rooms[roomIndex].indexOf(team);
        if (teamPos == -1) return true; // already resolved by an earlier swap

        // Try the swap.
        rooms[roomIndex][teamPos] = candidate;
        otherRoom[otherPos] = team;

        final stillConflicted = _findConflicts(rooms[roomIndex], pastMatchupKeys).isNotEmpty;
        final newConflict = _findConflicts(otherRoom, pastMatchupKeys).isNotEmpty;

        if (!stillConflicted && !newConflict) return true;

        // Undo and keep trying.
        rooms[roomIndex][teamPos] = team;
        otherRoom[otherPos] = candidate;
      }
    }
    return false;
  }

  List<DebateTeamEntry> _assignSides(
    List<Team> roomTeams,
    List<DebateSide> sides,
    Map<String, Map<DebateSide, int>> positionHistory,
  ) {
    var bestCost = 1 << 30;
    List<Team> bestPermutation = roomTeams;

    for (final permutation in _permutations(roomTeams)) {
      var cost = 0;
      for (var i = 0; i < permutation.length; i++) {
        cost += positionHistory[permutation[i].id]?[sides[i]] ?? 0;
      }
      if (cost < bestCost) {
        bestCost = cost;
        bestPermutation = permutation;
      }
    }

    return [
      for (var i = 0; i < bestPermutation.length; i++)
        DebateTeamEntry(teamId: bestPermutation[i].id, side: sides[i]),
    ];
  }

  /// A genuinely unfillable remainder (fewer teams left than roomSize, with
  /// nothing lower to pull up from - only possible in the very last,
  /// lowest bracket) gets whatever sides fit, in order. Rare in practice
  /// once a tournament has a sensible team count, but shouldn't crash.
  List<DebateTeamEntry> _assignSidesPartial(List<Team> roomTeams, List<DebateSide> sides) {
    return [
      for (var i = 0; i < roomTeams.length && i < sides.length; i++)
        DebateTeamEntry(teamId: roomTeams[i].id, side: sides[i]),
    ];
  }

  List<List<T>> _permutations<T>(List<T> items) {
    if (items.length <= 1) return [items];
    final result = <List<T>>[];
    for (var i = 0; i < items.length; i++) {
      final rest = [...items]..removeAt(i);
      for (final p in _permutations(rest)) {
        result.add([items[i], ...p]);
      }
    }
    return result;
  }
}
