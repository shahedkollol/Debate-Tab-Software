/// A frozen copy of the standings table, published by an admin for the public
/// site to read.
///
/// This exists because a signed-out visitor cannot compute standings. Deriving
/// them requires every confirmed ballot, and firestore.rules only lets a
/// signed-in user read ballots - which is deliberate, since ballots contain
/// individual speaker scores for rounds that may still be unreleased. The
/// alternative to a snapshot would be opening ballots to the world or adding a
/// Cloud Function; publishing a table an admin explicitly approved is both
/// safer and closer to how tab teams actually work.
///
/// Everything is denormalized (team names, speaker names, not just ids) on
/// purpose. It makes the whole tab one document read, and it means a team
/// renamed after publication doesn't silently rewrite a table that was already
/// announced.
class PublicStandingsRelease {
  const PublicStandingsRelease({
    required this.teams,
    required this.speakers,
    this.includedRoundNames = const [],
    this.publishedAt,
  });

  /// Fixed document id: there is only ever one current standings release per
  /// tournament, and overwriting it in place is what makes republishing
  /// idempotent.
  static const documentId = 'standings';

  final List<PublicTeamRow> teams;
  final List<PublicSpeakerRow> speakers;

  /// Which rounds fed this table, in order - so the public page can say
  /// "after Round 4" instead of leaving visitors to guess how current it is.
  final List<String> includedRoundNames;

  final DateTime? publishedAt;

  bool get isEmpty => teams.isEmpty && speakers.isEmpty;

  factory PublicStandingsRelease.fromFirestore(Map<String, dynamic> data) {
    final timestamp = data['publishedAt'];
    return PublicStandingsRelease(
      teams: [
        for (final row in (data['teams'] as List? ?? []))
          PublicTeamRow.fromMap(Map<String, dynamic>.from(row as Map)),
      ],
      speakers: [
        for (final row in (data['speakers'] as List? ?? []))
          PublicSpeakerRow.fromMap(Map<String, dynamic>.from(row as Map)),
      ],
      includedRoundNames: List<String>.from(data['includedRoundNames'] as List? ?? []),
      publishedAt:
          timestamp is DateTime ? timestamp : (timestamp as dynamic)?.toDate() as DateTime?,
    );
  }

  Map<String, dynamic> toFirestore() => {
        'teams': [for (final row in teams) row.toMap()],
        'speakers': [for (final row in speakers) row.toMap()],
        'includedRoundNames': includedRoundNames,
      };
}

class PublicTeamRow {
  const PublicTeamRow({
    required this.rank,
    required this.teamName,
    required this.points,
    required this.speakerScoreTotal,
  });

  final int rank;
  final String teamName;
  final int points;
  final double speakerScoreTotal;

  factory PublicTeamRow.fromMap(Map<String, dynamic> data) => PublicTeamRow(
        rank: (data['rank'] as num?)?.toInt() ?? 0,
        teamName: data['teamName'] as String? ?? '',
        points: (data['points'] as num?)?.toInt() ?? 0,
        speakerScoreTotal: (data['speakerScoreTotal'] as num?)?.toDouble() ?? 0,
      );

  Map<String, dynamic> toMap() => {
        'rank': rank,
        'teamName': teamName,
        'points': points,
        'speakerScoreTotal': speakerScoreTotal,
      };
}

class PublicSpeakerRow {
  const PublicSpeakerRow({
    required this.rank,
    required this.name,
    required this.teamName,
    required this.totalScore,
  });

  final int rank;
  final String name;
  final String teamName;
  final double totalScore;

  factory PublicSpeakerRow.fromMap(Map<String, dynamic> data) => PublicSpeakerRow(
        rank: (data['rank'] as num?)?.toInt() ?? 0,
        name: data['name'] as String? ?? '',
        teamName: data['teamName'] as String? ?? '',
        totalScore: (data['totalScore'] as num?)?.toDouble() ?? 0,
      );

  Map<String, dynamic> toMap() => {
        'rank': rank,
        'name': name,
        'teamName': teamName,
        'totalScore': totalScore,
      };
}
