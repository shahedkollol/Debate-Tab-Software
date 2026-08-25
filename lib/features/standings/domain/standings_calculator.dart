import 'dart:math';

import '../../ballots/domain/ballot.dart';
import '../../participants/domain/team.dart';
import '../../tournaments/domain/tournament.dart';

class TeamStanding {
  const TeamStanding({
    required this.teamId,
    required this.points,
    required this.speakerScoreTotal,
    required this.firsts,
    required this.seconds,
    required this.speakerScoreStdDev,
    required this.rank,
  });

  final String teamId;
  final int points;
  final double speakerScoreTotal;

  /// BP only - stays 0 for AP, which doesn't rank 1st/2nd/3rd/4th within
  /// a room, just win/loss.
  final int firsts;
  final int seconds;

  /// Standard deviation of this team's per-round speaker score total,
  /// across prelim rounds. Lower is more consistent. This is the specific
  /// reading of "stdv" as the final tiebreaker - not stdev of points or
  /// margin, since those weren't specified explicitly. Flagging the
  /// assumption in case a different metric was actually meant.
  final double speakerScoreStdDev;
  final int rank;
}

class SpeakerStanding {
  const SpeakerStanding({
    required this.speakerId,
    required this.teamId,
    required this.name,
    required this.totalScore,
    required this.rank,
  });

  final String speakerId;
  final String teamId;
  final String name;
  final double totalScore;
  final int rank;
}

/// Computes standings from already-prelim-filtered ballots - filtering by
/// round stage happens one layer up (see StandingsService), same
/// separation DrawGenerator/DrawService use: this class only knows about
/// plain data, not Firestore or which specific rounds count.
class StandingsCalculator {
  const StandingsCalculator();

  List<TeamStanding> computeTeamStandings({
    required List<Team> teams,
    required List<Ballot> prelimBallots,
    required TournamentFormat format,
  }) {
    final points = <String, int>{};
    final firsts = <String, int>{};
    final seconds = <String, int>{};
    final perRoundSpeakerTotals = <String, List<double>>{};

    for (final team in teams) {
      points[team.id] = 0;
      firsts[team.id] = 0;
      seconds[team.id] = 0;
      perRoundSpeakerTotals[team.id] = [];
    }

    for (final ballot in prelimBallots) {
      final speakerTotalsThisBallot = <String, double>{};
      for (final entry in ballot.speakerScores) {
        speakerTotalsThisBallot[entry.teamId] =
            (speakerTotalsThisBallot[entry.teamId] ?? 0) + entry.score;
      }

      for (final teamScore in ballot.teamScores) {
        if (!points.containsKey(teamScore.teamId)) continue;
        points[teamScore.teamId] = points[teamScore.teamId]! + teamScore.points;
        if (format == TournamentFormat.bp) {
          if (teamScore.points == 3) firsts[teamScore.teamId] = firsts[teamScore.teamId]! + 1;
          if (teamScore.points == 2) seconds[teamScore.teamId] = seconds[teamScore.teamId]! + 1;
        }
        perRoundSpeakerTotals[teamScore.teamId]!
            .add(speakerTotalsThisBallot[teamScore.teamId] ?? 0);
      }
    }

    final standings = [
      for (final team in teams)
        TeamStanding(
          teamId: team.id,
          points: points[team.id]!,
          speakerScoreTotal: perRoundSpeakerTotals[team.id]!.fold(0.0, (a, b) => a + b),
          firsts: firsts[team.id]!,
          seconds: seconds[team.id]!,
          speakerScoreStdDev: _stdDev(perRoundSpeakerTotals[team.id]!),
          rank: 0,
        ),
    ];

    standings.sort((a, b) {
      var cmp = b.points.compareTo(a.points);
      if (cmp != 0) return cmp;
      cmp = b.speakerScoreTotal.compareTo(a.speakerScoreTotal);
      if (cmp != 0) return cmp;
      if (format == TournamentFormat.bp) {
        cmp = b.firsts.compareTo(a.firsts);
        if (cmp != 0) return cmp;
        cmp = b.seconds.compareTo(a.seconds);
        if (cmp != 0) return cmp;
      }
      return a.speakerScoreStdDev.compareTo(b.speakerScoreStdDev);
    });

    return _assignCompetitionRanks<TeamStanding>(
      standings,
      isTiedWithPrevious: (a, b) =>
          a.points == b.points &&
          a.speakerScoreTotal == b.speakerScoreTotal &&
          a.firsts == b.firsts &&
          a.seconds == b.seconds &&
          a.speakerScoreStdDev == b.speakerScoreStdDev,
      withRank: (s, rank) => TeamStanding(
        teamId: s.teamId,
        points: s.points,
        speakerScoreTotal: s.speakerScoreTotal,
        firsts: s.firsts,
        seconds: s.seconds,
        speakerScoreStdDev: s.speakerScoreStdDev,
        rank: rank,
      ),
      rankOf: (s) => s.rank,
    );
  }

  /// "Overall number of a speaker in all rounds" = sum of their score
  /// across every prelim ballot, excluding any entry marked
  /// discardedFromRanking (the covering-for-an-absent-teammate case).
  /// Competition ranking: a tie for 1st means both get rank 1, and the
  /// next speaker is rank 3, not 2.
  List<SpeakerStanding> computeSpeakerStandings({
    required List<Team> teams,
    required List<Ballot> prelimBallots,
  }) {
    final nameById = <String, String>{};
    final teamIdBySpeakerId = <String, String>{};
    for (final team in teams) {
      for (final speaker in team.speakers) {
        nameById[speaker.id] = speaker.name;
        teamIdBySpeakerId[speaker.id] = team.id;
      }
    }

    final totals = <String, double>{};
    for (final ballot in prelimBallots) {
      for (final entry in ballot.speakerScores) {
        if (entry.discardedFromRanking) continue;
        if (!nameById.containsKey(entry.speakerId)) continue;
        totals[entry.speakerId] = (totals[entry.speakerId] ?? 0) + entry.score;
      }
    }

    final standings = [
      for (final entry in totals.entries)
        SpeakerStanding(
          speakerId: entry.key,
          teamId: teamIdBySpeakerId[entry.key]!,
          name: nameById[entry.key]!,
          totalScore: entry.value,
          rank: 0,
        ),
    ]..sort((a, b) => b.totalScore.compareTo(a.totalScore));

    return _assignCompetitionRanks<SpeakerStanding>(
      standings,
      isTiedWithPrevious: (a, b) => a.totalScore == b.totalScore,
      withRank: (s, rank) => SpeakerStanding(
        speakerId: s.speakerId,
        teamId: s.teamId,
        name: s.name,
        totalScore: s.totalScore,
        rank: rank,
      ),
      rankOf: (s) => s.rank,
    );
  }

  List<T> _assignCompetitionRanks<T>(
    List<T> sorted, {
    required bool Function(T a, T b) isTiedWithPrevious,
    required T Function(T item, int rank) withRank,
    required int Function(T item) rankOf,
  }) {
    final result = <T>[];
    for (var i = 0; i < sorted.length; i++) {
      final rank = (i > 0 && isTiedWithPrevious(sorted[i], sorted[i - 1]))
          ? rankOf(result[i - 1])
          : i + 1;
      result.add(withRank(sorted[i], rank));
    }
    return result;
  }

  double _stdDev(List<double> values) {
    if (values.length < 2) return 0;
    final mean = values.reduce((a, b) => a + b) / values.length;
    final variance =
        values.map((v) => (v - mean) * (v - mean)).reduce((a, b) => a + b) / values.length;
    return sqrt(variance);
  }
}
