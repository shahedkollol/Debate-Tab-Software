class Venue {
  const Venue({
    required this.id,
    required this.tournamentRef,
    required this.name,
    required this.priority,
  });

  final String id;
  final String tournamentRef;
  final String name;

  /// Higher priority venues get filled first / used for higher brackets.
  /// Plain int, not a fancy ranking - matches the schema's VENUE.priority.
  final int priority;

  factory Venue.fromFirestore(String id, Map<String, dynamic> data) {
    return Venue(
      id: id,
      tournamentRef: data['tournamentRef'] as String? ?? '',
      name: data['name'] as String? ?? '',
      priority: (data['priority'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toFirestore() => {
        'tournamentRef': tournamentRef,
        'name': name,
        'priority': priority,
      };

  Venue copyWith({String? name, int? priority}) {
    return Venue(
      id: id,
      tournamentRef: tournamentRef,
      name: name ?? this.name,
      priority: priority ?? this.priority,
    );
  }
}
