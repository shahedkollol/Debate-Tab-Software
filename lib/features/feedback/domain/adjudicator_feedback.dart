/// Who submitted a piece of feedback. Kept as an enum rather than inferred
/// from which id field is set, so a reader of the stored document can tell
/// the two apart without reasoning about nulls.
enum FeedbackSource {
  /// Another adjudicator in the same room - usually a chair on a panellist,
  /// or a panellist on their chair.
  adjudicator,

  /// One of the teams that debated in the room.
  team;

  String get label => switch (this) {
        FeedbackSource.adjudicator => 'Adjudicator',
        FeedbackSource.team => 'Team',
      };

  static FeedbackSource fromName(String? name) {
    return FeedbackSource.values.firstWhere(
      (s) => s.name == name,
      orElse: () => FeedbackSource.adjudicator,
    );
  }
}

/// One feedback submission about one adjudicator, for one debate.
///
/// Stored at `adjudicators/{adjudicatorId}/feedback/{feedbackId}` - under the
/// adjudicator being *rated*, not the person rating them. That's what makes
/// "show me everything said about this judge" a single subcollection read,
/// which is the query the tab team actually runs. The cost is that "show me
/// everything I submitted" needs a collection-group query; nothing in the app
/// asks for that.
///
/// [submitterAdjudicatorId] and [submitterToken] are the same pair the ballot
/// documents carry, and exist for the same reason: they let firestore.rules
/// authorize a create from the session-less /judge/{id}/{token} flow by
/// cross-checking the token against the real adjudicator record. The token is
/// written into the document because a Firestore rule can only inspect the
/// request payload and the database - it has no other way to see it.
class AdjudicatorFeedback {
  const AdjudicatorFeedback({
    required this.id,
    required this.adjudicatorId,
    required this.tournamentRef,
    required this.roundId,
    required this.debateId,
    required this.source,
    required this.score,
    this.comments = '',
    this.sourceAdjudicatorId,
    this.sourceTeamId,
    this.confidential = false,
    this.submitterAdjudicatorId,
    this.submitterToken,
    this.submittedAt,
  });

  final String id;

  /// The adjudicator being rated.
  final String adjudicatorId;
  final String tournamentRef;
  final String roundId;
  final String debateId;

  final FeedbackSource source;

  /// Set when [source] is [FeedbackSource.adjudicator].
  final String? sourceAdjudicatorId;

  /// Set when [source] is [FeedbackSource.team].
  final String? sourceTeamId;

  /// 1-5, matching what tab teams are used to. Deliberately not the same
  /// scale as Adjudicator.testScore and deliberately never written back to
  /// it: test scores are the tab team's judgement, feedback is evidence they
  /// weigh by hand.
  final int score;

  final String comments;

  /// "Don't show this to the adjudicator." Nothing in the app shows feedback
  /// to adjudicators at all yet, so today this is a note to the tab team -
  /// but it's recorded now so that when a judge-facing view is added, the
  /// flag is already on the historical data rather than assumed absent.
  final bool confidential;

  final String? submitterAdjudicatorId;
  final String? submitterToken;
  final DateTime? submittedAt;

  static const int minScore = 1;
  static const int maxScore = 5;

  bool get hasComments => comments.trim().isNotEmpty;

  factory AdjudicatorFeedback.fromFirestore(
    String id,
    String adjudicatorId,
    Map<String, dynamic> data,
  ) {
    final timestamp = data['submittedAt'];
    return AdjudicatorFeedback(
      id: id,
      adjudicatorId: adjudicatorId,
      tournamentRef: data['tournamentRef'] as String? ?? '',
      roundId: data['roundId'] as String? ?? '',
      debateId: data['debateId'] as String? ?? '',
      source: FeedbackSource.fromName(data['source'] as String?),
      sourceAdjudicatorId: data['sourceAdjudicatorId'] as String?,
      sourceTeamId: data['sourceTeamId'] as String?,
      score: (data['score'] as num?)?.round() ?? minScore,
      comments: data['comments'] as String? ?? '',
      confidential: data['confidential'] as bool? ?? false,
      submitterAdjudicatorId: data['submitterAdjudicatorId'] as String?,
      submitterToken: data['submitterToken'] as String?,
      // Read defensively: this is a server timestamp, so a document read back
      // from the local cache immediately after a write has null here until
      // the server round-trip lands.
      submittedAt: timestamp is DateTime
          ? timestamp
          : (timestamp as dynamic)?.toDate() as DateTime?,
    );
  }

  Map<String, dynamic> toFirestore() => {
        'tournamentRef': tournamentRef,
        'roundId': roundId,
        'debateId': debateId,
        'source': source.name,
        'sourceAdjudicatorId': sourceAdjudicatorId,
        'sourceTeamId': sourceTeamId,
        'score': score,
        'comments': comments,
        'confidential': confidential,
        'submitterAdjudicatorId': submitterAdjudicatorId,
        'submitterToken': submitterToken,
      };
}

/// Rolled-up feedback for one adjudicator, computed client-side from their
/// feedback subcollection. Not stored: it would go stale the moment a new
/// submission lands, and the subcollection is small enough that averaging it
/// on read is cheaper than keeping a counter correct.
class FeedbackSummary {
  const FeedbackSummary({
    required this.adjudicatorId,
    required this.count,
    required this.averageScore,
    required this.commentCount,
  });

  final String adjudicatorId;
  final int count;

  /// Null when [count] is zero - an adjudicator with no feedback has no
  /// average, which is a different statement from "averages zero".
  final double? averageScore;
  final int commentCount;

  bool get hasFeedback => count > 0;

  factory FeedbackSummary.from(String adjudicatorId, List<AdjudicatorFeedback> feedback) {
    if (feedback.isEmpty) {
      return FeedbackSummary(
        adjudicatorId: adjudicatorId,
        count: 0,
        averageScore: null,
        commentCount: 0,
      );
    }
    final total = feedback.fold<int>(0, (sum, f) => sum + f.score);
    return FeedbackSummary(
      adjudicatorId: adjudicatorId,
      count: feedback.length,
      averageScore: total / feedback.length,
      commentCount: feedback.where((f) => f.hasComments).length,
    );
  }
}
