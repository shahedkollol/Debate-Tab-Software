import 'package:debate_tab_app/features/ballots/domain/ballot.dart';
import 'package:debate_tab_app/features/ballots/domain/speech_scoring.dart';
import 'package:debate_tab_app/features/participants/domain/team.dart';
import 'package:debate_tab_app/features/standings/domain/standings_calculator.dart';
import 'package:debate_tab_app/features/tournaments/domain/tournament.dart';
import 'package:flutter_test/flutter_test.dart';

Team team(String id, {List<TeamSpeaker> speakers = const []}) {
  return Team(
    id: id,
    tournamentRef: 'tourn',
    reference: id.toUpperCase(),
    type: TeamType.normal,
    speakers: speakers,
  );
}

TeamSpeaker speaker(String id, String name) => TeamSpeaker(id: id, name: name);

/// One round's ballot. `points` is teamId -> room points; `speaks` is
/// teamId -> that team's speaker total for the round, modelled as a single
/// substantive speech since the calculator only ever sums per team.
///
/// Kept as one speech per team rather than three because the per-speech
/// breakdown is only meaningful to computeSpeakerStandings, which the
/// speaker tests below build explicitly.
Ballot ballot({
  required String id,
  required Map<String, int> points,
  Map<String, double> speaks = const {},
  List<SpeakerScoreEntry> speeches = const [],
}) {
  return Ballot(
    id: id,
    debateId: 'd_$id',
    teamScores: [
      for (final entry in points.entries)
        TeamScoreEntry(teamId: entry.key, points: entry.value, win: entry.value == 3),
    ],
    speakerScores: [
      ...speeches,
      for (final entry in speaks.entries)
        SpeakerScoreEntry(
          speakerId: '${entry.key}_only',
          teamId: entry.key,
          speechType: SpeechType.substantive,
          score: entry.value,
        ),
    ],
  );
}

SpeakerScoreEntry speech(
  String speakerId,
  String teamId,
  double score, {
  bool discarded = false,
  SpeechType type = SpeechType.substantive,
}) {
  return SpeakerScoreEntry(
    speakerId: speakerId,
    teamId: teamId,
    speechType: type,
    score: score,
    discardedFromRanking: discarded,
  );
}

void main() {
  const calculator = StandingsCalculator();

  group('team standings', () {
    test('ranks by points, highest first', () {
      final standings = calculator.computeTeamStandings(
        teams: [team('t1'), team('t2'), team('t3')],
        prelimBallots: [
          ballot(id: 'r1', points: {'t1': 3, 't2': 2, 't3': 1}),
          ballot(id: 'r2', points: {'t1': 3, 't2': 2, 't3': 0}),
        ],
        format: TournamentFormat.bp,
      );

      expect(standings.map((s) => s.teamId), ['t1', 't2', 't3']);
      expect(standings.map((s) => s.points), [6, 4, 1]);
      expect(standings.map((s) => s.rank), [1, 2, 3]);
    });

    test('a team with no ballots still appears, on zero', () {
      final standings = calculator.computeTeamStandings(
        teams: [team('t1'), team('t2')],
        prelimBallots: [ballot(id: 'r1', points: {'t1': 3})],
        format: TournamentFormat.bp,
      );

      expect(standings.map((s) => s.teamId), ['t1', 't2']);
      expect(standings.last.points, 0);
      expect(standings.last.speakerScoreTotal, 0);
    });

    test('speaker score total breaks a tie on points', () {
      final standings = calculator.computeTeamStandings(
        teams: [team('t1'), team('t2')],
        prelimBallots: [
          ballot(id: 'r1', points: {'t1': 2, 't2': 2}, speaks: {'t1': 150, 't2': 160}),
        ],
        format: TournamentFormat.bp,
      );

      expect(standings.first.teamId, 't2');
      expect(standings.first.speakerScoreTotal, 160);
      expect(standings.map((s) => s.rank), [1, 2]);
    });

    test('firsts, then seconds, break a tie on points and speaks in BP', () {
      // Both end on 4 points and 300 speaks. t1 got there as 3+1 (one first),
      // t2 as 2+2 (no firsts, two seconds) - so t1 wins on firsts.
      final standings = calculator.computeTeamStandings(
        teams: [team('t1'), team('t2')],
        prelimBallots: [
          ballot(id: 'r1', points: {'t1': 3, 't2': 2}, speaks: {'t1': 150, 't2': 150}),
          ballot(id: 'r2', points: {'t1': 1, 't2': 2}, speaks: {'t1': 150, 't2': 150}),
        ],
        format: TournamentFormat.bp,
      );

      expect(standings.first.teamId, 't1');
      expect(standings.first.firsts, 1);
      expect(standings.first.seconds, 0);
      expect(standings.last.firsts, 0);
      expect(standings.last.seconds, 2);
    });

    test('AP never counts firsts or seconds', () {
      // 3 and 2 aren't AP point values at all, but if a BP-shaped ballot ever
      // reaches an AP tournament the format flag - not the numbers - has to
      // decide, otherwise the tiebreak silently changes.
      final standings = calculator.computeTeamStandings(
        teams: [team('t1'), team('t2')],
        prelimBallots: [
          ballot(id: 'r1', points: {'t1': 3, 't2': 2}),
        ],
        format: TournamentFormat.ap,
      );

      expect(standings.every((s) => s.firsts == 0), isTrue);
      expect(standings.every((s) => s.seconds == 0), isTrue);
    });

    test('consistency (lower stdev of per-round speaks) is the last tiebreak', () {
      // Identical on points (6), speaks (300), firsts (2) and seconds (0).
      // t1 scored 150/150, t2 scored 100/200 - so t1 is the more consistent
      // team and takes it.
      final standings = calculator.computeTeamStandings(
        teams: [team('t1'), team('t2')],
        prelimBallots: [
          ballot(id: 'r1', points: {'t1': 3, 't2': 3}, speaks: {'t1': 150, 't2': 100}),
          ballot(id: 'r2', points: {'t1': 3, 't2': 3}, speaks: {'t1': 150, 't2': 200}),
        ],
        format: TournamentFormat.bp,
      );

      expect(standings.first.teamId, 't1');
      expect(standings.first.speakerScoreStdDev, 0);
      expect(standings.last.speakerScoreStdDev, 50);
      expect(standings.map((s) => s.rank), [1, 2]);
    });

    test('stdev of a single round is zero, not undefined', () {
      final standings = calculator.computeTeamStandings(
        teams: [team('t1')],
        prelimBallots: [ballot(id: 'r1', points: {'t1': 3}, speaks: {'t1': 150})],
        format: TournamentFormat.bp,
      );
      expect(standings.single.speakerScoreStdDev, 0);
    });

    test('teams level on every tiebreak share a rank and the next one skips', () {
      // Competition ranking: two teams tied for 1st means the third team is
      // 3rd, not 2nd.
      final standings = calculator.computeTeamStandings(
        teams: [team('t1'), team('t2'), team('t3')],
        prelimBallots: [
          ballot(
            id: 'r1',
            points: {'t1': 3, 't2': 3, 't3': 1},
            speaks: {'t1': 150, 't2': 150, 't3': 140},
          ),
        ],
        format: TournamentFormat.bp,
      );

      expect(standings.map((s) => s.points), [3, 3, 1]);
      expect(standings.map((s) => s.rank), [1, 1, 3]);
    });

    test('scores for a team that no longer exists are ignored', () {
      final standings = calculator.computeTeamStandings(
        teams: [team('t1')],
        prelimBallots: [
          ballot(id: 'r1', points: {'t1': 3, 'deleted': 2}, speaks: {'deleted': 999}),
        ],
        format: TournamentFormat.bp,
      );

      expect(standings, hasLength(1));
      expect(standings.single.teamId, 't1');
    });

    test('no ballots yet gives everyone rank order without crashing', () {
      final standings = calculator.computeTeamStandings(
        teams: [team('t1'), team('t2')],
        prelimBallots: const [],
        format: TournamentFormat.bp,
      );
      expect(standings, hasLength(2));
      expect(standings.every((s) => s.points == 0), isTrue);
      // All level, so all share rank 1.
      expect(standings.map((s) => s.rank), [1, 1]);
    });
  });

  group('speaker standings', () {
    final teams = [
      team('t1', speakers: [speaker('s1', 'Ada'), speaker('s2', 'Alan')]),
      team('t2', speakers: [speaker('s3', 'Grace')]),
    ];

    test('sums each speaker across rounds and ranks them', () {
      final standings = calculator.computeSpeakerStandings(
        teams: teams,
        prelimBallots: [
          ballot(
            id: 'r1',
            points: {'t1': 3},
            speeches: [speech('s1', 't1', 78), speech('s2', 't1', 75), speech('s3', 't2', 76)],
          ),
          ballot(
            id: 'r2',
            points: {'t1': 3},
            speeches: [speech('s1', 't1', 79), speech('s2', 't1', 74), speech('s3', 't2', 77)],
          ),
        ],
      );

      expect(standings.map((s) => s.name), ['Ada', 'Grace', 'Alan']);
      expect(standings.map((s) => s.totalScore), [157, 153, 149]);
      expect(standings.map((s) => s.rank), [1, 2, 3]);
      expect(standings.first.teamId, 't1');
    });

    test('a speech marked discardedFromRanking is left out of the total', () {
      // The covering-for-an-absent-teammate case: the score still counts for
      // the team, but the individual doesn't get credit twice.
      final standings = calculator.computeSpeakerStandings(
        teams: teams,
        prelimBallots: [
          ballot(
            id: 'r1',
            points: {'t1': 3},
            speeches: [
              speech('s1', 't1', 78),
              speech('s1', 't1', 75, discarded: true),
            ],
          ),
        ],
      );

      expect(standings.single.totalScore, 78);
    });

    test('the discarded speech still counts toward the team total', () {
      // Same ballot as above, read through team standings instead: 78 + 75.
      final standings = calculator.computeTeamStandings(
        teams: teams,
        prelimBallots: [
          ballot(
            id: 'r1',
            points: {'t1': 3},
            speeches: [
              speech('s1', 't1', 78),
              speech('s1', 't1', 75, discarded: true),
            ],
          ),
        ],
        format: TournamentFormat.bp,
      );

      expect(standings.firstWhere((s) => s.teamId == 't1').speakerScoreTotal, 153);
    });

    test('reply speeches count toward the total like any other speech', () {
      final standings = calculator.computeSpeakerStandings(
        teams: teams,
        prelimBallots: [
          ballot(
            id: 'r1',
            points: {'t1': 3},
            speeches: [
              speech('s1', 't1', 78),
              speech('s1', 't1', 38, type: SpeechType.reply),
            ],
          ),
        ],
      );

      expect(standings.single.totalScore, 116);
    });

    test('a speaker who has not spoken is absent rather than listed on zero', () {
      // Unlike team standings, a zero row here would read as "scored nothing"
      // when the truth is "hasn't spoken yet" - so they're simply not ranked.
      final standings = calculator.computeSpeakerStandings(
        teams: teams,
        prelimBallots: [
          ballot(id: 'r1', points: {'t1': 3}, speeches: [speech('s1', 't1', 78)]),
        ],
      );

      expect(standings.map((s) => s.speakerId), ['s1']);
    });

    test('a score for an unknown speaker id is ignored', () {
      final standings = calculator.computeSpeakerStandings(
        teams: teams,
        prelimBallots: [
          ballot(
            id: 'r1',
            points: {'t1': 3},
            speeches: [speech('s1', 't1', 78), speech('ghost', 't1', 90)],
          ),
        ],
      );

      expect(standings.map((s) => s.speakerId), ['s1']);
    });

    test('speakers level on score share a rank and the next one skips', () {
      final standings = calculator.computeSpeakerStandings(
        teams: teams,
        prelimBallots: [
          ballot(
            id: 'r1',
            points: {'t1': 3},
            speeches: [
              speech('s1', 't1', 78),
              speech('s2', 't1', 78),
              speech('s3', 't2', 70),
            ],
          ),
        ],
      );

      expect(standings.map((s) => s.totalScore), [78, 78, 70]);
      expect(standings.map((s) => s.rank), [1, 1, 3]);
    });
  });
}
