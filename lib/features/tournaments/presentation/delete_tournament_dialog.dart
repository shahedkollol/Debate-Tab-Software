import 'package:flutter/material.dart';

import '../domain/tournament.dart';

/// Typed confirmation, not a plain "Are you sure?".
///
/// Deleting a tournament removes every ballot ever entered for it, and there
/// is no undo and no backup - so the barrier is deliberately higher than a
/// second tap. Making an admin retype the tournament's own name is the
/// cheapest way to guarantee they read which tournament they're about to
/// destroy, which is the mistake this dialog actually exists to prevent.
///
/// Pops `true` only when the typed name matches.
class DeleteTournamentDialog extends StatefulWidget {
  const DeleteTournamentDialog({super.key, required this.tournament});

  final Tournament tournament;

  @override
  State<DeleteTournamentDialog> createState() => _DeleteTournamentDialogState();
}

class _DeleteTournamentDialogState extends State<DeleteTournamentDialog> {
  final _controller = TextEditingController();
  bool _deleting = false;

  bool get _matches => _controller.text.trim() == widget.tournament.name;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('Delete this tournament?'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'This permanently deletes:',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 8),
            const Text(
              '• every round, room and ballot\n'
              '• every team, speaker and adjudicator\n'
              '• venues, motions and the break\n'
              '• adjudicator feedback',
            ),
            const SizedBox(height: 12),
            Text(
              'There is no undo. Institutions are shared between tournaments '
              'and are not deleted.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _controller,
              autofocus: true,
              enabled: !_deleting,
              decoration: InputDecoration(
                labelText: 'Type the tournament name to confirm',
                hintText: widget.tournament.name,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _deleting ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: scheme.error,
            foregroundColor: scheme.onError,
          ),
          // The button stays disabled until the name matches, so the caller
          // never has to re-check what was typed.
          onPressed: _matches && !_deleting
              ? () {
                  setState(() => _deleting = true);
                  Navigator.of(context).pop(true);
                }
              : null,
          child: const Text('Delete permanently'),
        ),
      ],
    );
  }
}
