/// One team's place in a computed break, stored as an element of the
/// `entries` array on the break category document rather than as its own
/// subcollection document.
///
/// The trade-off, stated plainly: a break is read all-at-once (to show the
/// break tab, to seed a bracket) and written all-at-once (recomputing
/// replaces every entry), and it's bounded - a 64-team break is 64 small
/// maps, nowhere near Firestore's 1 MiB document limit. An array field gets
/// that in one read with no composite index and, for the public tab site,
/// no extra security rule beyond the category doc's own. A subcollection
/// would cost N reads and buy nothing here.
///
/// The standings numbers are snapshotted rather than recomputed on read.
/// That's deliberate: a break is an announcement. Once it's out, it
/// shouldn't silently change because a judge fixed a ballot afterward -
/// the admin should have to recompute it explicitly and see what moved.
class BreakEntry {
  const BreakEntry({
    required this.seed,
    required this.teamId,
    required this.points,
    required this.speakerScoreTotal,
    required this.rank,
  });

  /// 1-based position in the break. Distinct from [rank]: two teams tied on
  /// every metric share a rank, but seeds are always unique because a
  /// bracket needs a total order to pair against.
  final int seed;

  final String teamId;
  final int points;
  final double speakerScoreTotal;

  /// Competition rank in the standings this break was computed from. Equal
  /// ranks either side of the cut line are what [BreakResult.warnings]
  /// complains about.
  final int rank;

  factory BreakEntry.fromMap(Map<String, dynamic> data) {
    return BreakEntry(
      seed: (data['seed'] as num?)?.toInt() ?? 0,
      teamId: data['teamId'] as String? ?? '',
      points: (data['points'] as num?)?.toInt() ?? 0,
      speakerScoreTotal: (data['speakerScoreTotal'] as num?)?.toDouble() ?? 0,
      rank: (data['rank'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toMap() => {
        'seed': seed,
        'teamId': teamId,
        'points': points,
        'speakerScoreTotal': speakerScoreTotal,
        'rank': rank,
      };
}

/// Lives at tournaments/{tournamentId}/breakCategories/{categoryId}.
///
/// Most tournaments have exactly one ("Open"). Multiple categories exist so
/// an ESL/EFL or novice break can run alongside it off the same standings,
/// each with its own size and its own knockout bracket.
class BreakCategory {
  const BreakCategory({
    required this.id,
    required this.tournamentId,
    required this.name,
    required this.breakSize,
    this.eligibleTeamIds = const {},
    this.entries = const [],
    this.warnings = const [],
    this.roundsGenerated = false,
  });

  final String id;
  final String tournamentId;
  final String name;

  /// How many teams break. Validated against the format when a bracket is
  /// generated (see BracketGenerator.isValidBreakSize) rather than at entry,
  /// so an admin can save "12" while they're still deciding and only get
  /// stopped when it would actually produce an unplayable bracket.
  final int breakSize;

  /// Empty means every non-swing, non-bye team is eligible - which is what
  /// an Open break is. A restricted category (ESL, novice) lists its teams
  /// explicitly. Modelled here rather than as a `categoryRefs` field on Team
  /// so that adding a category never requires touching team documents.
  final Set<String> eligibleTeamIds;

  /// Empty until the break is computed. Ordered by seed.
  final List<BreakEntry> entries;

  /// Snapshotted alongside the entries, so the warnings an admin saw when
  /// they generated the break are still there when they come back to it.
  final List<String> warnings;

  /// True once elimination rounds have been created for this category.
  /// Regenerating the break with rounds already out is the destructive case
  /// the UI has to warn about, so it needs to be visible without a second
  /// query against the rounds collection.
  final bool roundsGenerated;

  bool get isComputed => entries.isNotEmpty;

  bool isEligible(String teamId) =>
      eligibleTeamIds.isEmpty || eligibleTeamIds.contains(teamId);

  int? seedOf(String teamId) {
    for (final entry in entries) {
      if (entry.teamId == teamId) return entry.seed;
    }
    return null;
  }

  factory BreakCategory.fromFirestore(
    String id,
    String tournamentId,
    Map<String, dynamic> data,
  ) {
    final entriesRaw = (data['entries'] as List<dynamic>?) ?? const [];
    return BreakCategory(
      id: id,
      tournamentId: tournamentId,
      name: data['name'] as String? ?? '',
      breakSize: (data['breakSize'] as num?)?.toInt() ?? 0,
      eligibleTeamIds:
          ((data['eligibleTeamIds'] as List<dynamic>?) ?? const []).cast<String>().toSet(),
      entries: entriesRaw.map((e) => BreakEntry.fromMap(e as Map<String, dynamic>)).toList(),
      warnings: ((data['warnings'] as List<dynamic>?) ?? const []).cast<String>().toList(),
      roundsGenerated: data['roundsGenerated'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toFirestore() => {
        'name': name,
        'breakSize': breakSize,
        'eligibleTeamIds': eligibleTeamIds.toList()..sort(),
        'entries': entries.map((e) => e.toMap()).toList(),
        'warnings': warnings,
        'roundsGenerated': roundsGenerated,
      };

  BreakCategory copyWith({
    String? name,
    int? breakSize,
    Set<String>? eligibleTeamIds,
    List<BreakEntry>? entries,
    List<String>? warnings,
    bool? roundsGenerated,
  }) {
    return BreakCategory(
      id: id,
      tournamentId: tournamentId,
      name: name ?? this.name,
      breakSize: breakSize ?? this.breakSize,
      eligibleTeamIds: eligibleTeamIds ?? this.eligibleTeamIds,
      entries: entries ?? this.entries,
      warnings: warnings ?? this.warnings,
      roundsGenerated: roundsGenerated ?? this.roundsGenerated,
    );
  }
}
