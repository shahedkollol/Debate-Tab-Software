import 'package:debate_tab_app/features/feedback/domain/adjudicator_feedback.dart';
import 'package:flutter_test/flutter_test.dart';

AdjudicatorFeedback feedback({
  String id = 'f1',
  required int score,
  String comments = '',
  FeedbackSource source = FeedbackSource.adjudicator,
}) {
  return AdjudicatorFeedback(
    id: id,
    adjudicatorId: 'a1',
    tournamentRef: 'tourn',
    roundId: 'r1',
    debateId: 'd1',
    source: source,
    score: score,
    comments: comments,
  );
}

void main() {
  group('FeedbackSummary.from', () {
    test('no feedback means no average, not an average of zero', () {
      final summary = FeedbackSummary.from('a1', const []);
      expect(summary.count, 0);
      expect(summary.averageScore, isNull);
      expect(summary.hasFeedback, isFalse);
      expect(summary.commentCount, 0);
    });

    test('averages the scores', () {
      final summary = FeedbackSummary.from('a1', [
        feedback(id: 'f1', score: 5),
        feedback(id: 'f2', score: 4),
        feedback(id: 'f3', score: 3),
      ]);
      expect(summary.count, 3);
      expect(summary.averageScore, closeTo(4.0, 1e-9));
      expect(summary.hasFeedback, isTrue);
    });

    test('a fractional average is not rounded away', () {
      final summary = FeedbackSummary.from('a1', [
        feedback(id: 'f1', score: 5),
        feedback(id: 'f2', score: 2),
        feedback(id: 'f3', score: 2),
      ]);
      // 3.0 exactly would hide the difference between this judge and a
      // straight-3 judge; 2.999... would be wrong. It's 3.
      expect(summary.averageScore, closeTo(3.0, 1e-9));

      final other = FeedbackSummary.from('a1', [
        feedback(id: 'f1', score: 4),
        feedback(id: 'f2', score: 3),
      ]);
      expect(other.averageScore, closeTo(3.5, 1e-9));
    });

    test('counts only submissions that actually said something', () {
      final summary = FeedbackSummary.from('a1', [
        feedback(id: 'f1', score: 4, comments: 'Clear and decisive.'),
        feedback(id: 'f2', score: 3, comments: ''),
        // Whitespace is not a comment - a tab team reading "2 comments" and
        // finding one blank card would rightly not trust the number.
        feedback(id: 'f3', score: 3, comments: '   \n  '),
      ]);
      expect(summary.count, 3);
      expect(summary.commentCount, 1);
    });

    test('carries the adjudicator id through', () {
      expect(FeedbackSummary.from('a7', const []).adjudicatorId, 'a7');
    });
  });

  group('hasComments', () {
    test('is false for empty and whitespace-only comments', () {
      expect(feedback(score: 3).hasComments, isFalse);
      expect(feedback(score: 3, comments: '  ').hasComments, isFalse);
      expect(feedback(score: 3, comments: '\n\t').hasComments, isFalse);
    });

    test('is true once there is real text', () {
      expect(feedback(score: 3, comments: 'ok').hasComments, isTrue);
    });
  });

  group('FeedbackSource', () {
    test('round-trips through its stored name', () {
      for (final source in FeedbackSource.values) {
        expect(FeedbackSource.fromName(source.name), source);
      }
    });

    test('an unknown or missing name falls back to adjudicator', () {
      expect(FeedbackSource.fromName(null), FeedbackSource.adjudicator);
      expect(FeedbackSource.fromName('chair'), FeedbackSource.adjudicator);
      expect(FeedbackSource.fromName(''), FeedbackSource.adjudicator);
    });

    test('every value has a label', () {
      for (final source in FeedbackSource.values) {
        expect(source.label, isNotEmpty);
      }
    });
  });

  group('serialization', () {
    test('survives a round trip, minus the server-stamped timestamp', () {
      const original = AdjudicatorFeedback(
        id: 'f1',
        adjudicatorId: 'a1',
        tournamentRef: 'tourn',
        roundId: 'r3',
        debateId: 'd9',
        source: FeedbackSource.team,
        sourceTeamId: 't4',
        score: 2,
        comments: 'Took too long to give an oral.',
        confidential: true,
        submitterAdjudicatorId: 'a2',
        submitterToken: 'tok',
      );

      final restored = AdjudicatorFeedback.fromFirestore(
        'f1',
        'a1',
        original.toFirestore(),
      );

      expect(restored.roundId, 'r3');
      expect(restored.debateId, 'd9');
      expect(restored.source, FeedbackSource.team);
      expect(restored.sourceTeamId, 't4');
      expect(restored.sourceAdjudicatorId, isNull);
      expect(restored.score, 2);
      expect(restored.comments, 'Took too long to give an oral.');
      expect(restored.confidential, isTrue);
      expect(restored.submitterAdjudicatorId, 'a2');
      expect(restored.submitterToken, 'tok');
      // toFirestore deliberately omits submittedAt - the repository stamps it
      // with a server timestamp instead of trusting the client clock.
      expect(original.toFirestore().containsKey('submittedAt'), isFalse);
      expect(restored.submittedAt, isNull);
    });

    test('a pending write with a null server timestamp reads back cleanly', () {
      final restored = AdjudicatorFeedback.fromFirestore('f1', 'a1', const {
        'tournamentRef': 'tourn',
        'roundId': 'r1',
        'debateId': 'd1',
        'source': 'adjudicator',
        'score': 4,
        'submittedAt': null,
      });
      expect(restored.submittedAt, isNull);
      expect(restored.score, 4);
    });

    test('a malformed document degrades instead of throwing', () {
      final restored = AdjudicatorFeedback.fromFirestore('f1', 'a1', const {});
      expect(restored.tournamentRef, '');
      expect(restored.score, AdjudicatorFeedback.minScore);
      expect(restored.confidential, isFalse);
      expect(restored.source, FeedbackSource.adjudicator);
    });

    test('a score stored as a double is rounded to the 1-5 scale', () {
      final restored = AdjudicatorFeedback.fromFirestore('f1', 'a1', const {'score': 3.6});
      expect(restored.score, 4);
    });
  });

  test('the score scale is 1-5', () {
    expect(AdjudicatorFeedback.minScore, 1);
    expect(AdjudicatorFeedback.maxScore, 5);
  });
}
