import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../adjudicators/application/adjudicator_providers.dart';
import '../../auth/application/auth_providers.dart';
import '../data/feedback_repository.dart';
import '../domain/adjudicator_feedback.dart';

final feedbackRepositoryProvider = Provider<FeedbackRepository>((ref) {
  return FeedbackRepository(ref.watch(firestoreProvider));
});

final feedbackForAdjudicatorProvider =
    StreamProvider.family<List<AdjudicatorFeedback>, String>((ref, adjudicatorId) {
  return ref.watch(feedbackRepositoryProvider).watchForAdjudicator(adjudicatorId);
});

/// One adjudicator's rolled-up numbers, derived from the same stream the
/// detail list uses so the two can never disagree.
final feedbackSummaryProvider =
    Provider.family<FeedbackSummary, String>((ref, adjudicatorId) {
  final feedback =
      ref.watch(feedbackForAdjudicatorProvider(adjudicatorId)).valueOrNull ?? const [];
  return FeedbackSummary.from(adjudicatorId, feedback);
});

/// Every adjudicator's summary for a tournament, in one shot.
///
/// This fans out to one read per adjudicator rather than a single query,
/// because feedback lives under each adjudicator. A collection-group query
/// would be one round trip instead of N, but it would also need its own
/// composite index and a denormalized tournamentRef filter, and would return
/// feedback for adjudicators at *other* tournaments that the current admin
/// isn't allowed to read - which fails the whole query rather than just
/// omitting rows. N reads of small subcollections is the trade worth making
/// at tournament scale (tens of adjudicators, not thousands).
final tournamentFeedbackSummariesProvider =
    FutureProvider.family<Map<String, FeedbackSummary>, String>((ref, tournamentId) async {
  final adjudicators = await ref.watch(adjudicatorListProvider(tournamentId).future);
  final repository = ref.watch(feedbackRepositoryProvider);
  final summaries = <String, FeedbackSummary>{};
  for (final adjudicator in adjudicators) {
    final feedback = await repository.fetchForAdjudicator(adjudicator.id);
    summaries[adjudicator.id] = FeedbackSummary.from(adjudicator.id, feedback);
  }
  return summaries;
});
