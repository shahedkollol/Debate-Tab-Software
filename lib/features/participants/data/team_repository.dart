import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/team.dart';

class TeamRepository {
  TeamRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _collection => _firestore.collection('teams');

  /// Filtered by tournamentRef - this is a top-level collection (not a
  /// tournaments/{id}/teams subcollection) because a team only ever
  /// belongs to one tournament, so there's nothing a subcollection would
  /// buy here; see the Firestore schema PDF for the reasoning.
  Stream<List<Team>> watchByTournament(String tournamentId) {
    return _collection
        .where('tournamentRef', isEqualTo: tournamentId)
        .orderBy('reference')
        .snapshots()
        .map((snap) => snap.docs.map((d) => Team.fromFirestore(d.id, d.data())).toList());
  }

  Stream<Team?> watchById(String id) {
    return _collection.doc(id).snapshots().map(
          (doc) => doc.exists ? Team.fromFirestore(doc.id, doc.data()!) : null,
        );
  }

  Future<String> create(Team team) async {
    final doc = await _collection.add(team.toFirestore());
    return doc.id;
  }

  Future<void> update(Team team) {
    return _collection.doc(team.id).set(team.toFirestore());
  }

  Future<void> delete(String id) {
    return _collection.doc(id).delete();
  }
}
