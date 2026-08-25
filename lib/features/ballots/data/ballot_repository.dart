import 'package:cloud_firestore/cloud_firestore.dart';

import '../../draw/domain/debate.dart';
import '../domain/ballot.dart';

class BallotRepository {
  BallotRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> _collection(
    String tournamentId,
    String roundId,
    String debateId,
  ) {
    return _firestore
        .collection('tournaments')
        .doc(tournamentId)
        .collection('rounds')
        .doc(roundId)
        .collection('debates')
        .doc(debateId)
        .collection('ballots');
  }

  Stream<List<Ballot>> watchByDebate(String tournamentId, String roundId, String debateId) {
    return _collection(tournamentId, roundId, debateId).snapshots().map(
          (snap) =>
              snap.docs.map((d) => Ballot.fromFirestore(d.id, debateId, d.data())).toList(),
        );
  }

  Future<void> submit({
    required String tournamentId,
    required String roundId,
    required String debateId,
    required String submitterUid,
    required Ballot ballot,
    String? submitterAdjudicatorId,
    String? submitterToken,
  }) async {
    final data = ballot.toFirestore();
    data['submitterUid'] = submitterUid;
    data['submittedAt'] = FieldValue.serverTimestamp();
    // Only present for the /judge/{id}/{token} flow - firestore.rules
    // checks these against the real adjudicator record to allow the write
    // without requiring a signed-in session at all.
    if (submitterAdjudicatorId != null) data['submitterAdjudicatorId'] = submitterAdjudicatorId;
    if (submitterToken != null) data['submitterToken'] = submitterToken;
    await _collection(tournamentId, roundId, debateId).add(data);
  }

  Future<void> setConfirmed({
    required String tournamentId,
    required String roundId,
    required String debateId,
    required String ballotId,
    required bool confirmed,
  }) {
    return _collection(tournamentId, roundId, debateId)
        .doc(ballotId)
        .update({'confirmed': confirmed});
  }

  Future<void> setDiscarded({
    required String tournamentId,
    required String roundId,
    required String debateId,
    required String ballotId,
    required bool discarded,
  }) {
    return _collection(tournamentId, roundId, debateId)
        .doc(ballotId)
        .update({'discarded': discarded});
  }

  /// Every confirmed, non-discarded ballot across the given debates - the
  /// input to standings computation and (eventually) Draw's points-by-
  /// bracket step. Same per-debate-fetch pattern as
  /// DebateRepository.fetchAllForRounds and for the same reason: no
  /// collectionGroup query needed when the debate ids are already known,
  /// and it avoids a denormalized tournamentId field just to filter one
  /// back out.
  Future<List<Ballot>> fetchConfirmedForDebates(
    String tournamentId,
    List<Debate> debates,
  ) async {
    final results = <Ballot>[];
    for (final debate in debates) {
      final snap = await _collection(tournamentId, debate.roundId, debate.id)
          .where('confirmed', isEqualTo: true)
          .where('discarded', isEqualTo: false)
          .get();
      results.addAll(snap.docs.map((d) => Ballot.fromFirestore(d.id, debate.id, d.data())));
    }
    return results;
  }

  /// Every ballot across the given debates, regardless of status — the
  /// audit tab needs to show the full trail including unconfirmed and
  /// discarded submissions. Same per-debate-fetch pattern as
  /// fetchConfirmedForDebates, just without the where-clause filters.
  Future<List<Ballot>> fetchAllForDebates(
    String tournamentId,
    List<Debate> debates,
  ) async {
    final results = <Ballot>[];
    for (final debate in debates) {
      final snap = await _collection(tournamentId, debate.roundId, debate.id).get();
      results.addAll(snap.docs.map((d) => Ballot.fromFirestore(d.id, debate.id, d.data())));
    }
    return results;
  }
}
