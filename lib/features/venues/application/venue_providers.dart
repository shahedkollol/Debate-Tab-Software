import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../data/venue_repository.dart';
import '../domain/venue.dart';

final venueRepositoryProvider = Provider<VenueRepository>((ref) {
  return VenueRepository(ref.watch(firestoreProvider));
});

final venueListProvider = StreamProvider.family<List<Venue>, String>((ref, tournamentId) {
  return ref.watch(venueRepositoryProvider).watchByTournament(tournamentId);
});
