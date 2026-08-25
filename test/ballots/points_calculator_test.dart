import 'package:debate_tab_app/features/ballots/domain/ballot.dart';
import 'package:debate_tab_app/features/ballots/domain/points_calculator.dart';
import 'package:debate_tab_app/features/ballots/domain/speech_scoring.dart';
import 'package:debate_tab_app/features/participants/domain/team.dart';
import 'package:flutter_test/flutter_test.dart';

Team team(String id) {
  return Team(
    id: id,
    tournamentRef: 'tourn',
    reference: id.toUpperCase(),
    type: TeamType.normal,
    speakers: const [],
  );
}

/// Points only - the speaker scores don't matter to this function, so leaving
/// them out keeps each case down to the thing being asserted.
Ballot ballot(Map<String, int> pointsByTeamId, {String id = 'b'}) {
  return Ballot(
    id: id,
    debateId: 'd',
    teamScores: [
      for (final entry in pointsByTeamId.entries)
        TeamScoreEntry(teamId: entry.key, points: entry.value, win: entry.value == 3),
    ],
    speakerScores: const [],
  );
}

void main() {
  test('sums a team\'s points across every ballot', () {
    final points = computePointsFromBallots(
      [
        ballot({'t1': 3, 't2': 2}, id: 'r1'),
        ballot({'t1': 1, 't2': 0}, id: 'r2'),
        ballot({'t1': 2, 't2': 3}, id: 'r3'),
      ],
      [team('t1'), team('t2')],
    );

    expect(points['t1'], 6);
    expect(points['t2'], 5);
  });

  test('a team with no ballots is present at zero, not missing', () {
    // DrawService looks every team up by id when bracketing, so a team that
    // hasn't debated yet has to be a 0 rather than a null.
    final points = computePointsFromBallots(
      [ballot({'t1': 3})],
      [team('t1'), team('t2')],
    );

    expect(points.containsKey('t2'), isTrue);
    expect(points['t2'], 0);
  });

  test('scores for a team that is not in the list are ignored', () {
    // Deleting a team doesn't retroactively delete its ballots, so a stale
    // teamId reaching this must not add a phantom entry to the map.
    final points = computePointsFromBallots(
      [ballot({'t1': 3, 'deleted': 2})],
      [team('t1')],
    );

    expect(points.keys, ['t1']);
    expect(points['t1'], 3);
  });

  test('no ballots at all gives every team zero', () {
    final points = computePointsFromBallots([], [team('t1'), team('t2')]);
    expect(points, {'t1': 0, 't2': 0});
  });

  test('AP win/loss points add up the same way as BP ranks', () {
    final points = computePointsFromBallots(
      [
        ballot({'t1': 1, 't2': 0}, id: 'r1'),
        ballot({'t1': 1, 't2': 0}, id: 'r2'),
      ],
      [team('t1'), team('t2')],
    );

    expect(points['t1'], 2);
    expect(points['t2'], 0);
  });

  test('counts a discarded ballot if it is passed in', () {
    // Worth pinning down: this function does not filter. Excluding discarded
    // or non-prelim ballots is the caller's job (StandingsService and
    // DrawService both do it before calling), and if that ever moves in here
    // it should break this test rather than change behaviour silently.
    const discarded = Ballot(
      id: 'b1',
      debateId: 'd',
      discarded: true,
      teamScores: [TeamScoreEntry(teamId: 't1', points: 3, win: true)],
      speakerScores: [],
    );

    final points = computePointsFromBallots([discarded], [team('t1')]);
    expect(points['t1'], 3);
  });

  test('speaker scores on the ballot do not affect team points', () {
    const withSpeeches = Ballot(
      id: 'b1',
      debateId: 'd',
      teamScores: [TeamScoreEntry(teamId: 't1', points: 2, win: false)],
      speakerScores: [
        SpeakerScoreEntry(
          speakerId: 's1',
          teamId: 't1',
          speechType: SpeechType.substantive,
          score: 78,
        ),
      ],
    );

    final points = computePointsFromBallots([withSpeeches], [team('t1')]);
    expect(points['t1'], 2);
  });
}
