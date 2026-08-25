import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../data/availability_repository.dart';
import '../domain/round_availability.dart';

final availabilityRepositoryProvider = Provider<AvailabilityRepository>((ref) {
  return AvailabilityRepository(ref.watch(firestoreProvider));
});

/// Keyed by (tournamentId, roundId) using a Dart 3 record, same reasoning
/// as debateListProvider in the draw feature. Never AsyncValue-null: a
/// round with no absences recorded yet resolves to an empty
/// RoundAvailability rather than null.
final roundAvailabilityProvider =
    StreamProvider.family<RoundAvailability, (String tournamentId, String roundId)>((ref, key) {
  return ref.watch(availabilityRepositoryProvider).watch(key.$1, key.$2);
});
