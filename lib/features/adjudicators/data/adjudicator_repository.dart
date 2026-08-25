import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/adjudicator.dart';

class AdjudicatorRepository {
  AdjudicatorRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _collection =>
      _firestore.collection('adjudicators');

  Stream<List<Adjudicator>> watchByTournament(String tournamentId) {
    return _collection
        .where('tournamentRef', isEqualTo: tournamentId)
        .orderBy('name')
        .snapshots()
        .map((snap) => snap.docs.map((d) => Adjudicator.fromFirestore(d.id, d.data())).toList());
  }

  /// Used by the /judge/{id}/{token} flow to look up an adjudicator with
  /// no auth session at all - relies on firestore.rules' public read on
  /// this collection, same as every other list screen in the app.
  Future<Adjudicator?> fetchById(String id) async {
    final doc = await _collection.doc(id).get();
    return doc.exists ? Adjudicator.fromFirestore(doc.id, doc.data()!) : null;
  }

  Future<String> create(Adjudicator adjudicator) async {
    final doc = await _collection.add(adjudicator.toFirestore());
    return doc.id;
  }

  Future<void> update(Adjudicator adjudicator) {
    return _collection.doc(adjudicator.id).set(adjudicator.toFirestore());
  }

  Future<void> delete(String id) {
    return _collection.doc(id).delete();
  }

  /// Overwrites any existing token - the old link stops working the
  /// moment a new one is generated, which is the whole point of offering
  /// "regenerate" as a revoke mechanism.
  Future<String> regeneratePrivateUrlToken(String adjudicatorId) async {
    final token = '${DateTime.now().microsecondsSinceEpoch}${Random().nextInt(999999999)}';
    await _collection.doc(adjudicatorId).update({'privateUrlToken': token});
    return token;
  }
}

