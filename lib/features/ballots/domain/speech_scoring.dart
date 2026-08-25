import '../../tournaments/domain/tournament.dart';

/// Reply speeches only exist in AP for this app - confirmed explicitly:
/// BP ballots never show a reply row at all.
enum SpeechType { substantive, reply }

class ScoreRange {
  const ScoreRange(this.min, this.max);

  final double min;
  final double max;

  bool contains(double score) => score >= min && score <= max;

  String get label => '${min.toStringAsFixed(0)}\u2013${max.toStringAsFixed(0)}';
}

extension TournamentFormatScoringX on TournamentFormat {
  bool get hasReplySpeeches => this == TournamentFormat.ap;

  ScoreRange rangeFor(SpeechType type) {
    switch (this) {
      case TournamentFormat.bp:
        return const ScoreRange(60, 100);
      case TournamentFormat.ap:
        return type == SpeechType.reply ? const ScoreRange(30, 40) : const ScoreRange(60, 85);
    }
  }
}
