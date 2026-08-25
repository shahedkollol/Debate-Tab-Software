import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/loading_view.dart';
import '../../auth/application/auth_providers.dart';
import '../../availability/application/availability_providers.dart';
import '../application/draw_providers.dart';
import '../domain/round.dart';

class RoundsPage extends ConsumerWidget {
  const RoundsPage({super.key, required this.tournamentId});

  final String tournamentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roundsAsync = ref.watch(roundListProvider(tournamentId));
    final profile = ref.watch(currentUserProfileProvider).valueOrNull;
    final canManage = profile?.isAdminOf(tournamentId) ?? false;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/admin/tournaments/$tournamentId'),
        ),
        title: const Text('Rounds'),
      ),
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              onPressed: () => _addRound(context, ref, roundsAsync.valueOrNull ?? const []),
              icon: const Icon(Icons.add),
              label: const Text('Add round'),
            )
          : null,
      body: roundsAsync.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView(message: 'Could not load rounds.\n$error'),
        data: (rounds) {
          if (rounds.isEmpty) {
            return const Center(child: Text('No rounds yet. Add one to get started.'));
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
            itemCount: rounds.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              return _RoundCard(
                tournamentId: tournamentId,
                round: rounds[index],
                canManage: canManage,
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _addRound(BuildContext context, WidgetRef ref, List<Round> rounds) async {
    final nextNo = rounds.isEmpty
        ? 1
        : (rounds.map((r) => r.roundNo).reduce((a, b) => a > b ? a : b) + 1);
    final nameController = TextEditingController(text: 'Round $nextNo');

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add round'),
        content: TextField(
          controller: nameController,
          decoration: const InputDecoration(labelText: 'Round name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Add'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    await ref.read(roundRepositoryProvider).create(
          tournamentId: tournamentId,
          roundNo: nextNo,
          name: nameController.text.trim(),
        );
  }
}

class _RoundCard extends ConsumerWidget {
  const _RoundCard({
    required this.tournamentId,
    required this.round,
    required this.canManage,
  });

  final String tournamentId;
  final Round round;
  final bool canManage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final availability =
        ref.watch(roundAvailabilityProvider((tournamentId, round.id))).valueOrNull;
    final absences = availability?.absenceCount ?? 0;

    return Card(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            leading: CircleAvatar(
              child: round.isElimination
                  ? const Icon(Icons.emoji_events, size: 18)
                  : Text('${round.roundNo}'),
            ),
            title: Text(round.name),
            subtitle: Text(
              absences == 0
                  ? round.stage.label
                  : '${round.stage.label} - $absences marked unavailable',
            ),
            trailing: canManage
                ? PopupMenuButton<String>(
                    onSelected: (value) => _onMenu(context, ref, value),
                    itemBuilder: (context) => [
                      const PopupMenuItem(value: 'settings', child: Text('Round settings')),
                      const PopupMenuItem(value: 'availability', child: Text('Availability')),
                      PopupMenuItem(
                        value: 'toggleDraw',
                        child: Text(round.drawReleased ? 'Unrelease draw' : 'Release draw'),
                      ),
                      PopupMenuItem(
                        value: 'toggleResults',
                        child: Text(round.resultsReleased ? 'Hold results' : 'Release results'),
                      ),
                      PopupMenuItem(
                        value: 'toggleMotion',
                        child: Text(round.motionReleased ? 'Hide motion' : 'Release motion'),
                      ),
                    ],
                  )
                : null,
            onTap: () => context.go('/admin/tournaments/$tournamentId/draw/${round.id}'),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _StatusChip(
                  label: round.drawGenerated ? 'Draw generated' : 'No draw yet',
                  on: round.drawGenerated,
                ),
                _StatusChip(label: 'Draw public', on: round.drawReleased),
                _StatusChip(label: 'Motion public', on: round.motionReleased),
                // A silent round never publishes results, so showing a
                // "Results public" chip next to it would contradict itself.
                if (round.silent)
                  const _StatusChip(label: 'Silent', on: true)
                else
                  _StatusChip(label: 'Results public', on: round.resultsReleased),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _onMenu(BuildContext context, WidgetRef ref, String value) async {
    final repository = ref.read(roundRepositoryProvider);
    switch (value) {
      case 'settings':
        await _showSettings(context, ref);
      case 'availability':
        context.go('/admin/tournaments/$tournamentId/draw/${round.id}/availability');
      case 'toggleDraw':
        await repository.update(round.copyWith(drawReleased: !round.drawReleased));
      case 'toggleResults':
        await repository.update(round.copyWith(resultsReleased: !round.resultsReleased));
      case 'toggleMotion':
        await repository.update(round.copyWith(motionReleased: !round.motionReleased));
    }
  }

  Future<void> _showSettings(BuildContext context, WidgetRef ref) async {
    final updated = await showDialog<Round>(
      context: context,
      builder: (context) => _RoundSettingsDialog(round: round),
    );
    if (updated == null) return;
    await ref.read(roundRepositoryProvider).update(updated);
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, required this.on});

  final String label;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Chip(
      label: Text(label),
      visualDensity: VisualDensity.compact,
      labelStyle: TextStyle(
        fontSize: 11,
        color: on ? scheme.onSecondaryContainer : scheme.onSurfaceVariant,
      ),
      backgroundColor: on ? scheme.secondaryContainer : scheme.surfaceContainerHighest,
      side: BorderSide.none,
    );
  }
}

/// Edits name, stage and the three release flags in one place. Returns the
/// edited Round rather than saving itself, so the caller owns the write and
/// this stays a plain dialog with no repository dependency.
class _RoundSettingsDialog extends StatefulWidget {
  const _RoundSettingsDialog({required this.round});

  final Round round;

  @override
  State<_RoundSettingsDialog> createState() => _RoundSettingsDialogState();
}

class _RoundSettingsDialogState extends State<_RoundSettingsDialog> {
  late final TextEditingController _nameController =
      TextEditingController(text: widget.round.name);
  late RoundStage _stage = widget.round.stage;
  late bool _drawReleased = widget.round.drawReleased;
  late bool _motionReleased = widget.round.motionReleased;
  late bool _resultsReleased = widget.round.resultsReleased;
  late bool _silent = widget.round.silent;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Round settings'),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _nameController,
                decoration: const InputDecoration(labelText: 'Round name'),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<RoundStage>(
                initialValue: _stage,
                decoration: const InputDecoration(labelText: 'Stage'),
                items: [
                  for (final stage in RoundStage.values)
                    DropdownMenuItem(value: stage, child: Text(stage.label)),
                ],
                onChanged: (value) => setState(() => _stage = value ?? _stage),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Release draw'),
                subtitle: const Text('Show this round\'s rooms on the public tab'),
                value: _drawReleased,
                onChanged: (value) => setState(() => _drawReleased = value),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Release motion'),
                value: _motionReleased,
                onChanged: (value) => setState(() => _motionReleased = value),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Release results'),
                subtitle: const Text('Include this round in published standings'),
                value: _silent ? false : _resultsReleased,
                // A silent round is by definition never published, so this
                // switch is locked off rather than silently overridden later.
                onChanged: _silent ? null : (value) => setState(() => _resultsReleased = value),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Silent round'),
                subtitle: const Text('Never published - usually the last prelim'),
                value: _silent,
                onChanged: (value) => setState(() {
                  _silent = value;
                  if (value) _resultsReleased = false;
                }),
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
            Navigator.of(context).pop(
              widget.round.copyWith(
                name: name.isEmpty ? widget.round.name : name,
                stage: _stage,
                drawReleased: _drawReleased,
                motionReleased: _motionReleased,
                resultsReleased: _silent ? false : _resultsReleased,
                silent: _silent,
              ),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
