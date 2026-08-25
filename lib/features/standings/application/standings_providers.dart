import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../ballots/application/ballot_providers.dart';
import '../../draw/application/draw_providers.dart';
import '../../participants/application/participants_providers.dart';
import '../../tournaments/domain/tournament.dart';
import '../data/standings_service.dart';
import '../domain/standings_calculator.dart';

final standingsServiceProvider = Provider<StandingsService>((ref) {
  return StandingsService(
    roundRepository: ref.watch(roundRepositoryProvider),
    debateRepository: ref.watch(debateRepositoryProvider),
    ballotRepository: ref.watch(ballotRepositoryProvider),
    teamRepository: ref.watch(teamRepositoryProvider),
  );
});

/// One-off computed result, not a live stream - standings are expensive
/// enough (fetching every prelim ballot) that recomputing on every
/// Firestore change isn't worth it. Re-open the page (or add a refresh
/// button) to recompute after new results come in.
final standingsProvider = FutureProvider.family<
    ({List<TeamStanding> teams, List<SpeakerStanding> speakers}),
    ({String tournamentId, TournamentFormat format})>((ref, args) async {
  final teams = await ref.watch(teamListProvider(args.tournamentId).future);
  return ref.watch(standingsServiceProvider).computeStandings(
        tournamentId: args.tournamentId,
        teams: teams,
        format: args.format,
      );
});
