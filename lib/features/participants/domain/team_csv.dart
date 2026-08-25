import 'team.dart';

/// Parses a pasted registration spreadsheet into team rows.
///
/// Deliberately hand-rolled rather than pulling in `package:csv`: the whole
/// job is one state machine over a string, and the parse is the part most
/// worth having under unit test. Pure Dart, no Flutter, no Firestore - the
/// import dialog and the import service both call into this, and neither of
/// them is what you want to have to boot to check that a quoted field
/// containing a comma comes out in one piece.
///
/// Resolving institution names to ids, minting speaker ids and writing to
/// Firestore all happen a layer up in TeamImportService. This file only
/// decides what the text *says*.

/// Splits delimiter-separated text into rows of raw fields, following
/// RFC 4180: fields may be double-quoted, a doubled `""` inside a quoted
/// field is a literal quote, and a newline inside quotes does not end the
/// row. Handles LF, CRLF and lone-CR line endings, because the three
/// spreadsheet apps a tab team might use disagree about which to emit.
///
/// Rows that are entirely blank are dropped - a trailing newline at the end
/// of a file is normal and shouldn't read as an empty team.
List<List<String>> parseDelimited(String raw, {String? delimiter}) {
  final sep = delimiter ?? detectDelimiter(raw);
  final rows = <List<String>>[];
  var row = <String>[];
  var field = StringBuffer();
  var inQuotes = false;
  var i = 0;

  void endField() {
    row.add(field.toString());
    field = StringBuffer();
  }

  void endRow() {
    endField();
    rows.add(row);
    row = <String>[];
  }

  while (i < raw.length) {
    final ch = raw[i];

    if (inQuotes) {
      if (ch == '"') {
        // A second quote right after this one is an escaped quote, not the
        // end of the field.
        if (i + 1 < raw.length && raw[i + 1] == '"') {
          field.write('"');
          i += 2;
          continue;
        }
        inQuotes = false;
        i++;
        continue;
      }
      field.write(ch);
      i++;
      continue;
    }

    if (ch == '"') {
      inQuotes = true;
      i++;
      continue;
    }
    if (ch == sep) {
      endField();
      i++;
      continue;
    }
    if (ch == '\r') {
      i++;
      if (i < raw.length && raw[i] == '\n') i++;
      endRow();
      continue;
    }
    if (ch == '\n') {
      i++;
      endRow();
      continue;
    }
    field.write(ch);
    i++;
  }

  // Whatever is buffered when the input runs out is a final field, whether
  // or not the text ended with a newline. An unterminated quote lands here
  // too: rather than rejecting the paste, take the rest of the text as the
  // field's value and let validation complain about the resulting content.
  endRow();

  return rows.where((r) => r.any((cell) => cell.trim().isNotEmpty)).toList();
}

/// Tab or comma, decided by whichever appears more often on the first
/// non-empty line. Copying a block of cells straight out of Excel or Google
/// Sheets yields tabs, and asking an admin to "save as CSV first" is the
/// kind of instruction that gets skipped.
String detectDelimiter(String raw) {
  final firstLine = raw.split(RegExp(r'\r\n|\r|\n')).firstWhere(
        (l) => l.trim().isNotEmpty,
        orElse: () => '',
      );
  final tabs = firstLine.split('\t').length - 1;
  final commas = firstLine.split(',').length - 1;
  return tabs > commas ? '\t' : ',';
}

/// One team as the spreadsheet describes it. Institution is still a *name*
/// here, not an id - matching it against the institution list (or creating
/// it) is the import service's job.
class TeamCsvRow {
  const TeamCsvRow({
    required this.reference,
    required this.speakerNames,
    required this.lineNumber,
    this.institutionName,
    this.type = TeamType.normal,
    this.useInstitutionPrefix = false,
  });

  final String reference;
  final String? institutionName;
  final List<String> speakerNames;
  final TeamType type;
  final bool useInstitutionPrefix;

  /// 1-based position among the paste's non-empty lines, counting the header,
  /// so an error message can point at the row the admin is looking at.
  ///
  /// Blank lines are dropped before numbering, so a paste with blank rows in
  /// the middle will report numbers that run lower than the spreadsheet's own
  /// row numbers from that point on. Left as-is deliberately: interior blank
  /// rows are rare, and tracking original offsets through the parser to fix a
  /// cosmetic off-by-N in an error message isn't worth the complexity.
  final int lineNumber;

  /// What the team will be called once imported, for the preview list.
  String get displayName =>
      useInstitutionPrefix && (institutionName?.trim().isNotEmpty ?? false)
          ? '${institutionName!.trim()} $reference'
          : reference;
}

class TeamCsvParseResult {
  const TeamCsvParseResult({
    required this.rows,
    required this.errors,
    required this.warnings,
  });

  /// Rows that are safe to import. A row with an error is not in here.
  final List<TeamCsvRow> rows;

  /// Problems that stopped a row (or the whole paste) from being usable.
  final List<String> errors;

  /// Things worth saying out loud that don't block the import.
  final List<String> warnings;

  bool get isEmpty => rows.isEmpty;
  bool get hasErrors => errors.isNotEmpty;
  bool get hasWarnings => warnings.isNotEmpty;

  /// Every institution named across the accepted rows, in first-seen order.
  /// The import service uses this to work out which institutions it has to
  /// create before it can write any teams.
  List<String> get institutionNames {
    final seen = <String>[];
    for (final row in rows) {
      final name = row.institutionName?.trim();
      if (name == null || name.isEmpty) continue;
      if (!seen.any((s) => s.toLowerCase() == name.toLowerCase())) seen.add(name);
    }
    return seen;
  }
}

/// Header aliases. Registration sheets come from whoever built them, so the
/// column can reasonably be called any of these. Compared case-insensitively
/// with spaces, underscores and hyphens stripped.
const _referenceAliases = {
  'team',
  'teamname',
  'name',
  'reference',
  'teamreference',
  'teamcode',
};
const _institutionAliases = {
  'institution',
  'institutionname',
  'inst',
  'school',
  'university',
  'club',
  'society',
};
const _typeAliases = {'type', 'teamtype'};
const _prefixAliases = {
  'prefix',
  'useprefix',
  'useinstitutionprefix',
  'institutionprefix',
};
const _speakersAliases = {'speakers', 'speakernames', 'members'};

String _normalizeHeader(String raw) =>
    raw.trim().toLowerCase().replaceAll(RegExp(r'[\s_\-.]'), '');

/// True for `speaker1`, `speaker 2`, `speaker_3`, `spk1`... anything that
/// normalizes to a speaker word followed by a number.
bool _isNumberedSpeaker(String normalized) =>
    RegExp(r'^(speaker|spk|s)\d+$').hasMatch(normalized);

/// Reads a pasted sheet into importable team rows.
///
/// Requires a header row - without one there's no way to tell a team column
/// from a speaker column, and guessing by position would silently import
/// speaker names as team names. Everything except the team column is
/// optional.
///
/// Two shapes of speaker column both work: one column per speaker
/// (`speaker1`, `speaker2`, ...) or a single `speakers` column holding names
/// separated by `;`, `/` or `&`. Not comma-separated, since in a real CSV
/// that would already have been split into fields.
TeamCsvParseResult parseTeamCsv(String raw, {String? delimiter}) {
  final errors = <String>[];
  final warnings = <String>[];

  if (raw.trim().isEmpty) {
    return const TeamCsvParseResult(
      rows: [],
      errors: ['Nothing to import - paste some rows first.'],
      warnings: [],
    );
  }

  final table = parseDelimited(raw, delimiter: delimiter);
  if (table.isEmpty) {
    return const TeamCsvParseResult(
      rows: [],
      errors: ['Nothing to import - paste some rows first.'],
      warnings: [],
    );
  }

  final header = table.first.map(_normalizeHeader).toList();

  var referenceCol = -1;
  var institutionCol = -1;
  var typeCol = -1;
  var prefixCol = -1;
  var speakersCol = -1;
  final numberedSpeakerCols = <int>[];

  for (var c = 0; c < header.length; c++) {
    final h = header[c];
    if (h.isEmpty) continue;
    if (referenceCol == -1 && _referenceAliases.contains(h)) {
      referenceCol = c;
    } else if (institutionCol == -1 && _institutionAliases.contains(h)) {
      institutionCol = c;
    } else if (typeCol == -1 && _typeAliases.contains(h)) {
      typeCol = c;
    } else if (prefixCol == -1 && _prefixAliases.contains(h)) {
      prefixCol = c;
    } else if (speakersCol == -1 && _speakersAliases.contains(h)) {
      speakersCol = c;
    } else if (_isNumberedSpeaker(h)) {
      numberedSpeakerCols.add(c);
    } else {
      warnings.add('Ignoring unrecognized column "${table.first[c].trim()}".');
    }
  }

  if (referenceCol == -1) {
    return TeamCsvParseResult(
      rows: const [],
      errors: [
        'No team-name column found. The first row has to be a header, and one '
            'of its columns has to be named "team" (or "team name" / '
            '"reference").',
      ],
      warnings: warnings,
    );
  }

  if (speakersCol == -1 && numberedSpeakerCols.isEmpty) {
    warnings.add(
      'No speaker columns found - teams will be imported with no speakers, '
      'and you can add them per team afterwards.',
    );
  }

  final rows = <TeamCsvRow>[];
  // Duplicate detection is case-insensitive on the *display* name, which is
  // what a person reads on a draw. "Oxford A" pasted twice is a mistake
  // worth stopping, whether or not the two rows spelled it identically.
  final seenNames = <String, int>{};

  for (var r = 1; r < table.length; r++) {
    final cells = table[r];
    final lineNumber = r + 1;

    String cell(int index) =>
        index >= 0 && index < cells.length ? cells[index].trim() : '';

    final reference = cell(referenceCol);
    if (reference.isEmpty) {
      errors.add('Line $lineNumber: no team name, row skipped.');
      continue;
    }

    final institutionName = institutionCol == -1 ? null : cell(institutionCol);

    var type = TeamType.normal;
    if (typeCol != -1) {
      final rawType = cell(typeCol);
      if (rawType.isNotEmpty) {
        final match = TeamType.values
            .where((t) => t.name.toLowerCase() == rawType.toLowerCase())
            .firstOrNull;
        if (match == null) {
          errors.add(
            'Line $lineNumber: "$rawType" is not a team type. Use normal, '
            'swing or bye.',
          );
          continue;
        }
        type = match;
      }
    }

    // Default to prefixing when an institution is named and the sheet
    // doesn't say either way: "Oxford" + "A" reading as "Oxford A" is the
    // overwhelmingly common intent, and a bare "A" on a draw is useless.
    final hasInstitution = institutionName != null && institutionName.isNotEmpty;
    var useInstitutionPrefix = hasInstitution;
    if (prefixCol != -1) {
      final rawPrefix = cell(prefixCol).toLowerCase();
      if (rawPrefix.isNotEmpty) {
        const truthy = {'true', 'yes', 'y', '1'};
        const falsy = {'false', 'no', 'n', '0'};
        if (truthy.contains(rawPrefix)) {
          useInstitutionPrefix = true;
        } else if (falsy.contains(rawPrefix)) {
          useInstitutionPrefix = false;
        } else {
          errors.add(
            'Line $lineNumber: "${cell(prefixCol)}" is not a yes/no value for '
            'the prefix column.',
          );
          continue;
        }
      }
    }
    if (useInstitutionPrefix && !hasInstitution) {
      warnings.add(
        'Line $lineNumber: prefix is on but no institution is named, so '
        '"$reference" will stand alone.',
      );
      useInstitutionPrefix = false;
    }

    final speakerNames = <String>[
      for (final c in numberedSpeakerCols)
        if (cell(c).isNotEmpty) cell(c),
      if (speakersCol != -1)
        ...cell(speakersCol)
            .split(RegExp(r'[;/&]'))
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty),
    ];

    final row = TeamCsvRow(
      reference: reference,
      institutionName: hasInstitution ? institutionName : null,
      speakerNames: speakerNames,
      type: type,
      useInstitutionPrefix: useInstitutionPrefix,
      lineNumber: lineNumber,
    );

    final key = row.displayName.toLowerCase();
    final firstSeenAt = seenNames[key];
    if (firstSeenAt != null) {
      errors.add(
        'Line $lineNumber: "${row.displayName}" duplicates line $firstSeenAt, '
        'row skipped.',
      );
      continue;
    }
    seenNames[key] = lineNumber;

    if (speakerNames.isEmpty && type == TeamType.normal) {
      warnings.add('Line $lineNumber: "${row.displayName}" has no speakers.');
    }

    rows.add(row);
  }

  if (rows.isEmpty && errors.isEmpty) {
    errors.add('The header was understood but there are no data rows below it.');
  }

  return TeamCsvParseResult(rows: rows, errors: errors, warnings: warnings);
}
