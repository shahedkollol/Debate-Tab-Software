import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../participants/application/participants_providers.dart';
import '../application/adjudicator_providers.dart';
import '../domain/adjudicator.dart';

class AdjudicatorFormPage extends ConsumerStatefulWidget {
  const AdjudicatorFormPage({super.key, required this.tournamentId, this.adjudicatorId});

  final String tournamentId;

  /// Null when creating, set when editing an existing adjudicator.
  final String? adjudicatorId;

  bool get isEditing => adjudicatorId != null;

  @override
  ConsumerState<AdjudicatorFormPage> createState() => _AdjudicatorFormPageState();
}

class _AdjudicatorFormPageState extends ConsumerState<AdjudicatorFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _scoreController = TextEditingController(text: '5.0');

  String? _institutionId;
  bool _independent = false;
  bool _chairEligible = true;
  Set<String> _conflictTeamIds = {};
  Set<String> _conflictInstitutionIds = {};
  Set<String> _conflictAdjudicatorIds = {};

  bool _hasLoadedExisting = false;
  bool _isSaving = false;
  Adjudicator? _loaded;

  @override
  void dispose() {
    _nameController.dispose();
    _scoreController.dispose();
    super.dispose();
  }

  void _prefillFrom(Adjudicator adjudicator) {
    if (_hasLoadedExisting) return;
    _hasLoadedExisting = true;
    _loaded = adjudicator;
    _nameController.text = adjudicator.name;
    _scoreController.text = adjudicator.testScore.toString();
    setState(() {
      _institutionId = adjudicator.institutionId;
      _independent = adjudicator.independent;
      _chairEligible = adjudicator.chairEligible;
      _conflictTeamIds = adjudicator.conflicts.teamIds.toSet();
      _conflictInstitutionIds = adjudicator.conflicts.institutionIds.toSet();
      _conflictAdjudicatorIds = adjudicator.conflicts.adjudicatorIds.toSet();
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);

    final conflicts = AdjudicatorConflicts(
      teamIds: _conflictTeamIds.toList(),
      institutionIds: _conflictInstitutionIds.toList(),
      adjudicatorIds: _conflictAdjudicatorIds.toList(),
    );
    final repository = ref.read(adjudicatorRepositoryProvider);

    try {
      if (widget.isEditing) {
        await repository.update(
          _loaded!.copyWith(
            name: _nameController.text.trim(),
            institutionId: _institutionId,
            clearInstitution: _institutionId == null,
            testScore: double.tryParse(_scoreController.text) ?? 0,
            independent: _independent,
            chairEligible: _chairEligible,
            conflicts: conflicts,
          ),
        );
      } else {
        await repository.create(
          Adjudicator(
            id: '',
            tournamentRef: widget.tournamentId,
            name: _nameController.text.trim(),
            institutionId: _institutionId,
            testScore: double.tryParse(_scoreController.text) ?? 0,
            independent: _independent,
            chairEligible: _chairEligible,
            conflicts: conflicts,
          ),
        );
      }
      if (mounted) {
        context.go('/admin/tournaments/${widget.tournamentId}/adjudicators');
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isEditing) {
      ref.listen(adjudicatorListProvider(widget.tournamentId), (previous, next) {
        next.whenData((adjudicators) {
          Adjudicator? match;
          for (final a in adjudicators) {
            if (a.id == widget.adjudicatorId) {
              match = a;
              break;
            }
          }
          if (match != null) _prefillFrom(match);
        });
      });
    }

    final institutionsAsync = ref.watch(institutionListProvider);
    final teamsAsync = ref.watch(teamListProvider(widget.tournamentId));
    final adjudicatorsAsync = ref.watch(adjudicatorListProvider(widget.tournamentId));

    return Scaffold(
      appBar: AppBar(title: Text(widget.isEditing ? 'Edit adjudicator' : 'New adjudicator')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: _nameController,
                    decoration: const InputDecoration(labelText: 'Name'),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter a name' : null,
                  ),
                  const SizedBox(height: 12),
                  institutionsAsync.when(
                    loading: () => const LinearProgressIndicator(),
                    error: (_, __) => const Text('Could not load institutions'),
                    data: (institutions) => DropdownButtonFormField<String?>(
                      initialValue: _institutionId,
                      decoration: const InputDecoration(labelText: 'Institution (optional)'),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('None')),
                        ...institutions.map(
                          (i) => DropdownMenuItem(value: i.id, child: Text(i.name)),
                        ),
                      ],
                      onChanged: (value) => setState(() => _institutionId = value),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _scoreController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Test score',
                      helperText: 'Baseline strength used later by adjudicator allocation',
                    ),
                    validator: (v) =>
                        (double.tryParse(v ?? '') == null) ? 'Enter a number' : null,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Independent'),
                    subtitle: const Text('Not affiliated with a competing institution'),
                    value: _independent,
                    onChanged: (value) => setState(() => _independent = value),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Chair-eligible'),
                    subtitle: const Text('Can chair a panel, not just sit as a panellist'),
                    value: _chairEligible,
                    onChanged: (value) => setState(() => _chairEligible = value),
                  ),
                  const SizedBox(height: 20),
                  Text('Conflicts', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 4),
                  Text(
                    'This adjudicator will never be placed with these teams, institutions, '
                    'or fellow adjudicators.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  Text('Team conflicts', style: Theme.of(context).textTheme.labelMedium),
                  const SizedBox(height: 6),
                  teamsAsync.when(
                    loading: () => const LinearProgressIndicator(),
                    error: (_, __) => const Text('Could not load teams'),
                    data: (teams) => Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: teams
                          .map(
                            (t) => FilterChip(
                              label: Text(t.reference),
                              selected: _conflictTeamIds.contains(t.id),
                              onSelected: (selected) => setState(() {
                                selected
                                    ? _conflictTeamIds.add(t.id)
                                    : _conflictTeamIds.remove(t.id);
                              }),
                            ),
                          )
                          .toList(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text('Institution conflicts', style: Theme.of(context).textTheme.labelMedium),
                  const SizedBox(height: 6),
                  institutionsAsync.when(
                    loading: () => const LinearProgressIndicator(),
                    error: (_, __) => const Text('Could not load institutions'),
                    data: (institutions) => Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: institutions
                          .map(
                            (i) => FilterChip(
                              label: Text(i.name),
                              selected: _conflictInstitutionIds.contains(i.id),
                              onSelected: (selected) => setState(() {
                                selected
                                    ? _conflictInstitutionIds.add(i.id)
                                    : _conflictInstitutionIds.remove(i.id);
                              }),
                            ),
                          )
                          .toList(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text('Adjudicator conflicts', style: Theme.of(context).textTheme.labelMedium),
                  const SizedBox(height: 6),
                  adjudicatorsAsync.when(
                    loading: () => const LinearProgressIndicator(),
                    error: (_, __) => const Text('Could not load adjudicators'),
                    data: (adjudicators) => Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: adjudicators
                          .where((a) => a.id != widget.adjudicatorId)
                          .map(
                            (a) => FilterChip(
                              label: Text(a.name),
                              selected: _conflictAdjudicatorIds.contains(a.id),
                              onSelected: (selected) => setState(() {
                                selected
                                    ? _conflictAdjudicatorIds.add(a.id)
                                    : _conflictAdjudicatorIds.remove(a.id);
                              }),
                            ),
                          )
                          .toList(),
                    ),
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _isSaving ? null : _save,
                    child: _isSaving
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(widget.isEditing ? 'Save changes' : 'Add adjudicator'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
