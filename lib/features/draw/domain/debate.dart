import 'debate_side.dart';

/// One team's slot in a debate - embedded in Debate.teams, not a separate
/// DEBATE_TEAM collection/document. See the Firestore schema PDF for why.
class DebateTeamEntry {
  const DebateTeamEntry({required this.teamId, required this.side});

  final String teamId;
  final DebateSide side;

  factory DebateTeamEntry.fromMap(Map<String, dynamic> data) {
    return DebateTeamEntry(
      teamId: data['teamId'] as String? ?? '',
      side: DebateSideX.fromName(data['side'] as String?),
    );
  }

  Map<String, dynamic> toMap() => {'teamId': teamId, 'side': side.name};
}

enum AdjudicatorRole { chair, panellist, trainee }

extension AdjudicatorRoleX on AdjudicatorRole {
  static AdjudicatorRole fromName(String? name) {
    return AdjudicatorRole.values.firstWhere(
      (r) => r.name == name,
      orElse: () => AdjudicatorRole.panellist,
    );
  }

  String get label {
    switch (this) {
      case AdjudicatorRole.chair:
        return 'Chair';
      case AdjudicatorRole.panellist:
        return 'Panellist';
      case AdjudicatorRole.trainee:
        return 'Trainee';
    }
  }
}

/// One adjudicator's slot on a debate's panel - embedded in Debate.panel,
/// not a separate DEBATE_ADJUDICATOR collection, same reasoning as
/// DebateTeamEntry above.
class DebateAdjudicatorEntry {
  const DebateAdjudicatorEntry({required this.adjudicatorId, required this.role});

  final String adjudicatorId;
  final AdjudicatorRole role;

  factory DebateAdjudicatorEntry.fromMap(Map<String, dynamic> data) {
    return DebateAdjudicatorEntry(
      adjudicatorId: data['adjudicatorId'] as String? ?? '',
      role: AdjudicatorRoleX.fromName(data['role'] as String?),
    );
  }

  Map<String, dynamic> toMap() => {'adjudicatorId': adjudicatorId, 'role': role.name};
}

/// Lives at tournaments/{id}/rounds/{roundId}/debates/{debateId}.
class Debate {
  const Debate({
    required this.id,
    required this.roundId,
    required this.teams,
    this.panel = const [],
    this.venueId,
    this.bracket,
    this.confirmed = false,
  });

  final String id;
  final String roundId;
  final List<DebateTeamEntry> teams;
  final List<DebateAdjudicatorEntry> panel;
  final String? venueId;

  /// The point total of the bracket this room was drawn from - stored for
  /// display/audit, not used by any logic after the draw is generated.
  final int? bracket;

  /// True once the admin has reviewed and locked this room in. Manual
  /// edits (swap a team, reassign a venue) happen before confirming.
  final bool confirmed;

  factory Debate.fromFirestore(String id, String roundId, Map<String, dynamic> data) {
    final teamsRaw = (data['teams'] as List<dynamic>?) ?? [];
    final panelRaw = (data['panel'] as List<dynamic>?) ?? [];
    return Debate(
      id: id,
      roundId: roundId,
      teams: teamsRaw.map((t) => DebateTeamEntry.fromMap(t as Map<String, dynamic>)).toList(),
      panel: panelRaw
          .map((p) => DebateAdjudicatorEntry.fromMap(p as Map<String, dynamic>))
          .toList(),
      venueId: data['venueId'] as String?,
      bracket: (data['bracket'] as num?)?.toInt(),
      confirmed: data['confirmed'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toFirestore() => {
        'teams': teams.map((t) => t.toMap()).toList(),
        'panel': panel.map((p) => p.toMap()).toList(),
        'venueId': venueId,
        'bracket': bracket,
        'confirmed': confirmed,
      };

  Debate copyWith({
    List<DebateTeamEntry>? teams,
    List<DebateAdjudicatorEntry>? panel,
    String? venueId,
    bool clearVenue = false,
    bool? confirmed,
  }) {
    return Debate(
      id: id,
      roundId: roundId,
      teams: teams ?? this.teams,
      panel: panel ?? this.panel,
      venueId: clearVenue ? null : (venueId ?? this.venueId),
      bracket: bracket,
      confirmed: confirmed ?? this.confirmed,
    );
  }
}
