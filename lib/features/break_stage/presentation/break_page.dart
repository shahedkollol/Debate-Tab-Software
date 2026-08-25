import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/loading_view.dart';
import '../../auth/application/auth_providers.dart';
import '../../participants/application/participants_providers.dart';
import '../../participants/domain/team.dart';
import '../../tournaments/application/tournament_providers.dart';
import '../../tournaments/domain/tournament.dart';
import '../application/break_providers.dart';
import '../domain/break_category.dart';
import '../domain/bracket_generator.dart';

/// Lists a tournament's break categories. Most tournaments will have exactly
/// one, so the empty state offers to create the Open break in one tap rather
/// than making an admin fill in a form to get the obvious thing.
class BreakPage extends ConsumerWidget {
  const BreakPage({super.key, required this.tournamentId});

  final String tournamentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categoriesAsync = ref.watch(breakCategoryListProvider(tournamentId));
    final tournament = ref.watch(tournamentByIdProvider(tournamentId)).valueOrNull;
    final profile = ref.watch(currentUserProfileProvider).valueOrNull;
    final canManage = profile?.isAdminOf(tournamentId) ?? false;
    final format = tournament?.format ?? TournamentFormat.bp;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/admin/tournaments/$tournamentId'),
        ),
        title: const Text('Break & knockouts'),
      ),
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              onPressed: () => _showCategoryDialog(context, ref, format),
              icon: const Icon(Icons.add),
              label: const Text('Add category'),
            )
          : null,
      body: categoriesAsync.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView(message: 'Could not load break categories.\n$error'),
        data: (categories) {
          if (categories.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'No break categories yet.\n\nA break category decides how many teams '
                      'advance to the knockout stage, and produces the bracket they play.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    if (canManage)
                      FilledButton.icon(
                        onPressed: () => ref.read(breakRepositoryProvider).create(
                              tournamentId: tournamentId,
                              name: 'Open',
                              breakSize: BracketGenerator.validBreakSizes(format).last,
                            ),
                        icon: const Icon(Icons.emoji_events_outlined),
                        label: const Text('Create the Open break'),
                      ),
                  ],
                ),
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
            itemCount: categories.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final category = categories[index];
              return Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.emoji_events_outlined, size: 18)),
                  title: Text(category.name),
                  subtitle: Text(
                    category.isComputed
                        ? '${category.entries.length} of ${category.breakSize} seeded'
                            '${category.roundsGenerated ? " - rounds generated" : ""}'
                        : 'Break of ${category.breakSize} - not computed yet',
                  ),
                  trailing: category.warnings.isNotEmpty
                      ? Tooltip(
                          message: category.warnings.join('\n'),
                          child: Icon(
                            Icons.warning_amber_rounded,
                            color: Theme.of(context).colorScheme.error,
                          ),
                        )
                      : const Icon(Icons.chevron_right),
                  onTap: () =>
                      context.go('/admin/tournaments/$tournamentId/break/${category.id}'),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _showCategoryDialog(
    BuildContext context,
    WidgetRef ref,
    TournamentFormat format, {
    BreakCategory? existing,
  }) async {
    final teams = ref.read(teamListProvider(tournamentId)).valueOrNull ?? const <Team>[];
    final result = await showDialog<BreakCategory>(
      context: context,
      builder: (context) => BreakCategoryDialog(
        tournamentId: tournamentId,
        format: format,
        existing: existing,
        teams: teams.where((t) => t.type == TeamType.normal).toList(),
      ),
    );
    if (result == null) return;

    final repository = ref.read(breakRepositoryProvider);
    if (existing == null) {
      await repository.create(
        tournamentId: tournamentId,
        name: result.name,
        breakSize: result.breakSize,
        eligibleTeamIds: result.eligibleTeamIds,
      );
    } else {
      await repository.update(result);
    }
  }
}

/// Shared by the list page (create) and the detail page (edit). Returns an
/// unsaved BreakCategory rather than writing itself, so both callers decide
/// whether that means create or update.
class BreakCategoryDialog extends StatefulWidget {
  const BreakCategoryDialog({
    super.key,
    required this.tournamentId,
    required this.format,
    required this.teams,
    this.existing,
  });

  final String tournamentId;
  final TournamentFormat format;
  final List<Team> teams;
  final BreakCategory? existing;

  @override
  State<BreakCategoryDialog> createState() => _BreakCategoryDialogState();
}

class _BreakCategoryDialogState extends State<BreakCategoryDialog> {
  late final TextEditingController _nameController =
      TextEditingController(text: widget.existing?.name ?? '');
  late int _breakSize = widget.existing?.breakSize ??
      BracketGenerator.validBreakSizes(widget.format).last;
  late Set<String> _eligible = {...?widget.existing?.eligibleTeamIds};
  late bool _restricted = _eligible.isNotEmpty;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sizes = BracketGenerator.validBreakSizes(widget.format);
    return AlertDialog(
      title: Text(widget.existing == null ? 'Add break category' : 'Edit break category'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Category name',
                  hintText: 'Open, ESL, Novice...',
                ),
              ),
              const SizedBox(height: 16),
              // Only sizes that fold cleanly are offered - see
              // BracketGenerator.isValidBreakSize for why a 12-team BP break
              // isn't in this list.
              DropdownButtonFormField<int>(
                initialValue: sizes.contains(_breakSize) ? _breakSize : sizes.last,
                decoration: InputDecoration(
                  labelText: 'Break size',
                  helperText: '${widget.format.short} brackets that fold with no byes',
                ),
                items: [
                  for (final size in sizes)
                    DropdownMenuItem(
                      value: size,
                      child: Text(
                        '$size teams - '
                        '${BracketGenerator.roundNameFor(size ~/ widget.format.teamsPerRoom)} first',
                      ),
                    ),
                ],
                onChanged: (value) => setState(() => _breakSize = value ?? _breakSize),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Restrict to selected teams'),
                subtitle: const Text('Off means every team is eligible (an Open break)'),
                value: _restricted,
                onChanged: (value) => setState(() {
                  _restricted = value;
                  if (!value) _eligible = {};
                }),
              ),
              if (_restricted)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 240),
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final team in widget.teams)
                        CheckboxListTile(
                          dense: true,
                          title: Text(team.reference),
                          value: _eligible.contains(team.id),
                          onChanged: (checked) => setState(() {
                            if (checked == true) {
                              _eligible.add(team.id);
                            } else {
                              _eligible.remove(team.id);
                            }
                          }),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final name = _nameController.text.trim();
            if (name.isEmpty) return;
            final base = widget.existing;
            Navigator.of(context).pop(
              base == null
                  ? BreakCategory(
                      id: '',
                      tournamentId: widget.tournamentId,
                      name: name,
                      breakSize: _breakSize,
                      eligibleTeamIds: _eligible,
                    )
                  : base.copyWith(
                      name: name,
                      breakSize: _breakSize,
                      eligibleTeamIds: _eligible,
                    ),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
