/// A role a user holds for one specific tournament. Stored as the *value*
/// in AppUser.tournamentRoles, keyed by tournamentId - never as a list.
/// See app_user.dart for why.
enum UserRole { admin, adjudicator, team }

extension UserRoleX on UserRole {
  static UserRole? fromName(String? name) {
    for (final r in UserRole.values) {
      if (r.name == name) return r;
    }
    return null;
  }
}

class TournamentRole {
  const TournamentRole({required this.role, this.adjudicatorId, this.teamId});

  final UserRole role;

  /// Set when role == adjudicator, links to the Adjudicator document.
  final String? adjudicatorId;

  /// Set when role == team, links to the Team document.
  final String? teamId;

  factory TournamentRole.fromMap(Map<String, dynamic> data) {
    return TournamentRole(
      role: UserRoleX.fromName(data['role'] as String?) ?? UserRole.team,
      adjudicatorId: data['adjudicatorId'] as String?,
      teamId: data['teamId'] as String?,
    );
  }

  Map<String, dynamic> toMap() => {
        'role': role.name,
        if (adjudicatorId != null) 'adjudicatorId': adjudicatorId,
        if (teamId != null) 'teamId': teamId,
      };
}
