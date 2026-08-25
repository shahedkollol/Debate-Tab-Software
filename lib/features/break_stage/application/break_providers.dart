import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../../ballots/application/ballot_providers.dart';
import '../../draw/application/draw_providers.dart';
import '../../participants/application/participants_providers.dart';
import '../../standings/application/standings_providers.dart';
import '../../venues/application/venue_providers.dart';
import '../data/break_repository.dart';
import '../data/break_service.dart';
import '../domain/break_category.dart';

final breakRepositoryProvider = Provider<BreakRepository>((ref) {
  return BreakRepository(ref.watch(firestoreProvider));
});

final breakCategoryListProvider =
    StreamProvider.family<List<BreakCategory>, String>((ref, tournamentId) {
  return ref.watch(breakRepositoryProvider).watchByTournament(tournamentId);
});

/// The public site's view of the break: announced categories only.
///
/// Deliberately a separate provider rather than a filter over
/// [breakCategoryListProvider], because the difference isn't cosmetic - this
/// one issues a query firestore.rules will accept without a session, and the
/// other issues one it rejects. Filtering the admin list client-side would
/// leave the public page erroring out for visitors.
final announcedBreakCategoryListProvider =
    StreamProvider.family<List<BreakCategory>, String>((ref, tournamentId) {
  return ref.watch(breakRepositoryProvider).watchAnnounced(tournamentId);
});

/// Keyed by (tournamentId, categoryId) - a record, for the same structural-
/// equality reason the draw providers use one.
final breakCategoryByIdProvider =
    StreamProvider.family<BreakCategory?, (String tournamentId, String categoryId)>((ref, key) {
  return ref.watch(breakRepositoryProvider).watchById(key.$1, key.$2);
});

final breakServiceProvider = Provider<BreakService>((ref) {
  return BreakService(
    breakRepository: ref.watch(breakRepositoryProvider),
    roundRepository: ref.watch(roundRepositoryProvider),
    debateRepository: ref.watch(debateRepositoryProvider),
    ballotRepository: ref.watch(ballotRepositoryProvider),
    teamRepository: ref.watch(teamRepositoryProvider),
    venueRepository: ref.watch(venueRepositoryProvider),
    standingsService: ref.watch(standingsServiceProvider),
  );
});
