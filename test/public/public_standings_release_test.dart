import 'package:debate_tab_app/features/public/domain/public_standings_release.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const release = PublicStandingsRelease(
    teams: [
      PublicTeamRow(rank: 1, teamName: 'Oxford A', points: 9, speakerScoreTotal: 604.5),
      PublicTeamRow(rank: 2, teamName: 'Durham B', points: 7, speakerScoreTotal: 598.0),
    ],
    speakers: [
      PublicSpeakerRow(rank: 1, name: 'Ada', teamName: 'Oxford A', totalScore: 305.5),
    ],
    includedRoundNames: ['Round 1', 'Round 2', 'Round 3'],
  );

  test('isEmpty distinguishes "never published" from "published and empty"', () {
    const blank = PublicStandingsRelease(teams: [], speakers: []);
    expect(blank.isEmpty, isTrue);
    expect(release.isEmpty, isFalse);

    // Speakers alone still count as published - a tournament could in
    // principle publish one table and not the other.
    const speakersOnly = PublicStandingsRelease(
      teams: [],
      speakers: [PublicSpeakerRow(rank: 1, name: 'Ada', teamName: 'X', totalScore: 1)],
    );
    expect(speakersOnly.isEmpty, isFalse);
  });

  test('survives a Firestore round trip with names intact', () {
    final restored = PublicStandingsRelease.fromFirestore(release.toFirestore());

    expect(restored.teams, hasLength(2));
    expect(restored.teams.first.teamName, 'Oxford A');
    expect(restored.teams.first.points, 9);
    expect(restored.teams.first.speakerScoreTotal, 604.5);
    expect(restored.teams.last.rank, 2);

    expect(restored.speakers.single.name, 'Ada');
    // Names, not ids: the snapshot has to stand on its own for a reader with
    // no access to the teams collection.
    expect(restored.speakers.single.teamName, 'Oxford A');
    expect(restored.speakers.single.totalScore, 305.5);

    expect(restored.includedRoundNames, ['Round 1', 'Round 2', 'Round 3']);
  });

  test('publishedAt is written by the server, not by toFirestore', () {
    expect(release.toFirestore().containsKey('publishedAt'), isFalse);
    expect(PublicStandingsRelease.fromFirestore(release.toFirestore()).publishedAt, isNull);
  });

  test('a pending write with a null timestamp reads back cleanly', () {
    final restored = PublicStandingsRelease.fromFirestore(const {
      'teams': [],
      'speakers': [],
      'publishedAt': null,
    });
    expect(restored.publishedAt, isNull);
    expect(restored.isEmpty, isTrue);
  });

  test('an empty document reads as an empty release rather than throwing', () {
    final restored = PublicStandingsRelease.fromFirestore(const {});
    expect(restored.isEmpty, isTrue);
    expect(restored.includedRoundNames, isEmpty);
  });

  test('integer scores stored by the console still read as doubles', () {
    final restored = PublicStandingsRelease.fromFirestore(const {
      'teams': [
        {'rank': 1, 'teamName': 'Oxford A', 'points': 9, 'speakerScoreTotal': 604},
      ],
      'speakers': [
        {'rank': 1, 'name': 'Ada', 'teamName': 'Oxford A', 'totalScore': 305},
      ],
    });
    expect(restored.teams.single.speakerScoreTotal, 604.0);
    expect(restored.speakers.single.totalScore, 305.0);
  });

  test('a row missing every field degrades to zeroes and empty strings', () {
    final restored = PublicStandingsRelease.fromFirestore(const {
      'teams': [<String, dynamic>{}],
      'speakers': [<String, dynamic>{}],
    });
    expect(restored.teams.single.rank, 0);
    expect(restored.teams.single.teamName, '');
    expect(restored.speakers.single.name, '');
  });

  test('documentId is fixed so republishing overwrites in place', () {
    expect(PublicStandingsRelease.documentId, 'standings');
  });
}
