import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/loading_view.dart';
import '../../auth/application/auth_providers.dart';
import '../application/participants_providers.dart';
import '../domain/institution.dart';
import '../domain/team.dart';
import '../domain/team_csv.dart';

class ParticipantsPage extends StatelessWidget {
  const ParticipantsPage({super.key, required this.tournamentId});

  final String tournamentId;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => context.go('/admin/tournaments/$tournamentId'),
          ),
          title: const Text('Participants'),
          bottom: const TabBar(tabs: [Tab(text: 'Teams'), Tab(text: 'Institutions')]),
        ),
        body: TabBarView(
          children: [
            _TeamsTab(tournamentId: tournamentId),
            const _InstitutionsTab(),
          ],
        ),
      ),
    );
  }
}

class _TeamsTab extends ConsumerWidget {
  const _TeamsTab({required this.tournamentId});

  final String tournamentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final teamsAsync = ref.watch(teamListProvider(tournamentId));
    final institutionsById = {
      for (final i in ref.watch(institutionListProvider).valueOrNull ?? <Institution>[]) i.id: i,
    };
    final profile = ref.watch(currentUserProfileProvider).valueOrNull;
    // Same client-side-only convenience check as the dashboard - the real
    // gate is firestore.rules' isAdminOfTournamentRef, which would reject
    // the write anyway even if someone bypassed this by editing the URL.
    final canManage = profile?.isAdminOf(tournamentId) ?? false;

    return Scaffold(
      floatingActionButton: canManage
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                FloatingActionButton.extended(
                  heroTag: 'import-teams',
                  onPressed: () => _showImportDialog(context, ref, tournamentId),
                  icon: const Icon(Icons.upload_file),
                  label: const Text('Import CSV'),
                ),
                const SizedBox(height: 12),
                FloatingActionButton.extended(
                  heroTag: 'add-team',
                  onPressed: () =>
                      context.go('/admin/tournaments/$tournamentId/participants/teams/new'),
                  icon: const Icon(Icons.add),
                  label: const Text('Add team'),
                ),
              ],
            )
          : null,
      body: teamsAsync.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView(message: 'Could not load teams.\n$error'),
        data: (teams) {
          if (teams.isEmpty) {
            return const Center(child: Text('No teams yet. Add one to get started.'));
          }
          return ListView.separated(
            // Deeper bottom inset than the other lists: two stacked FABs sit
            // over this one, and the last team has to stay tappable.
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 152),
            itemCount: teams.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final team = teams[index];
              final institutionName = team.institutionId != null
                  ? institutionsById[team.institutionId]?.name
                  : null;
              final displayName = team.useInstitutionPrefix && institutionName != null
                  ? '$institutionName ${team.reference}'
                  : team.reference;
              return Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  title: Text(displayName),
                  subtitle: Text(
                    team.speakers.isEmpty
                        ? 'No speakers added'
                        : team.speakers.map((s) => s.name).join(', '),
                  ),
                  trailing: team.type == TeamType.normal ? null : Chip(label: Text(team.type.label)),
                  onTap: canManage
                      ? () => context.go(
                            '/admin/tournaments/$tournamentId/participants/teams/${team.id}/edit',
                          )
                      : null,
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _InstitutionsTab extends ConsumerWidget {
  const _InstitutionsTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final institutionsAsync = ref.watch(institutionListProvider);

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showInstitutionDialog(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Add institution'),
      ),
      body: institutionsAsync.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView(message: 'Could not load institutions.\n$error'),
        data: (institutions) {
          if (institutions.isEmpty) {
            return const Center(
              child: Text('No institutions yet. Add one to get started.'),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
            itemCount: institutions.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final institution = institutions[index];
              return Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  title: Text(institution.name),
                  subtitle: Text(institution.code),
                  onTap: () => _showInstitutionDialog(context, ref, existing: institution),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _showInstitutionDialog(
    BuildContext context,
    WidgetRef ref, {
    Institution? existing,
  }) async {
    final nameController = TextEditingController(text: existing?.name ?? '');
    final codeController = TextEditingController(text: existing?.code ?? '');
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(existing == null ? 'Add institution' : 'Edit institution'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: nameController,
                decoration: const InputDecoration(labelText: 'Name'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter a name' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: codeController,
                decoration: const InputDecoration(
                  labelText: 'Code',
                  helperText: 'Short form, e.g. "Oxford"',
                ),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter a code' : null,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) Navigator.of(context).pop(true);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (saved != true) return;

    final repository = ref.read(institutionRepositoryProvider);
    if (existing == null) {
      await repository.create(name: nameController.text.trim(), code: codeController.text.trim());
    } else {
      await repository.update(
        existing.copyWith(name: nameController.text.trim(), code: codeController.text.trim()),
      );
    }
  }
}

Future<void> _showImportDialog(
  BuildContext context,
  WidgetRef ref,
  String tournamentId,
) {
  return showDialog<void>(
    context: context,
    // Not dismissible by tapping outside: someone who has pasted a hundred
    // rows should not lose them to a stray tap on the scrim.
    barrierDismissible: false,
    builder: (context) => _ImportTeamsDialog(tournamentId: tournamentId),
  );
}

/// Paste-a-spreadsheet team import.
///
/// Paste rather than file-pick on purpose: a file picker needs a plugin per
/// platform and, on web, still ends up asking the user to find a file they
/// already have open in a browser tab. Copying a block of cells out of Google
/// Sheets and pasting it here works identically everywhere, and tab-separated
/// text from a spreadsheet is handled by the parser's delimiter detection.
///
/// The parse is re-run on every keystroke and shown as a preview, so the
/// admin sees what will be created *before* anything is written. Nothing
/// reaches Firestore until they press Import.
class _ImportTeamsDialog extends ConsumerStatefulWidget {
  const _ImportTeamsDialog({required this.tournamentId});

  final String tournamentId;

  @override
  ConsumerState<_ImportTeamsDialog> createState() => _ImportTeamsDialogState();
}

class _ImportTeamsDialogState extends ConsumerState<_ImportTeamsDialog> {
  final _controller = TextEditingController();
  TeamCsvParseResult? _parsed;
  bool _importing = false;
  String? _failure;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _reparse() {
    final raw = _controller.text;
    setState(() {
      // An empty box is the starting state, not an error - don't show the
      // "nothing to import" complaint before they've typed anything.
      _parsed = raw.trim().isEmpty ? null : parseTeamCsv(raw);
      _failure = null;
    });
  }

  Future<void> _import() async {
    final parsed = _parsed;
    if (parsed == null || parsed.isEmpty) return;

    setState(() {
      _importing = true;
      _failure = null;
    });

    try {
      final outcome = await ref.read(teamImportServiceProvider).import(
            tournamentId: widget.tournamentId,
            result: parsed,
            existingInstitutions:
                ref.read(institutionListProvider).valueOrNull ?? const <Institution>[],
          );
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(outcome.summary)),
      );
    } catch (error) {
      if (!mounted) return;
      // Teams are written one at a time, so a mid-way failure leaves the
      // earlier ones in place. Say so rather than implying nothing happened -
      // the admin needs to know to check the list before retrying.
      setState(() {
        _importing = false;
        _failure = 'Import stopped partway through: $error\n'
            'Some teams may already have been created - check the list before '
            'importing again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final parsed = _parsed;

    return AlertDialog(
      title: const Text('Import teams'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Paste rows from a spreadsheet. The first row has to be a '
                'header naming the columns.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              const _ImportFormatHelp(),
              const SizedBox(height: 12),
              TextField(
                controller: _controller,
                onChanged: (_) => _reparse(),
                enabled: !_importing,
                minLines: 6,
                maxLines: 10,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: 'team,institution,speaker1,speaker2\n'
                      'A,Oxford,Ada Lovelace,Alan Turing',
                  hintStyle: TextStyle(fontFamily: 'monospace', fontSize: 13),
                ),
              ),
              if (parsed != null) ...[
                const SizedBox(height: 16),
                _ImportPreview(parsed: parsed),
              ],
              if (_failure != null) ...[
                const SizedBox(height: 16),
                Text(
                  _failure!,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.error),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _importing ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed:
              _importing || parsed == null || parsed.isEmpty ? null : _import,
          child: _importing
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(
                  parsed == null || parsed.isEmpty
                      ? 'Import'
                      : 'Import ${parsed.rows.length} team'
                          '${parsed.rows.length == 1 ? '' : 's'}',
                ),
        ),
      ],
    );
  }
}

class _ImportFormatHelp extends StatelessWidget {
  const _ImportFormatHelp();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Theme(
      // Strip the divider lines so this reads as inline help rather than as
      // another section of the form.
      data: theme.copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: EdgeInsets.zero,
        title: Text('Which columns?', style: theme.textTheme.bodySmall),
        children: [
          DefaultTextStyle(
            style: theme.textTheme.bodySmall ?? const TextStyle(),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('team - required. The team\'s own name, e.g. "A".'),
                SizedBox(height: 4),
                Text('institution - optional. Matched against existing '
                    'institutions by name or code; created if new.'),
                SizedBox(height: 4),
                Text('speaker1, speaker2, ... - optional, one column each. Or a '
                    'single "speakers" column with names split by ; / or &.'),
                SizedBox(height: 4),
                Text('type - optional: normal, swing or bye. Defaults to '
                    'normal.'),
                SizedBox(height: 4),
                Text('prefix - optional yes/no. Whether the institution name '
                    'goes in front of the team name. Defaults to yes when an '
                    'institution is given.'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ImportPreview extends StatelessWidget {
  const _ImportPreview({required this.parsed});

  final TeamCsvParseResult parsed;

  /// Long pastes get truncated in the preview - the counts above it are the
  /// number that matters, and a 200-row list inside a dialog is unreadable.
  static const _maxPreviewRows = 8;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final shown = parsed.rows.take(_maxPreviewRows).toList();
    final hidden = parsed.rows.length - shown.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          parsed.isEmpty
              ? 'Nothing importable yet.'
              : '${parsed.rows.length} team(s) ready to import.',
          style: theme.textTheme.titleSmall,
        ),
        if (shown.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final row in shown)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      children: [
                        Expanded(child: Text(row.displayName)),
                        if (row.type != TeamType.normal)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: Text(
                              row.type.label,
                              style: theme.textTheme.labelSmall,
                            ),
                          ),
                        Text(
                          row.speakerNames.isEmpty
                              ? 'no speakers'
                              : row.speakerNames.join(', '),
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                if (hidden > 0)
                  Text(
                    '... and $hidden more',
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
          ),
        ],
        // Errors are per-row and non-fatal to the rest of the import: the
        // listed rows are skipped, everything else still goes in. Showing
        // both lists at once is what lets the admin decide whether that's
        // acceptable or whether to fix the sheet and start over.
        if (parsed.hasErrors) ...[
          const SizedBox(height: 12),
          _IssueList(
            title: 'Skipped',
            issues: parsed.errors,
            color: scheme.error,
          ),
        ],
        if (parsed.hasWarnings) ...[
          const SizedBox(height: 12),
          _IssueList(
            title: 'Worth checking',
            issues: parsed.warnings,
            color: scheme.onSurfaceVariant,
          ),
        ],
      ],
    );
  }
}

class _IssueList extends StatelessWidget {
  const _IssueList({
    required this.title,
    required this.issues,
    required this.color,
  });

  final String title;
  final List<String> issues;
  final Color color;

  static const _maxShown = 6;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shown = issues.take(_maxShown).toList();
    final hidden = issues.length - shown.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$title (${issues.length})',
          style: theme.textTheme.labelLarge?.copyWith(color: color),
        ),
        const SizedBox(height: 4),
        for (final issue in shown)
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Text(
              '- $issue',
              style: theme.textTheme.bodySmall?.copyWith(color: color),
            ),
          ),
        if (hidden > 0)
          Text(
            '- ... and $hidden more',
            style: theme.textTheme.bodySmall?.copyWith(color: color),
          ),
      ],
    );
  }
}
