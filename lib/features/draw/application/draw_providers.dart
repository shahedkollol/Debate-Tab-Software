import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../../availability/application/availability_providers.dart';
import '../../availability/data/availability_repository.dart';
import '../../availability/domain/round_availability.dart';
import '../../ballots/application/ballot_providers.dart';
import '../../ballots/data/ballot_repository.dart';
import '../../ballots/domain/points_calculator.dart';
import '../../participants/application/participants_providers.dart';
import '../../participants/data/team_repository.dart';
import '../../participants/domain/team.dart';
import '../../tournaments/domain/tournament.dart';
import '../../venues/application/venue_providers.dart';
import '../../venues/data/venue_repository.dart';
import '../data/debate_repository.dart';
import '../data/round_repository.dart';
import '../domain/debate.dart';
import '../domain/draw_generator.dart';
import '../domain/draw_history.dart';
import '../domain/round.dart';

final roundRepositoryProvider = Provider<RoundRepository>((ref) {
  return RoundRepository(ref.watch(firestoreProvider));
});

final debateRepositoryProvider = Provider<DebateRepository>((ref) {
  return DebateRepository(ref.watch(firestoreProvider));
});

final roundListProvider = StreamProvider.family<List<Round>, String>((ref, tournamentId) {
  return ref.watch(roundRepositoryProvider).watchByTournament(tournamentId);
});

final roundByIdProvider =
    StreamProvider.family<Round?, (String tournamentId, String roundId)>((ref, key) {
  return ref.watch(roundRepositoryProvider).watchById(key.$1, key.$2);
});

/// Keyed by (tournamentId, roundId) using a Dart 3 record - records have
/// built-in structural equality, which is what Riverpod's family needs to
/// cache correctly, without a hand-written key class just for this.
final debateListProvider =
    StreamProvider.family<List<Debate>, (String tournamentId, String roundId)>((ref, key) {
  return ref.watch(debateRepositoryProvider).watchByRound(key.$1, key.$2);
});

final drawServiceProvider = Provider<DrawService>((ref) {
  return DrawService(
    teamRepository: ref.watch(teamRepositoryProvider),
    roundRepository: ref.watch(roundRepositoryProvider),
    debateRepository: ref.watch(debateRepositoryProvider),
    ballotRepository: ref.watch(ballotRepositoryProvider),
    availabilityRepository: ref.watch(availabilityRepositoryProvider),
    venueRepository: ref.watch(venueRepositoryProvider),
  );
});

/// Orchestrates generating a round's draw: gather teams and history, run
/// the pure DrawGenerator, save the result. Kept separate from
/// DrawGenerator itself so the algorithm stays Firestore-free and testable
/// on its own - this class is the only thing that touches repositories.
class DrawService {
  DrawService({
    required this.teamRepository,
    required this.roundRepository,
    required this.debateRepository,
    required this.ballotRepository,
    required this.availabilityRepository,
    required this.venueRepository,
  });

  final TeamRepository teamRepository;
  final RoundRepository roundRepository;
  final DebateRepository debateRepository;
  final BallotRepository ballotRepository;
  final AvailabilityRepository availabilityRepository;
  final VenueRepository venueRepository;

  Future<DrawResult> generateDraw({
    required String tournamentId,
    required Round round,
    required TournamentFormat format,
  }) async {
    final availability = await availabilityRepository.fetch(tournamentId, round.id);

    final allTeams = await teamRepository.watchByTournament(tournamentId).first;
    // Byes are never drawn; teams marked unavailable for this round are
    // dropped before bracketing, so they don't leave a hole in a room. Their
    // accumulated points stay untouched - they just sit this round out.
    final eligibleTeams = allTeams
        .where((t) => t.type != TeamType.bye && availability.isTeamAvailable(t.id))
        .toList();

    final allRounds = await roundRepository.watchByTournament(tournamentId).first;
    // Prelim rounds only - elimination rounds get seeded from break
    // standings instead, not from this bracket-by-points path at all.
    final priorRoundIds = allRounds
        .where((r) => r.roundNo < round.roundNo && r.stage == RoundStage.preliminary)
        .map((r) => r.id)
        .toList();
    final pastDebates = await debateRepository.fetchAllForRounds(tournamentId, priorRoundIds);

    // Fixed: was stubbed at 0 for every team until Ballots existed. Now
    // pulls real points from confirmed, non-discarded ballots in prior
    // prelim rounds - round 1 still behaves the same (nothing confirmed
    // yet means everyone's still at 0), but round 2+ now actually
    // brackets by real standings.
    final confirmedBallots =
        await ballotRepository.fetchConfirmedForDebates(tournamentId, pastDebates);
    final currentPoints = computePointsFromBallots(confirmedBallots, eligibleTeams);

    final positionHistory = computePositionHistory(pastDebates);
    final pastMatchupKeys = computePastMatchupKeys(pastDebates);

    final result = const DrawGenerator().generate(
      teams: eligibleTeams,
      format: format,
      currentPoints: currentPoints,
      positionHistory: positionHistory,
      pastMatchupKeys: pastMatchupKeys,
    );

    await _assignVenues(tournamentId, round.id, result, availability);

    await debateRepository.replaceRoundDraw(tournamentId, round.id, result.rooms);
    await roundRepository.update(round.copyWith(drawGenerated: true));

    return result;
  }

  /// Best rooms to the top brackets. Venues come back from the repository
  /// already sorted priority-descending, and DrawGenerator emits rooms
  /// bracket-descending, so this is a straight zip - which is exactly what
  /// Venue.priority was documented to be for. Rooms beyond the available
  /// venue count keep a null venueId rather than being denied a draw; an
  /// admin short on rooms still needs the pairings.
  Future<void> _assignVenues(
    String tournamentId,
    String roundId,
    DrawResult result,
    RoundAvailability availability,
  ) async {
    final venues = await venueRepository.watchByTournament(tournamentId).first;
    final usable = venues.where((v) => availability.isVenueAvailable(v.id)).toList();

    for (var i = 0; i < result.rooms.length; i++) {
      final room = result.rooms[i];
      if (i < usable.length) {
        room.venueId = usable[i].id;
      } else {
        room.warnings.add('No venue available for this room.');
      }
    }
  }
}
