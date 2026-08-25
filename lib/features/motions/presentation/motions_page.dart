import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/loading_view.dart';
import '../../auth/application/auth_providers.dart';
import '../../draw/application/draw_providers.dart';
import '../../draw/domain/round.dart';
import '../application/motion_providers.dart';
import '../domain/motion.dart';

class MotionsPage extends ConsumerWidget {
  const MotionsPage({super.key, required this.tournamentId});

  final String tournamentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final motionsAsync = ref.watch(motionListProvider(tournamentId));
    final rounds = ref.watch(roundListProvider(tournamentId)).valueOrNull ?? const <Round>[];
    final roundsById = {for (final r in rounds) r.id: r};
    final profile = ref.watch(currentUserProfileProvider).valueOrNull;
    final canManage = profile?.isAdminOf(tournamentId) ?? false;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/admin/tournaments/$tournamentId'),
        ),
        title: const Text('Motions'),
      ),
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              onPressed: () => _showMotionDialog(context, ref, rounds),
              icon: const Icon(Icons.add),
              label: const Text('Add motion'),
            )
          : null,
      body: motionsAsync.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView(message: 'Could not load motions.\n$error'),
        data: (motions) {
          if (motions.isEmpty) {
            return const Center(child: Text('No motions yet. Add one to get started.'));
          }
          // Assigned motions first, in round order; the unassigned pool
          // (roundId == null) sinks to the bottom, which is how motions
          // usually get entered - written as a pool, pinned on the day.
          final sorted = [...motions]..sort((a, b) {
              final aNo = roundsById[a.roundId]?.roundNo;
              final bNo = roundsById[b.roundId]?.roundNo;
              if (aNo == null && bNo == null) return a.text.compareTo(b.text);
              if (aNo == null) return 1;
              if (bNo == null) return -1;
              return aNo.compareTo(bNo);
            });

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
            itemCount: sorted.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final motion = sorted[index];
              final round = roundsById[motion.roundId];
              return Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  isThreeLine: motion.infoSlide != null,
                  title: Text(motion.text),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          Chip(
                            label: Text(round?.name ?? 'Unassigned'),
                            visualDensity: VisualDensity.compact,
                            labelStyle: const TextStyle(fontSize: 11),
                          ),
                          if (round != null && round.motionReleased)
                            const Chip(
                              label: Text('Released'),
                              visualDensity: VisualDensity.compact,
                              labelStyle: TextStyle(fontSize: 11),
                            ),
                          if (motion.infoSlide != null)
                            const Chip(
                              label: Text('Info slide'),
                              visualDensity: VisualDensity.compact,
                              labelStyle: TextStyle(fontSize: 11),
                            ),
                        ],
                      ),
                      if (motion.infoSlide != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            motion.infoSlide!,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                    ],
                  ),
                  onTap: canManage
                      ? () => _showMotionDialog(context, ref, rounds, existing: motion)
                      : null,
                  trailing: canManage
                      ? IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => ref.read(motionRepositoryProvider).delete(motion.id),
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

  Future<void> _showMotionDialog(
    BuildContext context,
    WidgetRef ref,
    List<Round> rounds, {
    Motion? existing,
  }) async {
    final textController = TextEditingController(text: existing?.text ?? '');
    final infoSlideController = TextEditingController(text: existing?.infoSlide ?? '');
    // Guards against a stale roundId (round deleted after the motion was
    // pinned to it) selecting nothing in the dropdown and throwing.
    var roundId = rounds.any((r) => r.id == existing?.roundId) ? existing?.roundId : null;

    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(existing == null ? 'Add motion' : 'Edit motion'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: textController,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'Motion text'),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String?>(
                    initialValue: roundId,
                    decoration: const InputDecoration(
                      labelText: 'Round',
                      helperText: 'Leave unassigned to keep this in the pool',
                    ),
                    items: [
                      const DropdownMenuItem<String?>(value: null, child: Text('Unassigned')),
                      for (final round in rounds)
                        DropdownMenuItem<String?>(value: round.id, child: Text(round.name)),
                    ],
                    onChanged: (value) => setState(() => roundId = value),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: infoSlideController,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'Info slide (optional)',
                      alignLabelWithHint: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (saved != true || textController.text.trim().isEmpty) return;

    final infoSlide = infoSlideController.text.trim();
    final repository = ref.read(motionRepositoryProvider);
    if (existing == null) {
      await repository.create(
        tournamentId: tournamentId,
        text: textController.text.trim(),
        roundId: roundId,
        infoSlide: infoSlide.isEmpty ? null : infoSlide,
      );
    } else {
      await repository.update(
        existing.copyWith(
          text: textController.text.trim(),
          roundId: roundId,
          clearRound: roundId == null,
          infoSlide: infoSlide.isEmpty ? null : infoSlide,
          clearInfoSlide: infoSlide.isEmpty,
        ),
      );
    }
  }
}
