import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../application/participants_providers.dart';
import '../domain/team.dart';

String _newSpeakerId() {
  return '${DateTime.now().microsecondsSinceEpoch}_${Random().nextInt(999999)}';
}

class TeamFormPage extends ConsumerStatefulWidget {
  const TeamFormPage({super.key, required this.tournamentId, this.teamId});

  final String tournamentId;

  /// Null when creating a new team, set when editing an existing one.
  final String? teamId;

  bool get isEditing => teamId != null;

  @override
  ConsumerState<TeamFormPage> createState() => _TeamFormPageState();
}

class _TeamFormPageState extends ConsumerState<TeamFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _referenceController = TextEditingController();
  final List<TextEditingController> _speakerControllers = [TextEditingController()];
  // Kept in lockstep with _speakerControllers by index - a fresh id for
  // the initial blank row, preserved (not regenerated) for existing
  // speakers loaded via _prefillFrom, so a speaker's id survives editing
  // the team's other fields.
  final List<String> _speakerIds = [_newSpeakerId()];

  String? _institutionId;
  bool _useInstitutionPrefix = false;
  TeamType _type = TeamType.normal;

  bool _hasLoadedExisting = false;
  bool _isSaving = false;

  @override
  void dispose() {
    _referenceController.dispose();
    for (final c in _speakerControllers) {
      c.dispose();
    }
    super.dispose();
  }

  void _prefillFrom(Team team) {
    if (_hasLoadedExisting) return;
    _hasLoadedExisting = true;
    _referenceController.text = team.reference;
    _speakerControllers
      ..clear()
      ..addAll(
        team.speakers.isEmpty
            ? [TextEditingController()]
            : team.speakers.map((s) => TextEditingController(text: s.name)),
      );
    _speakerIds
      ..clear()
      ..addAll(team.speakers.isEmpty ? [_newSpeakerId()] : team.speakers.map((s) => s.id));
    setState(() {
      _institutionId = team.institutionId;
      _useInstitutionPrefix = team.useInstitutionPrefix;
      _type = team.type;
    });
  }

  void _addSpeakerRow() {
    setState(() {
      _speakerControllers.add(TextEditingController());
      _speakerIds.add(_newSpeakerId());
    });
  }

  void _removeSpeakerRow(int index) {
    setState(() {
      _speakerControllers.removeAt(index).dispose();
      _speakerIds.removeAt(index);
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);

    final speakers = <TeamSpeaker>[];
    for (var i = 0; i < _speakerControllers.length; i++) {
      final name = _speakerControllers[i].text.trim();
      if (name.isEmpty) continue;
      speakers.add(TeamSpeaker(id: _speakerIds[i], name: name));
    }

    final repository = ref.read(teamRepositoryProvider);
    try {
      if (widget.isEditing) {
        final existing = await ref.read(teamByIdProvider(widget.teamId!).future);
        await repository.update(
          existing!.copyWith(
            reference: _referenceController.text.trim(),
            institutionId: _institutionId,
            clearInstitution: _institutionId == null,
            useInstitutionPrefix: _useInstitutionPrefix,
            type: _type,
            speakers: speakers,
          ),
        );
      } else {
        await repository.create(
          Team(
            id: '',
            tournamentRef: widget.tournamentId,
            reference: _referenceController.text.trim(),
            institutionId: _institutionId,
            useInstitutionPrefix: _useInstitutionPrefix,
            type: _type,
            speakers: speakers,
          ),
        );
      }
      if (mounted) {
        context.go('/admin/tournaments/${widget.tournamentId}/participants');
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isEditing) {
      ref.listen(teamByIdProvider(widget.teamId!), (previous, next) {
        next.whenData((team) {
          if (team != null) _prefillFrom(team);
        });
      });
    }

    final institutionsAsync = ref.watch(institutionListProvider);

    return Scaffold(
      appBar: AppBar(title: Text(widget.isEditing ? 'Edit team' : 'New team')),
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
                    controller: _referenceController,
                    decoration: const InputDecoration(
                      labelText: 'Team name',
                      helperText: 'e.g. "A" if paired with an institution below',
                    ),
                    validator: (value) =>
                        (value == null || value.trim().isEmpty) ? 'Enter a team name' : null,
                  ),
                  const SizedBox(height: 16),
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
                  if (_institutionId != null)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Prefix team name with institution'),
                      subtitle: const Text('Shows as "Oxford A" instead of just "A"'),
                      value: _useInstitutionPrefix,
                      onChanged: (value) => setState(() => _useInstitutionPrefix = value),
                    ),
                  const SizedBox(height: 8),
                  Text('Team type', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 8),
                  SegmentedButton<TeamType>(
                    segments: TeamType.values
                        .map((t) => ButtonSegment(value: t, label: Text(t.label)))
                        .toList(),
                    selected: {_type},
                    onSelectionChanged: (selection) => setState(() => _type = selection.first),
                  ),
                  const SizedBox(height: 24),
                  Text('Speakers', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 8),
                  for (var i = 0; i < _speakerControllers.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _speakerControllers[i],
                              decoration: InputDecoration(labelText: 'Speaker ${i + 1}'),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.remove_circle_outline),
                            onPressed: _speakerControllers.length > 1
                                ? () => _removeSpeakerRow(i)
                                : null,
                          ),
                        ],
                      ),
                    ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: _addSpeakerRow,
                      icon: const Icon(Icons.add),
                      label: const Text('Add speaker'),
                    ),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _isSaving ? null : _save,
                    child: _isSaving
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(widget.isEditing ? 'Save changes' : 'Add team'),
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
