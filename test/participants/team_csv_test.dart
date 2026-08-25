import 'package:debate_tab_app/features/participants/domain/team.dart';
import 'package:debate_tab_app/features/participants/domain/team_csv.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseDelimited', () {
    test('splits a plain comma-separated grid', () {
      expect(
        parseDelimited('a,b,c\n1,2,3'),
        [
          ['a', 'b', 'c'],
          ['1', '2', '3'],
        ],
      );
    });

    test('keeps a comma inside a quoted field', () {
      expect(
        parseDelimited('team,speakers\nA,"Ada, Alan"'),
        [
          ['team', 'speakers'],
          ['A', 'Ada, Alan'],
        ],
      );
    });

    test('a doubled quote inside a quoted field is one literal quote', () {
      expect(
        parseDelimited('name\n"The ""Best"" Team"'),
        [
          ['name'],
          ['The "Best" Team'],
        ],
      );
    });

    test('a newline inside quotes does not end the row', () {
      final rows = parseDelimited('team,note\nA,"line one\nline two"');
      expect(rows, hasLength(2));
      expect(rows[1][1], 'line one\nline two');
    });

    test('handles CRLF and lone-CR line endings', () {
      expect(parseDelimited('a,b\r\n1,2'), [
        ['a', 'b'],
        ['1', '2'],
      ]);
      expect(parseDelimited('a,b\r1,2'), [
        ['a', 'b'],
        ['1', '2'],
      ]);
    });

    test('a trailing newline does not add an empty row', () {
      expect(parseDelimited('a,b\n1,2\n'), hasLength(2));
    });

    test('blank lines in the middle are dropped', () {
      expect(parseDelimited('a,b\n\n1,2\n\n\n3,4'), hasLength(3));
    });

    test('an empty field between delimiters is preserved', () {
      expect(parseDelimited('a,,c'), [
        ['a', '', 'c'],
      ]);
    });

    test('an unterminated quote takes the rest of the text rather than throwing', () {
      // Malformed input from a hand-edited sheet. Better to produce something
      // validation can complain about than to blow up on the paste.
      final rows = parseDelimited('team\n"A');
      expect(rows, hasLength(2));
      expect(rows[1].single, 'A');
    });

    test('detects tab-separated text, as pasted out of a spreadsheet', () {
      expect(detectDelimiter('team\tinstitution\tspeaker1'), '\t');
      expect(detectDelimiter('team,institution,speaker1'), ',');
      expect(
        parseDelimited('team\tinstitution\nA\tOxford'),
        [
          ['team', 'institution'],
          ['A', 'Oxford'],
        ],
      );
    });

    test('a comma inside a tab-separated field is not a delimiter', () {
      // The whole reason detection matters: "Smith, Jones" in a tab-pasted
      // sheet must stay one cell.
      final rows = parseDelimited('team\tspeakers\nA\tSmith, Jones');
      expect(rows[1][1], 'Smith, Jones');
    });

    test('an explicit delimiter overrides detection', () {
      expect(parseDelimited('a;b', delimiter: ';'), [
        ['a', 'b'],
      ]);
    });
  });

  group('parseTeamCsv headers', () {
    test('reads team, institution and numbered speaker columns', () {
      final result = parseTeamCsv(
        'team,institution,speaker1,speaker2\n'
        'A,Oxford,Ada Lovelace,Alan Turing',
      );

      expect(result.hasErrors, isFalse);
      final row = result.rows.single;
      expect(row.reference, 'A');
      expect(row.institutionName, 'Oxford');
      expect(row.speakerNames, ['Ada Lovelace', 'Alan Turing']);
      expect(row.type, TeamType.normal);
    });

    test('accepts the common aliases for the team column', () {
      for (final header in ['team', 'Team Name', 'reference', 'TEAM_CODE', 'name']) {
        final result = parseTeamCsv('$header\nA');
        expect(result.rows.single.reference, 'A', reason: 'header "$header"');
      }
    });

    test('accepts the common aliases for the institution column', () {
      for (final header in ['institution', 'School', 'university', 'inst']) {
        final result = parseTeamCsv('team,$header\nA,Oxford');
        expect(result.rows.single.institutionName, 'Oxford', reason: 'header "$header"');
      }
    });

    test('header matching ignores case, spaces, underscores and hyphens', () {
      final result = parseTeamCsv('  TEAM  , Institution Name ,speaker_1\nA,Oxford,Ada');
      final row = result.rows.single;
      expect(row.reference, 'A');
      expect(row.institutionName, 'Oxford');
      expect(row.speakerNames, ['Ada']);
    });

    test('refuses the whole paste when there is no team column', () {
      // Guessing by position would silently import speaker names as team
      // names, which is worse than refusing.
      final result = parseTeamCsv('institution,speaker1\nOxford,Ada');
      expect(result.rows, isEmpty);
      expect(result.hasErrors, isTrue);
      expect(result.errors.single, contains('No team-name column'));
    });

    test('an unrecognized column is ignored with a warning, not an error', () {
      final result = parseTeamCsv('team,email\nA,a@example.com');
      expect(result.rows, hasLength(1));
      expect(result.hasErrors, isFalse);
      expect(result.warnings.any((w) => w.contains('email')), isTrue);
    });

    test('warns when there are no speaker columns at all', () {
      final result = parseTeamCsv('team,institution\nA,Oxford');
      expect(result.rows, hasLength(1));
      expect(result.warnings.any((w) => w.contains('No speaker columns')), isTrue);
    });

    test('a header with no rows under it is an error, not a silent no-op', () {
      final result = parseTeamCsv('team,institution');
      expect(result.rows, isEmpty);
      expect(result.errors.single, contains('no data rows'));
    });

    test('empty input asks for rows rather than complaining about the header', () {
      expect(parseTeamCsv('').errors.single, contains('Nothing to import'));
      expect(parseTeamCsv('   \n  ').errors.single, contains('Nothing to import'));
    });
  });

  group('parseTeamCsv speakers', () {
    test('a single speakers column splits on semicolon, slash and ampersand', () {
      final result = parseTeamCsv(
        'team,speakers\n'
        'A,Ada; Alan\n'
        'B,Grace / Katherine\n'
        'C,Edsger & Tony',
      );

      expect(result.rows.map((r) => r.speakerNames), [
        ['Ada', 'Alan'],
        ['Grace', 'Katherine'],
        ['Edsger', 'Tony'],
      ]);
    });

    test('numbered speaker columns keep their column order', () {
      final result = parseTeamCsv('team,speaker1,speaker2,speaker3\nA,One,Two,Three');
      expect(result.rows.single.speakerNames, ['One', 'Two', 'Three']);
    });

    test('a blank speaker cell is skipped rather than imported as an empty name', () {
      final result = parseTeamCsv('team,speaker1,speaker2,speaker3\nA,One,,Three');
      expect(result.rows.single.speakerNames, ['One', 'Three']);
    });

    test('a team with no speakers is imported, with a warning', () {
      final result = parseTeamCsv('team,speaker1\nA,');
      expect(result.rows.single.speakerNames, isEmpty);
      expect(result.warnings.any((w) => w.contains('no speakers')), isTrue);
    });

    test('a swing team with no speakers is not warned about', () {
      // Swing teams frequently have no registered speakers - warning about it
      // every time would train the admin to ignore the warnings list.
      final result = parseTeamCsv('team,type,speaker1\nSwing 1,swing,');
      expect(result.rows.single.type, TeamType.swing);
      expect(result.warnings.any((w) => w.contains('no speakers')), isFalse);
    });
  });

  group('parseTeamCsv type and prefix', () {
    test('reads normal, swing and bye', () {
      final result = parseTeamCsv(
        'team,type\nA,normal\nB,swing\nC,bye',
      );
      expect(result.rows.map((r) => r.type), [
        TeamType.normal,
        TeamType.swing,
        TeamType.bye,
      ]);
    });

    test('type matching is case-insensitive', () {
      expect(parseTeamCsv('team,type\nA,Swing').rows.single.type, TeamType.swing);
    });

    test('a blank type falls back to normal', () {
      expect(parseTeamCsv('team,type\nA,').rows.single.type, TeamType.normal);
    });

    test('an unknown type skips the row and names the valid values', () {
      final result = parseTeamCsv('team,type\nA,composite');
      expect(result.rows, isEmpty);
      expect(result.errors.single, contains('not a team type'));
      expect(result.errors.single, contains('swing'));
    });

    test('prefix defaults to on when an institution is named', () {
      final row = parseTeamCsv('team,institution\nA,Oxford').rows.single;
      expect(row.useInstitutionPrefix, isTrue);
      expect(row.displayName, 'Oxford A');
    });

    test('prefix defaults to off when no institution is named', () {
      final row = parseTeamCsv('team\nOxford A').rows.single;
      expect(row.useInstitutionPrefix, isFalse);
      expect(row.displayName, 'Oxford A');
    });

    test('an explicit prefix column overrides the default either way', () {
      final off = parseTeamCsv('team,institution,prefix\nOxford A,Oxford,no').rows.single;
      expect(off.useInstitutionPrefix, isFalse);
      expect(off.displayName, 'Oxford A');

      final on = parseTeamCsv('team,institution,prefix\nA,Oxford,yes').rows.single;
      expect(on.useInstitutionPrefix, isTrue);
      expect(on.displayName, 'Oxford A');
    });

    test('accepts yes/no, true/false, y/n and 1/0', () {
      for (final truthy in ['yes', 'TRUE', 'y', '1']) {
        expect(
          parseTeamCsv('team,institution,prefix\nA,Oxford,$truthy').rows.single
              .useInstitutionPrefix,
          isTrue,
          reason: truthy,
        );
      }
      for (final falsy in ['no', 'False', 'n', '0']) {
        expect(
          parseTeamCsv('team,institution,prefix\nA,Oxford,$falsy').rows.single
              .useInstitutionPrefix,
          isFalse,
          reason: falsy,
        );
      }
    });

    test('an unreadable prefix value skips the row', () {
      final result = parseTeamCsv('team,institution,prefix\nA,Oxford,maybe');
      expect(result.rows, isEmpty);
      expect(result.errors.single, contains('not a yes/no value'));
    });

    test('prefix on with no institution is downgraded with a warning', () {
      final result = parseTeamCsv('team,institution,prefix\nA,,yes');
      expect(result.rows.single.useInstitutionPrefix, isFalse);
      expect(result.warnings.any((w) => w.contains('prefix is on but no institution')), isTrue);
    });
  });

  group('parseTeamCsv validation', () {
    test('a row with no team name is skipped, naming its line', () {
      final result = parseTeamCsv('team,institution\n,Oxford\nB,Cambridge');
      expect(result.rows.map((r) => r.reference), ['B']);
      expect(result.errors.single, contains('Line 2'));
      expect(result.errors.single, contains('no team name'));
    });

    test('line numbers count the header, so the first data row is line 2', () {
      final result = parseTeamCsv('team,institution\nA,Oxford\n,Cambridge\nC,Durham');
      expect(result.rows.map((r) => r.reference), ['A', 'C']);
      expect(result.errors.single, contains('Line 3'));
    });

    test('a row that is entirely empty is dropped, not reported as nameless', () {
      // A lone "," is what a spreadsheet emits for a touched-then-cleared row.
      // Complaining about it would mean every export with a stray blank row
      // arrives with errors the admin can do nothing useful about.
      final result = parseTeamCsv('team,institution\nA,Oxford\n,\nB,Cambridge');
      expect(result.rows.map((r) => r.reference), ['A', 'B']);
      expect(result.hasErrors, isFalse);
    });

    test('blank lines are dropped before numbering, so numbers can run low', () {
      // Documented limitation rather than desired behaviour: the blank line
      // means this error says line 3 where the spreadsheet would call it 4.
      final result = parseTeamCsv('team,institution\nA,Oxford\n\n,Durham');
      expect(result.errors.single, contains('Line 3'));
    });

    test('a duplicate team is skipped and points at the first occurrence', () {
      final result = parseTeamCsv('team,institution\nA,Oxford\nA,Oxford');
      expect(result.rows, hasLength(1));
      expect(result.errors.single, contains('duplicates line 2'));
    });

    test('duplicate detection is on the display name, case-insensitively', () {
      final result = parseTeamCsv('team,institution\nA,Oxford\na,oxford');
      expect(result.rows, hasLength(1));
      expect(result.errors.single, contains('duplicates'));
    });

    test('the same team name under different institutions is not a duplicate', () {
      // "A" from Oxford and "A" from Cambridge are two different teams once
      // the prefix is applied - which is exactly why the check is on the
      // display name and not the bare reference.
      final result = parseTeamCsv('team,institution\nA,Oxford\nA,Cambridge');
      expect(result.rows, hasLength(2));
      expect(result.hasErrors, isFalse);
    });

    test('a bad row does not stop the good rows around it', () {
      final result = parseTeamCsv(
        'team,type\n'
        'A,normal\n'
        'B,composite\n'
        'C,swing',
      );
      expect(result.rows.map((r) => r.reference), ['A', 'C']);
      expect(result.errors, hasLength(1));
    });

    test('cells are trimmed', () {
      final row = parseTeamCsv('team,institution,speaker1\n  A  ,  Oxford  ,  Ada  ').rows.single;
      expect(row.reference, 'A');
      expect(row.institutionName, 'Oxford');
      expect(row.speakerNames, ['Ada']);
    });

    test('a row with fewer cells than the header is padded, not an error', () {
      // Spreadsheets routinely emit short rows when trailing cells are empty.
      final result = parseTeamCsv('team,institution,speaker1,speaker2\nA,Oxford');
      expect(result.hasErrors, isFalse);
      final row = result.rows.single;
      expect(row.institutionName, 'Oxford');
      expect(row.speakerNames, isEmpty);
    });
  });

  group('institutionNames', () {
    test('lists each institution once, in first-seen order', () {
      final result = parseTeamCsv(
        'team,institution\n'
        'A,Oxford\n'
        'B,Cambridge\n'
        'C,Oxford',
      );
      expect(result.institutionNames, ['Oxford', 'Cambridge']);
    });

    test('deduplicates case-insensitively, keeping the first spelling', () {
      final result = parseTeamCsv('team,institution\nA,Oxford\nB,oxford');
      expect(result.institutionNames, ['Oxford']);
    });

    test('rows with no institution contribute nothing', () {
      final result = parseTeamCsv('team,institution\nA,\nB,Oxford');
      expect(result.institutionNames, ['Oxford']);
    });

    test('a skipped row does not contribute its institution', () {
      // The row isn't being imported, so creating its institution would leave
      // an orphan behind.
      final result = parseTeamCsv('team,institution,type\nA,Oxford,composite\nB,Cambridge,normal');
      expect(result.institutionNames, ['Cambridge']);
    });
  });

  test('a realistic pasted sheet parses end to end', () {
    final result = parseTeamCsv(
      'Team,Institution,Speaker 1,Speaker 2,Type\n'
      'A,Oxford,"Lovelace, Ada",Alan Turing,normal\n'
      'B,Oxford,Grace Hopper,Katherine Johnson,\n'
      'A,Cambridge,Edsger Dijkstra,Tony Hoare,normal\n'
      'Swing,,,,swing\n',
    );

    expect(result.hasErrors, isFalse);
    expect(result.rows.map((r) => r.displayName), [
      'Oxford A',
      'Oxford B',
      'Cambridge A',
      'Swing',
    ]);
    expect(result.rows.first.speakerNames, ['Lovelace, Ada', 'Alan Turing']);
    expect(result.rows.last.type, TeamType.swing);
    expect(result.institutionNames, ['Oxford', 'Cambridge']);
  });
}
