import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../data/adjudicator_repository.dart';
import '../domain/adjudicator.dart';

final adjudicatorRepositoryProvider = Provider<AdjudicatorRepository>((ref) {
  return AdjudicatorRepository(ref.watch(firestoreProvider));
});

final adjudicatorListProvider = StreamProvider.family<List<Adjudicator>, String>(
  (ref, tournamentId) {
    return ref.watch(adjudicatorRepositoryProvider).watchByTournament(tournamentId);
  },
);

/// One-off fetch, not a stream - used by the /judge/{id}/{token} flow to
/// verify a link before showing anything.
final adjudicatorByIdFutureProvider = FutureProvider.family<Adjudicator?, String>(
  (ref, id) => ref.watch(adjudicatorRepositoryProvider).fetchById(id),
);
