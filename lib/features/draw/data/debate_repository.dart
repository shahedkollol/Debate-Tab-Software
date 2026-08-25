import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/debate.dart';
import '../domain/draw_generator.dart';

class DebateRepository {
  DebateRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> _collection(String tournamentId, String roundId) {
    return _firestore
        .collection('tournaments')
        .doc(tournamentId)
        .collection('rounds')
        .doc(roundId)
        .collection('debates');
  }

  Stream<List<Debate>> watchByRound(String tournamentId, String roundId) {
    return _collection(tournamentId, roundId).snapshots().map(
          (snap) => snap.docs.map((d) => Debate.fromFirestore(d.id, roundId, d.data())).toList(),
        );
  }

  /// One-off fetch (not a stream) of every debate across the given rounds -
  /// used to compute position history and past matchups before generating
  /// a new round's draw. No collectionGroup query here on purpose: debates
  /// live under rounds/{roundId}, which live under tournaments/{id}, and a
  /// collectionGroup('debates') query would span every tournament in the
  /// database. Fetching per-round instead avoids needing a denormalized
  /// tournamentId field on Debate just to filter that back out.
  Future<List<Debate>> fetchAllForRounds(String tournamentId, List<String> roundIds) async {
    final results = <Debate>[];
    for (final roundId in roundIds) {
      final snap = await _collection(tournamentId, roundId).get();
      results.addAll(snap.docs.map((d) => Debate.fromFirestore(d.id, roundId, d.data())));
    }
    return results;
  }

  /// Replaces whatever draft debates already exist for this round (if
  /// "Generate draw" is run a second time) with a freshly generated set.
  Future<void> replaceRoundDraw(
    String tournamentId,
    String roundId,
    List<DrawnRoom> rooms,
  ) async {
    final collection = _collection(tournamentId, roundId);
    final existing = await collection.get();

    // Ballots live under debates/{id}/ballots and Firestore doesn't cascade,
    // so deleting the debate alone would leave them behind - invisible in the
    // UI but still returned by the collectionGroup('ballots') query the
    // standings use. Cleared explicitly, before the debates that own them.
    for (final doc in existing.docs) {
      final ballots = await doc.reference.collection('ballots').get();
      for (final ballot in ballots.docs) {
        await ballot.reference.delete();
      }
    }

    final batch = _firestore.batch();
    for (final doc in existing.docs) {
      batch.delete(doc.reference);
    }
    for (final room in rooms) {
      batch.set(collection.doc(), {
        'teams': room.teams.map((t) => t.toMap()).toList(),
        'venueId': room.venueId,
        'bracket': room.bracketPoints,
        'confirmed': false,
      });
    }
    await batch.commit();
  }

  /// Elimination rooms carry no bracket points - the pairing came from break
  /// seeds, not from a points bracket - so `bracket` is left null rather than
  /// written as 0, which would read as "everyone on zero points".
  Future<void> replaceEliminationDraw(
    String tournamentId,
    String roundId,
    List<DrawnRoom> rooms,
  ) async {
    final collection = _collection(tournamentId, roundId);
    final existing = await collection.get();

    for (final doc in existing.docs) {
      final ballots = await doc.reference.collection('ballots').get();
      for (final ballot in ballots.docs) {
        await ballot.reference.delete();
      }
    }

    final batch = _firestore.batch();
    for (final doc in existing.docs) {
      batch.delete(doc.reference);
    }
    for (final room in rooms) {
      batch.set(collection.doc(), {
        'teams': room.teams.map((t) => t.toMap()).toList(),
        'venueId': room.venueId,
        'bracket': null,
        'confirmed': false,
      });
    }
    await batch.commit();
  }

  Future<void> update(String tournamentId, Debate debate) {
    return _collection(tournamentId, debate.roundId).doc(debate.id).set(debate.toFirestore());
  }
}
