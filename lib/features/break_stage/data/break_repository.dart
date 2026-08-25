import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/break_category.dart';

class BreakRepository {
  BreakRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> _collection(String tournamentId) {
    return _firestore
        .collection('tournaments')
        .doc(tournamentId)
        .collection('breakCategories');
  }

  /// Every category, announced or not. Admin-only in practice: firestore.rules
  /// only lets an unannounced category be read by a tournament admin, and
  /// because rules are filters-in-reverse - a query is rejected outright
  /// unless the rule can be proven for every document it could return - this
  /// unfiltered query fails for anyone else. Public callers want
  /// [watchAnnounced] instead.
  Stream<List<BreakCategory>> watchByTournament(String tournamentId) {
    return _collection(tournamentId).snapshots().map(
          (snap) => snap.docs
              .map((d) => BreakCategory.fromFirestore(d.id, tournamentId, d.data()))
              .toList()
            ..sort((a, b) => a.name.compareTo(b.name)),
        );
  }

  /// Only categories whose elimination rounds have been generated - the
  /// point at which the tab team has committed to the break and it stops
  /// being a draft.
  ///
  /// The `where` clause isn't a convenience, it's what makes the query legal
  /// for a signed-out visitor: it's the client half of the rules condition,
  /// and without it Firestore rejects the read rather than quietly returning
  /// the subset. Sorting stays client-side so this needs no composite index.
  Stream<List<BreakCategory>> watchAnnounced(String tournamentId) {
    return _collection(tournamentId)
        .where('roundsGenerated', isEqualTo: true)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((d) => BreakCategory.fromFirestore(d.id, tournamentId, d.data()))
              .toList()
            ..sort((a, b) => a.name.compareTo(b.name)),
        );
  }

  Stream<BreakCategory?> watchById(String tournamentId, String categoryId) {
    return _collection(tournamentId).doc(categoryId).snapshots().map(
          (doc) => doc.exists
              ? BreakCategory.fromFirestore(doc.id, tournamentId, doc.data()!)
              : null,
        );
  }

  Future<BreakCategory?> fetchById(String tournamentId, String categoryId) async {
    final doc = await _collection(tournamentId).doc(categoryId).get();
    if (!doc.exists) return null;
    return BreakCategory.fromFirestore(doc.id, tournamentId, doc.data()!);
  }

  Future<String> create({
    required String tournamentId,
    required String name,
    required int breakSize,
    Set<String> eligibleTeamIds = const {},
  }) async {
    final doc = await _collection(tournamentId).add({
      'name': name,
      'breakSize': breakSize,
      'eligibleTeamIds': eligibleTeamIds.toList()..sort(),
      'entries': const <Map<String, dynamic>>[],
      'warnings': const <String>[],
      'roundsGenerated': false,
    });
    return doc.id;
  }

  Future<void> update(BreakCategory category) {
    return _collection(category.tournamentId).doc(category.id).set(category.toFirestore());
  }

  Future<void> delete(String tournamentId, String categoryId) {
    return _collection(tournamentId).doc(categoryId).delete();
  }
}
