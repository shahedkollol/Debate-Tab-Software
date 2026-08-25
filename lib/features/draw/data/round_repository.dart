import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/round.dart';

class RoundRepository {
  RoundRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> _collection(String tournamentId) {
    return _firestore.collection('tournaments').doc(tournamentId).collection('rounds');
  }

  Stream<List<Round>> watchByTournament(String tournamentId) {
    return _collection(tournamentId).orderBy('roundNo').snapshots().map(
          (snap) =>
              snap.docs.map((d) => Round.fromFirestore(d.id, tournamentId, d.data())).toList(),
        );
  }

  Stream<Round?> watchById(String tournamentId, String roundId) {
    return _collection(tournamentId).doc(roundId).snapshots().map(
          (doc) => doc.exists ? Round.fromFirestore(doc.id, tournamentId, doc.data()!) : null,
        );
  }

  Future<String> create({
    required String tournamentId,
    required int roundNo,
    required String name,
    RoundStage stage = RoundStage.preliminary,
    String? breakCategoryId,
    int? eliminationSeq,
  }) async {
    final doc = await _collection(tournamentId).add({
      'roundNo': roundNo,
      'name': name,
      'stage': stage.name,
      'motionReleased': false,
      'silent': false,
      'drawGenerated': false,
      'drawReleased': false,
      'resultsReleased': false,
      'breakCategoryId': breakCategoryId,
      'eliminationSeq': eliminationSeq,
    });
    return doc.id;
  }

  Future<void> update(Round round) {
    return _collection(round.tournamentId).doc(round.id).set(round.toFirestore());
  }

  /// Used when a break category's bracket is regenerated - the elimination
  /// rounds it previously created go away with it, along with their debates.
  /// Preliminary rounds are never touched by this.
  Future<void> deleteEliminationRoundsFor({
    required String tournamentId,
    required String breakCategoryId,
  }) async {
    final snap = await _collection(tournamentId)
        .where('breakCategoryId', isEqualTo: breakCategoryId)
        .get();

    for (final roundDoc in snap.docs) {
      // Debates (and their ballots) live under the round, and Firestore
      // doesn't cascade deletes - so they have to be walked explicitly or
      // they linger as orphans that still show up in collection-group
      // queries later.
      final debates = await roundDoc.reference.collection('debates').get();
      for (final debate in debates.docs) {
        final ballots = await debate.reference.collection('ballots').get();
        for (final ballot in ballots.docs) {
          await ballot.reference.delete();
        }
        await debate.reference.delete();
      }
      await roundDoc.reference.delete();
    }
  }
}
