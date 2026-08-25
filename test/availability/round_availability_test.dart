import 'package:debate_tab_app/features/availability/domain/round_availability.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  RoundAvailability empty() =>
      const RoundAvailability(tournamentId: 'tourn', roundId: 'r1');

  group('defaults', () {
    test('a round with no absences has everyone available', () {
      final availability = empty();
      expect(availability.isEveryoneAvailable, isTrue);
      expect(availability.absenceCount, 0);
      // Opt-out model: an id nobody has heard of is available, which is what
      // makes a freshly created round drawable with zero setup.
      expect(availability.isTeamAvailable('anything'), isTrue);
      expect(availability.isAdjudicatorAvailable('anything'), isTrue);
      expect(availability.isVenueAvailable('anything'), isTrue);
    });
  });

  group('withAvailability', () {
    test('marking unavailable adds the id to the right set only', () {
      final result = empty().withAvailability(
        kind: AvailabilityKind.adjudicator,
        id: 'a1',
        available: false,
      );

      expect(result.unavailableAdjudicatorIds, {'a1'});
      expect(result.unavailableTeamIds, isEmpty);
      expect(result.unavailableVenueIds, isEmpty);
      expect(result.isAdjudicatorAvailable('a1'), isFalse);
      expect(result.absenceCount, 1);
    });

    test('marking available again removes it', () {
      final marked = empty()
          .withAvailability(kind: AvailabilityKind.team, id: 't1', available: false);
      final restored = marked
          .withAvailability(kind: AvailabilityKind.team, id: 't1', available: true);

      expect(restored.unavailableTeamIds, isEmpty);
      expect(restored.isEveryoneAvailable, isTrue);
    });

    test('marking available an id that was never absent is a no-op', () {
      final result = empty()
          .withAvailability(kind: AvailabilityKind.venue, id: 'v9', available: true);
      expect(result.isEveryoneAvailable, isTrue);
    });

    test('marking the same id unavailable twice does not double-count', () {
      final once = empty()
          .withAvailability(kind: AvailabilityKind.venue, id: 'v1', available: false);
      final twice = once
          .withAvailability(kind: AvailabilityKind.venue, id: 'v1', available: false);
      expect(twice.unavailableVenueIds, {'v1'});
      expect(twice.absenceCount, 1);
    });

    test('returns a new value without mutating the original', () {
      final original = empty();
      original.withAvailability(
        kind: AvailabilityKind.team,
        id: 't1',
        available: false,
      );
      expect(original.unavailableTeamIds, isEmpty);
      expect(original.isEveryoneAvailable, isTrue);
    });

    test('the three kinds stay independent', () {
      var availability = empty();
      availability = availability.withAvailability(
          kind: AvailabilityKind.team, id: 'x', available: false);
      availability = availability.withAvailability(
          kind: AvailabilityKind.adjudicator, id: 'x', available: false);
      availability = availability.withAvailability(
          kind: AvailabilityKind.venue, id: 'x', available: false);

      // The same id in all three sets is legitimate - they're different
      // namespaces - and the count reflects three distinct absences.
      expect(availability.absenceCount, 3);

      final teamRestored = availability.withAvailability(
          kind: AvailabilityKind.team, id: 'x', available: true);
      expect(teamRestored.isTeamAvailable('x'), isTrue);
      expect(teamRestored.isAdjudicatorAvailable('x'), isFalse);
      expect(teamRestored.isVenueAvailable('x'), isFalse);
    });
  });

  test('copyToRound carries the absences but not the round', () {
    final source = empty()
        .withAvailability(kind: AvailabilityKind.team, id: 't1', available: false)
        .withAvailability(kind: AvailabilityKind.venue, id: 'v1', available: false);

    final copied = source.copyToRound('r2');

    expect(copied.roundId, 'r2');
    expect(copied.tournamentId, 'tourn');
    expect(copied.unavailableTeamIds, {'t1'});
    expect(copied.unavailableVenueIds, {'v1'});
    expect(source.roundId, 'r1');
  });

  group('serialization', () {
    test('survives a Firestore round trip', () {
      const original = RoundAvailability(
        tournamentId: 'tourn',
        roundId: 'r1',
        unavailableTeamIds: {'t2', 't1'},
        unavailableAdjudicatorIds: {'a1'},
        unavailableVenueIds: {'v3', 'v1', 'v2'},
      );

      final restored = RoundAvailability.fromFirestore(
        'tourn',
        'r1',
        original.toFirestore(),
      );

      expect(restored.unavailableTeamIds, original.unavailableTeamIds);
      expect(restored.unavailableAdjudicatorIds, original.unavailableAdjudicatorIds);
      expect(restored.unavailableVenueIds, original.unavailableVenueIds);
      expect(restored.absenceCount, 6);
    });

    test('writes sorted lists so identical absences produce identical documents', () {
      const a = RoundAvailability(
        tournamentId: 'tourn',
        roundId: 'r1',
        unavailableTeamIds: {'t3', 't1', 't2'},
      );
      const b = RoundAvailability(
        tournamentId: 'tourn',
        roundId: 'r1',
        unavailableTeamIds: {'t2', 't3', 't1'},
      );

      expect(a.toFirestore()['unavailableTeamIds'], ['t1', 't2', 't3']);
      expect(a.toFirestore().toString(), b.toFirestore().toString());
    });

    test('a document missing every key reads as everyone available', () {
      final restored = RoundAvailability.fromFirestore('tourn', 'r1', const {});
      expect(restored.isEveryoneAvailable, isTrue);
    });
  });

  test('documentId is fixed - one availability document per round', () {
    expect(RoundAvailability.documentId, 'current');
  });

  test('AvailabilityKind labels cover every value', () {
    for (final kind in AvailabilityKind.values) {
      expect(kind.label, isNotEmpty);
    }
    expect(AvailabilityKind.team.label, 'Teams');
    expect(AvailabilityKind.adjudicator.label, 'Adjudicators');
    expect(AvailabilityKind.venue.label, 'Venues');
  });
}
