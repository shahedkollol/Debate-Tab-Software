import 'dart:math';

import '../data/institution_repository.dart';
import '../data/team_repository.dart';
import '../domain/institution.dart';
import '../domain/team.dart';
import '../domain/team_csv.dart';

/// Turns the parsed rows from [parseTeamCsv] into real teams and
/// institutions in Firestore.
///
/// The parser decides what the sheet *says*; this decides what to *write*.
/// The split matters because the parser is pure and unit-tested, while this
/// part is all repository I/O and can only be exercised against a live
/// backend - keeping the fiddly string logic out of here is what makes the
/// import trustworthy without an integration test.
class TeamImportService {
  TeamImportService({
    required TeamRepository teamRepository,
    required InstitutionRepository institutionRepository,
  })  : _teams = teamRepository,
        _institutions = institutionRepository;

  final TeamRepository _teams;
  final InstitutionRepository _institutions;
  final Random _random = Random();

  /// Writes every row in [result] as a team, creating any institution named
  /// in the sheet that doesn't already exist. Returns a summary for the
  /// admin to confirm what happened.
  ///
  /// [existingInstitutions] is the current institution list (already in the
  /// UI from [institutionListProvider]), passed in so this doesn't re-fetch
  /// what the caller is already holding. Matching is case-insensitive on
  /// both the institution's full name and its short code, so a sheet that
  /// says "Oxford" finds an existing "Oxford Debating Society" with code
  /// "Oxford".
  Future<TeamImportOutcome> import({
    required String tournamentId,
    required TeamCsvParseResult result,
    required List<Institution> existingInstitutions,
  }) async {
    // Resolve every distinct institution name to an id up front, creating
    // the missing ones once each - two teams from "Oxford" must not create
    // two Oxford institutions.
    final resolved = <String, String>{}; // lower(name) -> institutionId
    var institutionsCreated = 0;

    Institution? findExisting(String name) {
      final needle = name.trim().toLowerCase();
      for (final inst in existingInstitutions) {
        if (inst.name.trim().toLowerCase() == needle ||
            inst.code.trim().toLowerCase() == needle) {
          return inst;
        }
      }
      return null;
    }

    for (final name in result.institutionNames) {
      final key = name.toLowerCase();
      if (resolved.containsKey(key)) continue;

      final existing = findExisting(name);
      if (existing != null) {
        resolved[key] = existing.id;
        continue;
      }
      // New institution. Use the full name as both name and code - the admin
      // can refine the code later; inventing an abbreviation here would just
      // be a guess.
      final id = await _institutions.create(name: name.trim(), code: name.trim());
      resolved[key] = id;
      institutionsCreated++;
    }

    var teamsCreated = 0;
    for (final row in result.rows) {
      final institutionId = row.institutionName == null
          ? null
          : resolved[row.institutionName!.toLowerCase()];

      final team = Team(
        id: '', // assigned by Firestore on add
        tournamentRef: tournamentId,
        reference: row.reference,
        institutionId: institutionId,
        useInstitutionPrefix: row.useInstitutionPrefix && institutionId != null,
        type: row.type,
        speakers: [
          for (final name in row.speakerNames)
            TeamSpeaker(id: _newSpeakerId(), name: name),
        ],
      );
      await _teams.create(team);
      teamsCreated++;
    }

    return TeamImportOutcome(
      teamsCreated: teamsCreated,
      institutionsCreated: institutionsCreated,
    );
  }

  /// Same shape as team_form_page's generator: a timestamp plus randomness,
  /// unique enough for ids that only have to be distinct within one team.
  String _newSpeakerId() =>
      '${DateTime.now().microsecondsSinceEpoch}_${_random.nextInt(999999)}';
}

class TeamImportOutcome {
  const TeamImportOutcome({
    required this.teamsCreated,
    required this.institutionsCreated,
  });

  final int teamsCreated;
  final int institutionsCreated;

  String get summary {
    final teamPart = '$teamsCreated team${teamsCreated == 1 ? '' : 's'}';
    if (institutionsCreated == 0) return 'Imported $teamPart.';
    final instPart =
        '$institutionsCreated institution${institutionsCreated == 1 ? '' : 's'}';
    return 'Imported $teamPart and created $instPart.';
  }
}
