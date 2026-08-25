import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../../ballots/application/ballot_providers.dart';
import '../../draw/application/draw_providers.dart';
import '../../participants/application/participants_providers.dart';
import '../../tournaments/application/tournament_providers.dart';
import '../../tournaments/domain/tournament.dart';
import '../data/public_release_repository.dart';
import '../data/public_release_service.dart';
import '../domain/public_standings_release.dart';

final publicReleaseRepositoryProvider = Provider<PublicReleaseRepository>((ref) {
  return PublicReleaseRepository(ref.watch(firestoreProvider));
});

final publicReleaseServiceProvider = Provider<PublicReleaseService>((ref) {
  return PublicReleaseService(
    releaseRepository: ref.watch(publicReleaseRepositoryProvider),
    roundRepository: ref.watch(roundRepositoryProvider),
    debateRepository: ref.watch(debateRepositoryProvider),
    ballotRepository: ref.watch(ballotRepositoryProvider),
    teamRepository: ref.watch(teamRepositoryProvider),
  );
});

final publicStandingsProvider =
    StreamProvider.family<PublicStandingsRelease?, String>((ref, tournamentId) {
  return ref.watch(publicReleaseRepositoryProvider).watchStandings(tournamentId);
});

/// Resolves a `/public/{slug}` URL to a tournament. Separate from
/// tournamentByIdProvider because the public site's URLs are slugs by design -
/// a shareable link shouldn't contain a Firestore document id.
final tournamentBySlugProvider =
    StreamProvider.family<Tournament?, String>((ref, slug) {
  return ref.watch(tournamentRepositoryProvider).watchBySlug(slug);
});
