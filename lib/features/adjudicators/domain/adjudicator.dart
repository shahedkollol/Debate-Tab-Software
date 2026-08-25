/// Conflicts are embedded directly on the adjudicator doc as three id
/// lists, not three separate collections - see the Firestore schema PDF's
/// trade-off notes (cheap to read when checking "can this adjudicator
/// judge this debate," and conflict lists are short and rarely change).
class AdjudicatorConflicts {
  const AdjudicatorConflicts({
    this.teamIds = const [],
    this.institutionIds = const [],
    this.adjudicatorIds = const [],
  });

  final List<String> teamIds;
  final List<String> institutionIds;

  /// Other adjudicators this one shouldn't be on a panel with.
  final List<String> adjudicatorIds;

  factory AdjudicatorConflicts.fromMap(Map<String, dynamic>? data) {
    if (data == null) return const AdjudicatorConflicts();
    return AdjudicatorConflicts(
      teamIds: List<String>.from(data['teamIds'] as List? ?? []),
      institutionIds: List<String>.from(data['institutionIds'] as List? ?? []),
      adjudicatorIds: List<String>.from(data['adjudicatorIds'] as List? ?? []),
    );
  }

  Map<String, dynamic> toMap() => {
        'teamIds': teamIds,
        'institutionIds': institutionIds,
        'adjudicatorIds': adjudicatorIds,
      };
}

class Adjudicator {
  const Adjudicator({
    required this.id,
    required this.tournamentRef,
    required this.name,
    this.institutionId,
    this.testScore = 0,
    this.independent = false,
    this.chairEligible = true,
    this.conflicts = const AdjudicatorConflicts(),
    this.privateUrlToken,
  });

  final String id;
  final String tournamentRef;
  final String name;
  final String? institutionId;

  /// Baseline strength score, set by the tab team before the tournament -
  /// used later by adjudicator allocation to rank panels against bracket
  /// importance.
  final double testScore;

  /// Not affiliated with any competing institution.
  final bool independent;
  final bool chairEligible;
  final AdjudicatorConflicts conflicts;

  /// Lets this adjudicator submit ballots via /judge/{id}/{token} without
  /// signing in. Null until an admin generates one.
  ///
  /// Known trade-off: this collection is publicly readable (adjudicators
  /// list needs to be, for the public tab site later), so this token
  /// technically travels with it - nothing in the app's UI ever displays
  /// it in bulk, but someone querying Firestore directly could. A fully
  /// hardened version would keep tokens in a separate collection with
  /// `list: false` rules instead. Accepted for now; worth revisiting if
  /// this ever needs to be production-hardened.
  final String? privateUrlToken;

  factory Adjudicator.fromFirestore(String id, Map<String, dynamic> data) {
    return Adjudicator(
      id: id,
      tournamentRef: data['tournamentRef'] as String? ?? '',
      name: data['name'] as String? ?? '',
      institutionId: data['institutionId'] as String?,
      testScore: (data['testScore'] as num?)?.toDouble() ?? 0,
      independent: data['independent'] as bool? ?? false,
      chairEligible: data['chairEligible'] as bool? ?? true,
      conflicts: AdjudicatorConflicts.fromMap(data['conflicts'] as Map<String, dynamic>?),
      privateUrlToken: data['privateUrlToken'] as String?,
    );
  }

  Map<String, dynamic> toFirestore() => {
        'tournamentRef': tournamentRef,
        'name': name,
        'institutionId': institutionId,
        'testScore': testScore,
        'independent': independent,
        'chairEligible': chairEligible,
        'conflicts': conflicts.toMap(),
        'privateUrlToken': privateUrlToken,
      };

  Adjudicator copyWith({
    String? name,
    String? institutionId,
    bool clearInstitution = false,
    double? testScore,
    bool? independent,
    bool? chairEligible,
    AdjudicatorConflicts? conflicts,
    String? privateUrlToken,
  }) {
    return Adjudicator(
      id: id,
      tournamentRef: tournamentRef,
      name: name ?? this.name,
      institutionId: clearInstitution ? null : (institutionId ?? this.institutionId),
      testScore: testScore ?? this.testScore,
      independent: independent ?? this.independent,
      chairEligible: chairEligible ?? this.chairEligible,
      conflicts: conflicts ?? this.conflicts,
      privateUrlToken: privateUrlToken ?? this.privateUrlToken,
    );
  }
}
