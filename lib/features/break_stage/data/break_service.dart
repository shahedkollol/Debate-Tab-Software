import '../../ballots/data/ballot_repository.dart';
import '../../draw/data/debate_repository.dart';
import '../../draw/data/round_repository.dart';
import '../../draw/domain/draw_generator.dart';
import '../../draw/domain/round.dart';
import '../../participants/data/team_repository.dart';
import '../../standings/data/standings_service.dart';
import '../../tournaments/domain/tournament.dart';
import '../../venues/data/venue_repository.dart';
import '../domain/break_calculator.dart';
import '../domain/break_category.dart';
import '../domain/bracket_generator.dart';
import 'break_repository.dart';

/// What a bracket operation did, so the UI can report specifics rather than
/// a bare "done".
class BracketOutcome {
  const BracketOutcome({required this.roundName, required this.roomCount, this.warnings = const []});

  final String roundName;
  final int roomCount;
  final List<String> warnings;

  bool get hasWarnings => warnings.isNotEmpty;
}

/// The only part of the break feature that touches Firestore. Everything it
/// decides comes from BreakCalculator and BracketGenerator; this class just
/// gathers inputs and persists outputs.
class BreakService {
  BreakService({
    required this.breakRepository,
    required this.roundRepository,
    required this.debateRepository,
    required this.ballotRepository,
    required this.teamRepository,
    required this.venueRepository,
    required this.standingsService,
  });

  final BreakRepository breakRepository;
  final RoundRepository roundRepository;
  final DebateRepository debateRepository;
  final BallotRepository ballotRepository;
  final TeamRepository teamRepository;
  final VenueRepository venueRepository;
  final StandingsService standingsService;

  /// Recomputes the break from current prelim standings and saves it. Safe to
  /// run repeatedly - it replaces the entries wholesale, which is the point:
  /// results change late, and a break has to be re-derivable.
  Future<BreakResult> computeBreak({
    required BreakCategory category,
    required TournamentFormat format,
  }) async {
    final teams = await teamRepository.watchByTournament(category.tournamentId).first;
    final standings = await standingsService.computeStandings(
      tournamentId: category.tournamentId,
      teams: teams,
      format: format,
    );

    final result = const BreakCalculator().computeBreak(
      category: category,
      standings: standings.teams,
      teamsById: {for (final t in teams) t.id: t},
    );

    await breakRepository.update(
      category.copyWith(entries: result.entries, warnings: result.warnings),
    );
    return result;
  }

  /// Creates every elimination round for this category up front (all named
  /// and numbered) but only draws the first one - the rest can't be paired
  /// until the previous round's ballots are in.
  ///
  /// Creating them all immediately rather than one at a time is what lets an
  /// admin see the whole shape of the knockout stage, set motions against
  /// each round in advance, and release draws round by round.
  Future<BracketOutcome> generateEliminationRounds({
    required BreakCategory category,
    required TournamentFormat format,
  }) async {
    if (!category.isComputed) {
      throw StateError('Compute the break before generating elimination rounds.');
    }

    final tournamentId = category.tournamentId;

    // Any previous attempt for this category goes first, along with its
    // debates and ballots - otherwise a second run stacks a duplicate set of
    // rounds beside the old ones.
    await roundRepository.deleteEliminationRoundsFor(
      tournamentId: tournamentId,
      breakCategoryId: category.id,
    );

    final allRounds = await roundRepository.watchByTournament(tournamentId).first;
    // Elimination rounds are numbered after every existing round, not just
    // after the prelims, so a second break category's bracket doesn't collide
    // with the first one's numbering.
    final highestRoundNo = allRounds.isEmpty
        ? 0
        : allRounds.map((r) => r.roundNo).reduce((a, b) => a > b ? a : b);

    final totalRounds = BracketGenerator.roundsNeeded(category.entries.length, format);
    var roomCount = category.entries.length ~/ format.teamsPerRoom;

    String? firstRoundId;
    for (var seq = 0; seq < totalRounds; seq++) {
      final roomsThisRound = roomCount > 0 ? roomCount : 1;
      final id = await roundRepository.create(
        tournamentId: tournamentId,
        roundNo: highestRoundNo + 1 + seq,
        name: '${category.name} ${BracketGenerator.roundNameFor(roomsThisRound)}',
        stage: RoundStage.elimination,
        breakCategoryId: category.id,
        eliminationSeq: seq,
      );
      firstRoundId ??= id;
      roomCount = roomCount ~/ 2;
    }

    final rooms = const BracketGenerator().pairSeeded(
      teamIdsBySeed: [for (final entry in category.entries) entry.teamId],
      format: format,
    );
    await _assignVenues(tournamentId, rooms);
    await debateRepository.replaceEliminationDraw(tournamentId, firstRoundId!, rooms);

    // Re-read rather than reconstruct: create() returns only an id, and
    // hand-building a Round from the same arguments would quietly drift if
    // the repository's defaults ever change.
    final firstRound = await roundRepository.watchById(tournamentId, firstRoundId).first;
    if (firstRound != null) {
      await roundRepository.update(firstRound.copyWith(drawGenerated: true));
    }

    await breakRepository.update(category.copyWith(roundsGenerated: true));

    return BracketOutcome(
      roundName: BracketGenerator.roundNameFor(rooms.length),
      roomCount: rooms.length,
      warnings: [
        for (final room in rooms) ...room.warnings,
        if (!BracketGenerator.isValidBreakSize(category.entries.length, format))
          'A ${category.entries.length}-team break does not fold evenly in '
              '${format.short} - some rooms will be short.',
      ],
    );
  }

  /// Draws the next elimination round from the previous one's confirmed
  /// results. Refuses (rather than half-draws) when a room hasn't been
  /// confirmed yet, because a partial knockout round is worse than none:
  /// it looks finished.
  Future<BracketOutcome> drawNextRound({
    required BreakCategory category,
    required Round previousRound,
    required TournamentFormat format,
  }) async {
    final tournamentId = category.tournamentId;
    final allRounds = await roundRepository.watchByTournament(tournamentId).first;
    final next = allRounds.firstWhere(
      (r) =>
          r.breakCategoryId == category.id &&
          r.eliminationSeq == (previousRound.eliminationSeq ?? 0) + 1,
      orElse: () => throw StateError('There is no round after ${previousRound.name}.'),
    );

    final debates = await debateRepository.fetchAllForRounds(tournamentId, [previousRound.id]);
    final ballots = await ballotRepository.fetchConfirmedForDebates(tournamentId, debates);

    final advancement = const BracketGenerator().advance(
      debates: debates,
      confirmedBallots: ballots,
      seedByTeamId: {for (final entry in category.entries) entry.teamId: entry.seed},
      format: format,
    );

    if (!advancement.isComplete) {
      throw StateError(
        '${advancement.unresolvedDebateIds.length} room(s) in ${previousRound.name} have no '
        'confirmed ballot yet. Confirm every result before drawing ${next.name}.',
      );
    }

    final rooms = const BracketGenerator().pairSeeded(
      teamIdsBySeed: advancement.teamIdsBySeed,
      format: format,
    );
    await _assignVenues(tournamentId, rooms);
    await debateRepository.replaceEliminationDraw(tournamentId, next.id, rooms);
    await roundRepository.update(next.copyWith(drawGenerated: true));

    return BracketOutcome(
      roundName: next.name,
      roomCount: rooms.length,
      warnings: [for (final room in rooms) ...room.warnings],
    );
  }

  /// Elimination rooms get the top-priority venues, in bracket order. No
  /// availability filter here: knockouts run on the last day with everything
  /// open, and a per-round availability record for an elimination round the
  /// admin never visited would just be empty anyway.
  Future<void> _assignVenues(String tournamentId, List<DrawnRoom> rooms) async {
    final venues = await venueRepository.watchByTournament(tournamentId).first;
    for (var i = 0; i < rooms.length && i < venues.length; i++) {
      rooms[i].venueId = venues[i].id;
    }
  }
}
