import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/venue.dart';

class VenueRepository {
  VenueRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _collection => _firestore.collection('venues');

  Stream<List<Venue>> watchByTournament(String tournamentId) {
    return _collection
        .where('tournamentRef', isEqualTo: tournamentId)
        .orderBy('priority', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map((d) => Venue.fromFirestore(d.id, d.data())).toList());
  }

  Future<void> create({
    required String tournamentId,
    required String name,
    required int priority,
  }) {
    return _collection.add({'tournamentRef': tournamentId, 'name': name, 'priority': priority});
  }

  Future<void> update(Venue venue) {
    return _collection.doc(venue.id).set(venue.toFirestore());
  }

  Future<void> delete(String id) {
    return _collection.doc(id).delete();
  }
}
