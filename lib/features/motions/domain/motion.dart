/// Extends the original schema slightly: adding tournamentRef (the schema
/// draft only had `text`) so motions can actually be listed/managed per
/// tournament, matching how Team and Venue already work.
///
/// roundId is the second addition, and it's what makes Round.motionReleased
/// mean anything: without a link from a motion to the round it was set for,
/// "the motion for this round has been released" has nothing to point at.
/// Nullable, because motions are often written into the system as an
/// unassigned pool first and only pinned to a round on the day.
class Motion {
  const Motion({
    required this.id,
    required this.tournamentRef,
    required this.text,
    this.roundId,
    this.infoSlide,
  });

  final String id;
  final String tournamentRef;
  final String text;
  final String? roundId;

  /// Optional context read out before the motion. Public tab site shows it
  /// alongside the motion once the round's motion is released.
  final String? infoSlide;

  factory Motion.fromFirestore(String id, Map<String, dynamic> data) {
    return Motion(
      id: id,
      tournamentRef: data['tournamentRef'] as String? ?? '',
      text: data['text'] as String? ?? '',
      roundId: data['roundId'] as String?,
      infoSlide: data['infoSlide'] as String?,
    );
  }

  Map<String, dynamic> toFirestore() => {
        'tournamentRef': tournamentRef,
        'text': text,
        'roundId': roundId,
        'infoSlide': infoSlide,
      };

  Motion copyWith({
    String? text,
    String? roundId,
    bool clearRound = false,
    String? infoSlide,
    bool clearInfoSlide = false,
  }) {
    return Motion(
      id: id,
      tournamentRef: tournamentRef,
      text: text ?? this.text,
      roundId: clearRound ? null : (roundId ?? this.roundId),
      infoSlide: clearInfoSlide ? null : (infoSlide ?? this.infoSlide),
    );
  }
}
