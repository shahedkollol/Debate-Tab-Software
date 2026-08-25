/// Institutions are shared reference data, not scoped to one tournament -
/// "Oxford Debating Society" exists once and can field teams across many
/// tournaments. This matches the schema: INSTITUTION has no tournament_id.
class Institution {
  const Institution({required this.id, required this.name, required this.code});

  final String id;
  final String name;

  /// Short form used in team names when useInstitutionPrefix is true,
  /// e.g. "Oxford" -> team reference "Oxford A".
  final String code;

  factory Institution.fromFirestore(String id, Map<String, dynamic> data) {
    return Institution(
      id: id,
      name: data['name'] as String? ?? '',
      code: data['code'] as String? ?? '',
    );
  }

  Map<String, dynamic> toFirestore() => {'name': name, 'code': code};

  Institution copyWith({String? name, String? code}) {
    return Institution(id: id, name: name ?? this.name, code: code ?? this.code);
  }
}
