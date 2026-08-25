/// BP = British Parliamentary (4 teams per room).
/// AP = Asian Parliamentary (2 teams per room).
/// This is the single flag that makes every downstream feature - draw
/// generation, ballot entry layout, standings - format-aware.
enum TournamentFormat { bp, ap }

extension TournamentFormatX on TournamentFormat {
  static TournamentFormat fromName(String? name) {
    return TournamentFormat.values.firstWhere(
      (f) => f.short == (name ?? 'BP').toUpperCase(),
      orElse: () => TournamentFormat.bp,
    );
  }

  String get short => this == TournamentFormat.bp ? 'BP' : 'AP';

  String get label =>
      this == TournamentFormat.bp ? 'British Parliamentary' : 'Asian Parliamentary';

  int get teamsPerRoom => this == TournamentFormat.bp ? 4 : 2;
}

class Tournament {
  const Tournament({
    required this.id,
    required this.name,
    required this.slug,
    required this.format,
    required this.creatorUid,
  });

  final String id;
  final String name;

  /// URL-safe identifier, used on the public results site.
  final String slug;

  final TournamentFormat format;

  /// The uid of whoever created this tournament - immutable after creation.
  /// firestore.rules cross-checks this against request.auth.uid before
  /// letting someone grant themselves the admin role for this tournament,
  /// so this field is what makes self-registration safe to allow at all.
  final String creatorUid;

  factory Tournament.fromFirestore(String id, Map<String, dynamic> data) {
    return Tournament(
      id: id,
      name: data['name'] as String? ?? '',
      slug: data['slug'] as String? ?? '',
      format: TournamentFormatX.fromName(data['format'] as String?),
      creatorUid: data['creatorUid'] as String? ?? '',
    );
  }

  Map<String, dynamic> toFirestore() => {
        'name': name,
        'slug': slug,
        'format': format.short,
        'creatorUid': creatorUid,
      };

  Tournament copyWith({String? name, String? slug, TournamentFormat? format}) {
    return Tournament(
      id: id,
      name: name ?? this.name,
      slug: slug ?? this.slug,
      format: format ?? this.format,
      creatorUid: creatorUid,
    );
  }
}
