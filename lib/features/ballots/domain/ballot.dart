import 'speech_scoring.dart';

/// BP: points are 3/2/1/0 for room rank 1st-4th, win = got 3 (i.e. 1st).
/// AP: points are 1/0 for win/loss, win = got 1.
/// Keeping `win` as its own field (rather than deriving it from points
/// everywhere) makes team-ranking code read naturally either way.
class TeamScoreEntry {
  const TeamScoreEntry({required this.teamId, required this.points, required this.win});

  final String teamId;
  final int points;
  final bool win;

  factory TeamScoreEntry.fromMap(Map<String, dynamic> data) {
    return TeamScoreEntry(
      teamId: data['teamId'] as String? ?? '',
      points: (data['points'] as num?)?.toInt() ?? 0,
      win: data['win'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toMap() => {'teamId': teamId, 'points': points, 'win': win};
}

/// One speech's score. speakerId references TeamSpeaker.id (see the note
/// in team.dart on why that id exists at all). teamId is denormalized
/// alongside it so standings can group by team without a second lookup.
///
/// discardedFromRanking is the "covering for an absent teammate" flag:
/// when someone gives two constructive speeches in one round, exactly one
/// of their two SpeakerScoreEntry rows gets this set to true. Both rows
/// still sum into the team's total either way - only the excluded row is
/// skipped when tallying that individual's personal speaker ranking.
class SpeakerScoreEntry {
  const SpeakerScoreEntry({
    required this.speakerId,
    required this.teamId,
    required this.speechType,
    required this.score,
    this.discardedFromRanking = false,
  });

  final String speakerId;
  final String teamId;
  final SpeechType speechType;
  final double score;
  final bool discardedFromRanking;

  factory SpeakerScoreEntry.fromMap(Map<String, dynamic> data) {
    return SpeakerScoreEntry(
      speakerId: data['speakerId'] as String? ?? '',
      teamId: data['teamId'] as String? ?? '',
      speechType: (data['speechType'] as String?) == 'reply'
          ? SpeechType.reply
          : SpeechType.substantive,
      score: (data['score'] as num?)?.toDouble() ?? 0,
      discardedFromRanking: data['discardedFromRanking'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toMap() => {
        'speakerId': speakerId,
        'teamId': teamId,
        'speechType': speechType.name,
        'score': score,
        'discardedFromRanking': discardedFromRanking,
      };
}

/// Lives at tournaments/{id}/rounds/{roundId}/debates/{debateId}/ballots/{ballotId}.
///
/// `discarded` here is a different thing from a speech's
/// discardedFromRanking above - this voids the *entire submission*
/// (e.g. the judge made an error and resubmitted), not one speech within
/// an otherwise-valid ballot.
class Ballot {
  const Ballot({
    required this.id,
    required this.debateId,
    this.motionId,
    this.confirmed = false,
    this.discarded = false,
    this.version = 1,
    this.submitterUid,
    this.submittedAt,
    required this.teamScores,
    required this.speakerScores,
  });

  final String id;
  final String debateId;
  final String? motionId;
  final bool confirmed;
  final bool discarded;
  final int version;
  final String? submitterUid;
  final DateTime? submittedAt;
  final List<TeamScoreEntry> teamScores;
  final List<SpeakerScoreEntry> speakerScores;

  factory Ballot.fromFirestore(String id, String debateId, Map<String, dynamic> data) {
    final teamScoresRaw = (data['teamScores'] as List<dynamic>?) ?? [];
    final speakerScoresRaw = (data['speakerScores'] as List<dynamic>?) ?? [];
    final submittedAt = data['submittedAt'];
    return Ballot(
      id: id,
      debateId: debateId,
      motionId: data['motionId'] as String?,
      confirmed: data['confirmed'] as bool? ?? false,
      discarded: data['discarded'] as bool? ?? false,
      version: (data['version'] as num?)?.toInt() ?? 1,
      submitterUid: data['submitterUid'] as String?,
      // Duck-typed rather than cast to Timestamp, which is what keeps this
      // file - and so the whole domain layer - free of a cloud_firestore
      // import. Same pattern the other models use, and it also tolerates a
      // value that already arrived as a DateTime instead of throwing.
      submittedAt: submittedAt is DateTime
          ? submittedAt
          : (submittedAt as dynamic)?.toDate() as DateTime?,
      teamScores:
          teamScoresRaw.map((t) => TeamScoreEntry.fromMap(t as Map<String, dynamic>)).toList(),
      speakerScores: speakerScoresRaw
          .map((s) => SpeakerScoreEntry.fromMap(s as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toFirestore() => {
        'motionId': motionId,
        'confirmed': confirmed,
        'discarded': discarded,
        'version': version,
        'submitterUid': submitterUid,
        'teamScores': teamScores.map((t) => t.toMap()).toList(),
        'speakerScores': speakerScores.map((s) => s.toMap()).toList(),
      };

  Ballot copyWith({
    bool? confirmed,
    bool? discarded,
    List<TeamScoreEntry>? teamScores,
    List<SpeakerScoreEntry>? speakerScores,
  }) {
    return Ballot(
      id: id,
      debateId: debateId,
      motionId: motionId,
      confirmed: confirmed ?? this.confirmed,
      discarded: discarded ?? this.discarded,
      version: version,
      submitterUid: submitterUid,
      submittedAt: submittedAt,
      teamScores: teamScores ?? this.teamScores,
      speakerScores: speakerScores ?? this.speakerScores,
    );
  }
}
