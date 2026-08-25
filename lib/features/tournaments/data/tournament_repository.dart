import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/tournament.dart';

class TournamentRepository {
  TournamentRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _collection =>
      _firestore.collection('tournaments');

  Stream<List<Tournament>> watchAll() {
    return _collection.orderBy('name').snapshots().map(
          (snap) => snap.docs.map((d) => Tournament.fromFirestore(d.id, d.data())).toList(),
        );
  }

  Stream<Tournament?> watchById(String id) {
    return _collection.doc(id).snapshots().map(
          (doc) => doc.exists ? Tournament.fromFirestore(doc.id, doc.data()!) : null,
        );
  }

  /// Slug lookup for the public site's `/public/{slug}` URLs. Slugs are not
  /// enforced unique anywhere, so this takes the first match rather than
  /// pretending there can only be one - a duplicate slug makes one of the two
  /// tournaments unreachable by URL, which is a naming problem for the admin
  /// to fix, not a crash.
  Stream<Tournament?> watchBySlug(String slug) {
    return _collection.where('slug', isEqualTo: slug).limit(1).snapshots().map((snap) {
      if (snap.docs.isEmpty) return null;
      final doc = snap.docs.first;
      return Tournament.fromFirestore(doc.id, doc.data());
    });
  }

  Future<String> create({
    required String name,
    required String slug,
    required TournamentFormat format,
    required String creatorUid,
  }) async {
    // A pre-allocated doc ref (not .add()) so the same id can be used in
    // both writes below - batch writes need known refs up front.
    final tournamentRef = _collection.doc();
    final userRef = _firestore.collection('users').doc(creatorUid);

    final batch = _firestore.batch();
    batch.set(tournamentRef, {
      'name': name,
      'slug': slug,
      'format': format.short,
      'creatorUid': creatorUid,
    });
    // Dotted field path so this only adds one key to tournamentRoles
    // without touching any of the user's other roles.
    batch.update(userRef, {
      'tournamentRoles.${tournamentRef.id}': {'role': 'admin'},
    });
    await batch.commit();

    return tournamentRef.id;
  }

  Future<void> update(Tournament tournament) {
    return _collection.doc(tournament.id).set(tournament.toFirestore());
  }

  /// Deletes ONLY the tournament document. Everything scoped to it is left
  /// behind, so this is almost never what you want - use [deleteWithContents]
  /// instead. Kept because a super admin clearing out a tournament created by
  /// hand in the console (with nothing under it yet) has no tree to walk.
  Future<void> delete(String id) {
    return _collection.doc(id).delete();
  }

  /// Deletes a tournament and everything scoped to it.
  ///
  /// Firestore does not cascade: deleting `tournaments/{id}` leaves every
  /// round, debate, ballot, team, adjudicator, venue and motion in place -
  /// invisible in the UI, but still returned by collection-group queries and
  /// still billed. There's no Cloud Function in this project to do it server
  /// side, so the client walks the tree itself.
  ///
  /// Returns the number of documents removed, which is the only honest thing
  /// to report afterwards - "deleted" without a count hides a cascade that
  /// silently did nothing.
  Future<int> deleteWithContents({
    required String id,
    required String currentUid,
  }) async {
    final tournamentRef = _collection.doc(id);
    final refs = <DocumentReference<Map<String, dynamic>>>[];

    // Deepest first. Order matters less for correctness than for what a
    // failure halfway through leaves behind: a ballot whose debate is gone
    // is unreachable, while a debate whose ballots are gone is merely empty
    // and can be re-entered.
    final rounds = await tournamentRef.collection('rounds').get();
    for (final round in rounds.docs) {
      final debates = await round.reference.collection('debates').get();
      for (final debate in debates.docs) {
        final ballots = await debate.reference.collection('ballots').get();
        refs.addAll(ballots.docs.map((d) => d.reference));
        refs.add(debate.reference);
      }
      final availability = await round.reference.collection('availability').get();
      refs.addAll(availability.docs.map((d) => d.reference));
      refs.add(round.reference);
    }

    for (final name in const ['breakCategories', 'publicReleases']) {
      final snap = await tournamentRef.collection(name).get();
      refs.addAll(snap.docs.map((d) => d.reference));
    }

    // teams/venues/motions are top-level collections keyed by a
    // tournamentRef field rather than nested under the tournament, so they
    // need a query each instead of a subcollection walk.
    for (final name in const ['teams', 'venues', 'motions']) {
      final snap =
          await _firestore.collection(name).where('tournamentRef', isEqualTo: id).get();
      refs.addAll(snap.docs.map((d) => d.reference));
    }

    // Adjudicators are the same shape, but carry feedback beneath them.
    final adjudicators =
        await _firestore.collection('adjudicators').where('tournamentRef', isEqualTo: id).get();
    for (final adjudicator in adjudicators.docs) {
      final feedback = await adjudicator.reference.collection('feedback').get();
      refs.addAll(feedback.docs.map((d) => d.reference));
      refs.add(adjudicator.reference);
    }

    await _commitDeletes(refs);

    // Only this user's role cache is cleared: firestore.rules restricts
    // reading users/{uid} to that user (or a super admin), so a co-admin's
    // stale tournamentRoles entry can't be reached from here. It's harmless -
    // it resolves to a tournament that no longer exists, which the dashboard
    // already handles - and it disappears the next time they sign in and
    // their profile is rewritten.
    await _firestore.collection('users').doc(currentUid).update({
      'tournamentRoles.$id': FieldValue.delete(),
    });

    // The tournament document goes last, deliberately. Every rule protecting
    // the documents above authorizes through
    // `get(tournaments/{id}).data.creatorUid`, so removing it first would
    // make that lookup fail and lock the admin out of deleting the rest.
    await tournamentRef.delete();

    return refs.length + 1;
  }

  /// Firestore caps a batch at 500 writes. 400 leaves headroom rather than
  /// riding the limit exactly.
  Future<void> _commitDeletes(List<DocumentReference<Map<String, dynamic>>> refs) async {
    const chunkSize = 400;
    for (var i = 0; i < refs.length; i += chunkSize) {
      final batch = _firestore.batch();
      for (final ref in refs.skip(i).take(chunkSize)) {
        batch.delete(ref);
      }
      await batch.commit();
    }
  }
}
