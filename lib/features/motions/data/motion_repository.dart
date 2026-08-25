import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/motion.dart';

class MotionRepository {
  MotionRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _collection => _firestore.collection('motions');

  Stream<List<Motion>> watchByTournament(String tournamentId) {
    return _collection.where('tournamentRef', isEqualTo: tournamentId).snapshots().map(
          (snap) => snap.docs.map((d) => Motion.fromFirestore(d.id, d.data())).toList(),
        );
  }

  Future<void> create({
    required String tournamentId,
    required String text,
    String? roundId,
    String? infoSlide,
  }) {
    return _collection.add({
      'tournamentRef': tournamentId,
      'text': text,
      'roundId': roundId,
      'infoSlide': infoSlide,
    });
  }

  Future<void> update(Motion motion) {
    return _collection.doc(motion.id).set(motion.toFirestore());
  }

  Future<void> delete(String id) {
    return _collection.doc(id).delete();
  }
}
