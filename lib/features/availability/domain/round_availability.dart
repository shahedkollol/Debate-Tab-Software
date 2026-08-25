/// Who can't take part in one specific round. Lives as a single document at
/// tournaments/{id}/rounds/{roundId}/availability/current - one doc rather
/// than a doc per participant, so a round's whole availability picture is
/// one read and one write.
///
/// Opt-OUT, not opt-in: this records who is *un*available, so a round with
/// no availability document yet means "everyone's in". Real Tabbycat models
/// it the other way round (nobody is available until ticked), which is
/// safer at scale but costs the tab team a bulk-tick step before every
/// single round. Chosen deliberately here: a freshly created round draws
/// correctly with zero setup, and marking the handful of actual absences
/// is the exception path rather than the default one. The cost of that
/// choice is real and worth stating - forget to mark someone absent and
/// they get drawn into a room they can't attend, where Tabbycat's model
/// would have left them out until someone confirmed them.
class RoundAvailability {
  const RoundAvailability({
    required this.tournamentId,
    required this.roundId,
    this.unavailableTeamIds = const {},
    this.unavailableAdjudicatorIds = const {},
    this.unavailableVenueIds = const {},
  });

  /// The document id under the round's `availability` subcollection. Fixed,
  /// not generated - there's only ever one availability doc per round.
  static const documentId = 'current';

  final String tournamentId;
  final String roundId;
  final Set<String> unavailableTeamIds;
  final Set<String> unavailableAdjudicatorIds;
  final Set<String> unavailableVenueIds;

  bool get isEveryoneAvailable =>
      unavailableTeamIds.isEmpty &&
      unavailableAdjudicatorIds.isEmpty &&
      unavailableVenueIds.isEmpty;

  int get absenceCount =>
      unavailableTeamIds.length +
      unavailableAdjudicatorIds.length +
      unavailableVenueIds.length;

  bool isTeamAvailable(String teamId) => !unavailableTeamIds.contains(teamId);

  bool isAdjudicatorAvailable(String adjudicatorId) =>
      !unavailableAdjudicatorIds.contains(adjudicatorId);

  bool isVenueAvailable(String venueId) => !unavailableVenueIds.contains(venueId);

  /// Convenience for the toggle rows on AvailabilityPage: flip one id in
  /// one of the three sets and hand back a new value to save.
  RoundAvailability withAvailability({
    required AvailabilityKind kind,
    required String id,
    required bool available,
  }) {
    Set<String> updated(Set<String> current) {
      final next = {...current};
      if (available) {
        next.remove(id);
      } else {
        next.add(id);
      }
      return next;
    }

    return RoundAvailability(
      tournamentId: tournamentId,
      roundId: roundId,
      unavailableTeamIds:
          kind == AvailabilityKind.team ? updated(unavailableTeamIds) : unavailableTeamIds,
      unavailableAdjudicatorIds: kind == AvailabilityKind.adjudicator
          ? updated(unavailableAdjudicatorIds)
          : unavailableAdjudicatorIds,
      unavailableVenueIds:
          kind == AvailabilityKind.venue ? updated(unavailableVenueIds) : unavailableVenueIds,
    );
  }

  /// Used by "copy from previous round" - the ids carry over, the round
  /// this belongs to doesn't.
  RoundAvailability copyToRound(String targetRoundId) {
    return RoundAvailability(
      tournamentId: tournamentId,
      roundId: targetRoundId,
      unavailableTeamIds: unavailableTeamIds,
      unavailableAdjudicatorIds: unavailableAdjudicatorIds,
      unavailableVenueIds: unavailableVenueIds,
    );
  }

  factory RoundAvailability.fromFirestore(
    String tournamentId,
    String roundId,
    Map<String, dynamic> data,
  ) {
    Set<String> ids(String key) =>
        (data[key] as List<dynamic>? ?? const []).map((e) => e as String).toSet();

    return RoundAvailability(
      tournamentId: tournamentId,
      roundId: roundId,
      unavailableTeamIds: ids('unavailableTeamIds'),
      unavailableAdjudicatorIds: ids('unavailableAdjudicatorIds'),
      unavailableVenueIds: ids('unavailableVenueIds'),
    );
  }

  /// Sets are written as sorted lists so the same absences always produce
  /// byte-identical documents - keeps Firestore from recording a write when
  /// nothing actually changed, and makes the console readable.
  Map<String, dynamic> toFirestore() => {
        'unavailableTeamIds': unavailableTeamIds.toList()..sort(),
        'unavailableAdjudicatorIds': unavailableAdjudicatorIds.toList()..sort(),
        'unavailableVenueIds': unavailableVenueIds.toList()..sort(),
      };
}

/// Which of the three lists a toggle applies to. Three separate id sets
/// rather than one tagged set, because every consumer (draw generation,
/// adjudicator allocation, venue assignment) only ever cares about one.
enum AvailabilityKind { team, adjudicator, venue }

extension AvailabilityKindX on AvailabilityKind {
  String get label {
    switch (this) {
      case AvailabilityKind.team:
        return 'Teams';
      case AvailabilityKind.adjudicator:
        return 'Adjudicators';
      case AvailabilityKind.venue:
        return 'Venues';
    }
  }
}
