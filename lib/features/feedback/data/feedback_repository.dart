import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/adjudicator_feedback.dart';

class FeedbackRepository {
  FeedbackRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> _collection(String adjudicatorId) {
    return _firestore
        .collection('adjudicators')
        .doc(adjudicatorId)
        .collection('feedback');
  }

  /// Newest first. Sorted client-side rather than with `orderBy` because
  /// `submittedAt` is a server timestamp: a just-submitted document appears
  /// locally with a null value, and an `orderBy` on that field would drop it
  /// from the stream until the server round-trip lands - the one moment the
  /// submitter is most likely to be looking.
  Stream<List<AdjudicatorFeedback>> watchForAdjudicator(String adjudicatorId) {
    return _collection(adjudicatorId).snapshots().map((snap) {
      final items = snap.docs
          .map((d) => AdjudicatorFeedback.fromFirestore(d.id, adjudicatorId, d.data()))
          .toList();
      items.sort((a, b) {
        final aTime = a.submittedAt;
        final bTime = b.submittedAt;
        if (aTime == null && bTime == null) return 0;
        if (aTime == null) return -1; // pending write floats to the top
        if (bTime == null) return 1;
        return bTime.compareTo(aTime);
      });
      return items;
    });
  }

  Future<List<AdjudicatorFeedback>> fetchForAdjudicator(String adjudicatorId) async {
    final snap = await _collection(adjudicatorId).get();
    return snap.docs
        .map((d) => AdjudicatorFeedback.fromFirestore(d.id, adjudicatorId, d.data()))
        .toList();
  }

  /// [submitterAdjudicatorId] / [submitterToken] are only set on the
  /// session-less /judge/{id}/{token} path, where firestore.rules validates
  /// the pair instead of requiring an auth session. A signed-in admin
  /// entering feedback from paper forms leaves both null.
  Future<void> submit(AdjudicatorFeedback feedback) async {
    final data = feedback.toFirestore();
    data['submittedAt'] = FieldValue.serverTimestamp();
    await _collection(feedback.adjudicatorId).add(data);
  }

  Future<void> delete(String adjudicatorId, String feedbackId) {
    return _collection(adjudicatorId).doc(feedbackId).delete();
  }
}
