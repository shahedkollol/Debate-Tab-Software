import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../data/institution_repository.dart';
import '../data/team_repository.dart';
import '../domain/institution.dart';
import '../domain/team.dart';
import 'team_import_service.dart';

final institutionRepositoryProvider = Provider<InstitutionRepository>((ref) {
  return InstitutionRepository(ref.watch(firestoreProvider));
});

final teamRepositoryProvider = Provider<TeamRepository>((ref) {
  return TeamRepository(ref.watch(firestoreProvider));
});

final institutionListProvider = StreamProvider<List<Institution>>((ref) {
  return ref.watch(institutionRepositoryProvider).watchAll();
});

final teamListProvider = StreamProvider.family<List<Team>, String>((ref, tournamentId) {
  return ref.watch(teamRepositoryProvider).watchByTournament(tournamentId);
});

final teamByIdProvider = StreamProvider.family<Team?, String>((ref, teamId) {
  return ref.watch(teamRepositoryProvider).watchById(teamId);
});

final teamImportServiceProvider = Provider<TeamImportService>((ref) {
  return TeamImportService(
    teamRepository: ref.watch(teamRepositoryProvider),
    institutionRepository: ref.watch(institutionRepositoryProvider),
  );
});
