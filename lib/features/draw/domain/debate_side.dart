import '../../tournaments/domain/tournament.dart';

/// BP uses the first four; AP uses the last two. A single enum rather than
/// two separate ones so Debate/DrawGenerator don't need format-specific
/// branching everywhere - only sidesForFormat() below needs to know the
/// difference.
enum DebateSide { og, oo, cg, co, gov, opp }

extension DebateSideX on DebateSide {
  String get shortLabel {
    switch (this) {
      case DebateSide.og:
        return 'OG';
      case DebateSide.oo:
        return 'OO';
      case DebateSide.cg:
        return 'CG';
      case DebateSide.co:
        return 'CO';
      case DebateSide.gov:
        return 'Gov';
      case DebateSide.opp:
        return 'Opp';
    }
  }

  static DebateSide fromName(String? name) {
    return DebateSide.values.firstWhere((s) => s.name == name, orElse: () => DebateSide.gov);
  }
}

extension TournamentFormatSidesX on TournamentFormat {
  /// The ordered list of sides a room needs filled for this format -
  /// length 4 for BP, length 2 for AP. DrawGenerator uses this length as
  /// the room size, so it's the one place format-specific room size lives.
  List<DebateSide> get sides {
    switch (this) {
      case TournamentFormat.bp:
        return const [DebateSide.og, DebateSide.oo, DebateSide.cg, DebateSide.co];
      case TournamentFormat.ap:
        return const [DebateSide.gov, DebateSide.opp];
    }
  }
}
