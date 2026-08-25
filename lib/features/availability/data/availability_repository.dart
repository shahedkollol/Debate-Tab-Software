import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/round_availability.dart';

class AvailabilityRepository {
  AvailabilityRepository(this._firestore);

  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> _doc(String tournamentId, String roundId) {
    return _firestore
        .collection('tournaments')
        .doc(tournamentId)
        .collection('rounds')
        .doc(roundId)
        .collection('availability')
        .doc(RoundAvailability.documentId);
  }

  /// Never emits null: a missing document means nobody has been marked
  /// unavailable yet, which is the same thing as an empty set. Callers
  /// therefore don't need a null branch anywhere.
  Stream<RoundAvailability> watch(String tournamentId, String roundId) {
    return _doc(tournamentId, roundId).snapshots().map((snap) {
      if (!snap.exists) {
        return RoundAvailability(tournamentId: tournamentId, roundId: roundId);
      }
      return RoundAvailability.fromFirestore(tournamentId, roundId, snap.data()!);
    });
  }

  /// One-off read, for the draw/allocation services that need availability
  /// once at generate time rather than as a live stream.
  Future<RoundAvailability> fetch(String tournamentId, String roundId) async {
    final snap = await _doc(tournamentId, roundId).get();
    if (!snap.exists) {
      return RoundAvailability(tournamentId: tournamentId, roundId: roundId);
    }
    return RoundAvailability.fromFirestore(tournamentId, roundId, snap.data()!);
  }

  Future<void> save(RoundAvailability availability) {
    return _doc(availability.tournamentId, availability.roundId)
        .set(availability.toFirestore());
  }

  /// "Same people are out as last round" - by far the common case at a real
  /// tournament, where an absence usually lasts the whole day rather than
  /// one round.
  Future<RoundAvailability> copyForward({
    required String tournamentId,
    required String fromRoundId,
    required String toRoundId,
  }) async {
    final source = await fetch(tournamentId, fromRoundId);
    final copied = source.copyToRound(toRoundId);
    await save(copied);
    return copied;
  }
}
