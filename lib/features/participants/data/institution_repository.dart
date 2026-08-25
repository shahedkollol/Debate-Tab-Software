import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/institution.dart';

class InstitutionRepository {
  InstitutionRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _collection =>
      _firestore.collection('institutions');

  /// Deliberately unfiltered - institutions are shared across tournaments,
  /// so admins pick from the same master list rather than each tournament
  /// keeping its own copy.
  Stream<List<Institution>> watchAll() {
    return _collection.orderBy('name').snapshots().map(
          (snap) => snap.docs.map((d) => Institution.fromFirestore(d.id, d.data())).toList(),
        );
  }

  Future<String> create({required String name, required String code}) async {
    final doc = await _collection.add({'name': name, 'code': code});
    return doc.id;
  }

  Future<void> update(Institution institution) {
    return _collection.doc(institution.id).set(institution.toFirestore());
  }

  Future<void> delete(String id) {
    return _collection.doc(id).delete();
  }
}
