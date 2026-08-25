/// Normal teams compete for real. Swing teams fill an odd numbers gap and
/// don't break. Bye teams are a placeholder for a round where a team can't
/// be matched at all. Kept minimal on purpose - Tabbycat's "composite team"
/// type is a real thing too, but not needed until draw generation exists.
enum TeamType { normal, swing, bye }

extension TeamTypeX on TeamType {
  static TeamType fromName(String? name) {
    return TeamType.values.firstWhere((t) => t.name == name, orElse: () => TeamType.normal);
  }

  String get label {
    switch (this) {
      case TeamType.normal:
        return 'Normal';
      case TeamType.swing:
        return 'Swing';
      case TeamType.bye:
        return 'Bye';
    }
  }
}

/// Embedded inside Team, not a separate collection - see the Firestore
/// schema PDF's trade-off notes on why (speakers are always read and
/// written together with their team). SpeakerCategory tagging isn't
/// modeled yet; add categoryRefs here when that feature gets built.
///
/// id is generated client-side when a speaker is first added (see
/// TeamFormPage) - not a Firestore doc id, since this is embedded, not a
/// document. It exists so Ballots can say "this specific person spoke,"
/// stable across name edits, distinguishable from a same-named teammate.
/// Old speaker entries created before this field existed fall back to a
/// name-derived id on read - see fromMap below - so existing data doesn't
/// break, though those older entries won't be as collision-safe as newly
/// created ones.
class TeamSpeaker {
  const TeamSpeaker({required this.id, required this.name});

  final String id;
  final String name;

  factory TeamSpeaker.fromMap(Map<String, dynamic> data) {
    final name = data['name'] as String? ?? '';
    return TeamSpeaker(id: data['id'] as String? ?? 'legacy_$name', name: name);
  }

  Map<String, dynamic> toMap() => {'id': id, 'name': name};
}

class Team {
  const Team({
    required this.id,
    required this.tournamentRef,
    required this.reference,
    required this.type,
    required this.speakers,
    this.institutionId,
    this.useInstitutionPrefix = false,
  });

  final String id;
  final String tournamentRef;
  final String? institutionId;

  /// The team's own name, e.g. "A" - combined with the institution's code
  /// to form a full display name when useInstitutionPrefix is true.
  final String reference;
  final bool useInstitutionPrefix;
  final TeamType type;
  final List<TeamSpeaker> speakers;

  factory Team.fromFirestore(String id, Map<String, dynamic> data) {
    final speakersRaw = (data['speakers'] as List<dynamic>?) ?? [];
    return Team(
      id: id,
      tournamentRef: data['tournamentRef'] as String? ?? '',
      institutionId: data['institutionId'] as String?,
      reference: data['reference'] as String? ?? '',
      useInstitutionPrefix: data['useInstitutionPrefix'] as bool? ?? false,
      type: TeamTypeX.fromName(data['type'] as String?),
      speakers: speakersRaw
          .map((s) => TeamSpeaker.fromMap(s as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toFirestore() => {
        'tournamentRef': tournamentRef,
        'institutionId': institutionId,
        'reference': reference,
        'useInstitutionPrefix': useInstitutionPrefix,
        'type': type.name,
        'speakers': speakers.map((s) => s.toMap()).toList(),
      };

  Team copyWith({
    String? reference,
    String? institutionId,
    bool clearInstitution = false,
    bool? useInstitutionPrefix,
    TeamType? type,
    List<TeamSpeaker>? speakers,
  }) {
    return Team(
      id: id,
      tournamentRef: tournamentRef,
      reference: reference ?? this.reference,
      institutionId: clearInstitution ? null : (institutionId ?? this.institutionId),
      useInstitutionPrefix: useInstitutionPrefix ?? this.useInstitutionPrefix,
      type: type ?? this.type,
      speakers: speakers ?? this.speakers,
    );
  }
}
