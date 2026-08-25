import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/public_standings_release.dart';

class PublicReleaseRepository {
  PublicReleaseRepository(this._firestore);

  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> _standingsDoc(String tournamentId) {
    return _firestore
        .collection('tournaments')
        .doc(tournamentId)
        .collection('publicReleases')
        .doc(PublicStandingsRelease.documentId);
  }

  /// Null until an admin has published at least once, which the public page
  /// shows as "standings have not been published yet" rather than an empty
  /// table - those are different statements.
  Stream<PublicStandingsRelease?> watchStandings(String tournamentId) {
    return _standingsDoc(tournamentId).snapshots().map(
          (snap) => snap.exists ? PublicStandingsRelease.fromFirestore(snap.data()!) : null,
        );
  }

  Future<void> saveStandings(String tournamentId, PublicStandingsRelease release) {
    final data = release.toFirestore();
    data['publishedAt'] = FieldValue.serverTimestamp();
    return _standingsDoc(tournamentId).set(data);
  }

  /// Unpublishing exists because a mistaken release is the one thing an admin
  /// needs to undo instantly - faster than fixing the underlying ballots.
  Future<void> deleteStandings(String tournamentId) {
    return _standingsDoc(tournamentId).delete();
  }
}
