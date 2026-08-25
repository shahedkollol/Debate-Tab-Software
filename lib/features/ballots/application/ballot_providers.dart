import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../data/ballot_repository.dart';
import '../domain/ballot.dart';

final ballotRepositoryProvider = Provider<BallotRepository>((ref) {
  return BallotRepository(ref.watch(firestoreProvider));
});

/// Keyed by (tournamentId, roundId, debateId) - a Dart 3 record again, same
/// reasoning as debateListProvider's key in the draw feature.
final ballotListProvider = StreamProvider.family<List<Ballot>,
    (String tournamentId, String roundId, String debateId)>((ref, key) {
  return ref.watch(ballotRepositoryProvider).watchByDebate(key.$1, key.$2, key.$3);
});
