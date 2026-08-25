import 'tournament_role.dart';

/// isSuperAdmin is a global flag, set manually by you (not self-service) -
/// see README for how. Every other permission is scoped per tournament via
/// tournamentRoles, keyed by tournamentId so firestore.rules can do a direct
/// map lookup instead of scanning a list.
class AppUser {
  const AppUser({
    required this.uid,
    required this.email,
    required this.displayName,
    required this.isSuperAdmin,
    required this.tournamentRoles,
  });

  final String uid;
  final String email;
  final String displayName;
  final bool isSuperAdmin;
  final Map<String, TournamentRole> tournamentRoles;

  bool isAdminOf(String tournamentId) {
    return isSuperAdmin || tournamentRoles[tournamentId]?.role == UserRole.admin;
  }

  bool get hasAnyAdminRole {
    return isSuperAdmin || tournamentRoles.values.any((r) => r.role == UserRole.admin);
  }

  /// True only for accounts that exist purely as an adjudicator/team member
  /// somewhere, with no admin access anywhere - used to route them straight
  /// to the adjudicator portal instead of the tournament picker.
  bool get hasOnlyNonAdminRoles {
    return !isSuperAdmin &&
        tournamentRoles.isNotEmpty &&
        tournamentRoles.values.every((r) => r.role != UserRole.admin);
  }

  factory AppUser.fromFirestore(String uid, Map<String, dynamic> data) {
    final rolesRaw = (data['tournamentRoles'] as Map<String, dynamic>?) ?? {};
    return AppUser(
      uid: uid,
      email: data['email'] as String? ?? '',
      displayName: data['displayName'] as String? ?? '',
      isSuperAdmin: data['isSuperAdmin'] as bool? ?? false,
      tournamentRoles: rolesRaw.map(
        (tournamentId, value) =>
            MapEntry(tournamentId, TournamentRole.fromMap(value as Map<String, dynamic>)),
      ),
    );
  }

  /// Used only at registration time, when the doc doesn't exist yet.
  /// isSuperAdmin is always false here on purpose - see firestore.rules,
  /// which rejects any self-registration attempt that sets it to true.
  Map<String, dynamic> initialFirestoreDoc() => {
        'email': email,
        'displayName': displayName,
        'isSuperAdmin': false,
        'tournamentRoles': <String, dynamic>{},
      };
}
