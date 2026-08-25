import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/shareable_link.dart';
import '../../../core/widgets/loading_view.dart';
import '../../auth/application/auth_providers.dart';
import '../application/adjudicator_providers.dart';
import '../domain/adjudicator.dart';

class AdjudicatorsPage extends ConsumerWidget {
  const AdjudicatorsPage({super.key, required this.tournamentId});

  final String tournamentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final adjudicatorsAsync = ref.watch(adjudicatorListProvider(tournamentId));
    final profile = ref.watch(currentUserProfileProvider).valueOrNull;
    final canManage = profile?.isAdminOf(tournamentId) ?? false;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/admin/tournaments/$tournamentId'),
        ),
        title: const Text('Adjudicators'),
      ),
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              onPressed: () =>
                  context.go('/admin/tournaments/$tournamentId/adjudicators/new'),
              icon: const Icon(Icons.add),
              label: const Text('Add adjudicator'),
            )
          : null,
      body: adjudicatorsAsync.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView(message: 'Could not load adjudicators.\n$error'),
        data: (adjudicators) {
          if (adjudicators.isEmpty) {
            return const Center(
              child: Text('No adjudicators yet. Add one to get started.'),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
            itemCount: adjudicators.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final adjudicator = adjudicators[index];
              return Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  leading: const Icon(Icons.gavel_outlined),
                  title: Text(adjudicator.name),
                  subtitle: Text(
                    'Score ${adjudicator.testScore.toStringAsFixed(1)}'
                    '${adjudicator.independent ? " \u00b7 Independent" : ""}'
                    '${adjudicator.chairEligible ? "" : " \u00b7 Panellist only"}',
                  ),
                  trailing: canManage
                      ? IconButton(
                          icon: const Icon(Icons.link),
                          tooltip: 'Judge link',
                          onPressed: () => _showJudgeLink(context, ref, adjudicator),
                        )
                      : null,
                  onTap: canManage
                      ? () => context.go(
                            '/admin/tournaments/$tournamentId/adjudicators/${adjudicator.id}/edit',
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

  /// Shows the adjudicator's private ballot URL, generating one only if they
  /// have none yet.
  ///
  /// It used to regenerate on every open, which meant an admin double-checking
  /// what they had emailed silently revoked it. Revoking is still one tap away,
  /// but it is now the tap that says "Regenerate" on it.
  Future<void> _showJudgeLink(BuildContext context, WidgetRef ref, Adjudicator adjudicator) async {
    var token = adjudicator.privateUrlToken;
    if (token == null || token.isEmpty) {
      token = await ref
          .read(adjudicatorRepositoryProvider)
          .regeneratePrivateUrlToken(adjudicator.id);
    }

    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => _JudgeLinkDialog(adjudicator: adjudicator, token: token!),
    );
  }
}

class _JudgeLinkDialog extends ConsumerStatefulWidget {
  const _JudgeLinkDialog({required this.adjudicator, required this.token});

  final Adjudicator adjudicator;
  final String token;

  @override
  ConsumerState<_JudgeLinkDialog> createState() => _JudgeLinkDialogState();
}

class _JudgeLinkDialogState extends ConsumerState<_JudgeLinkDialog> {
  late String _token = widget.token;
  bool _busy = false;

  String get _link => shareableLink('/judge/${widget.adjudicator.id}/$_token');

  Future<void> _regenerate() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Regenerate this link?'),
        content: Text(
          'The link ${widget.adjudicator.name} already has stops working '
          'immediately, and they will need the new one to submit any further '
          'ballots. Use this to revoke a link that has leaked.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Regenerate'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final fresh = await ref
          .read(adjudicatorRepositoryProvider)
          .regeneratePrivateUrlToken(widget.adjudicator.id);
      if (!mounted) return;
      setState(() {
        _token = fresh;
        _busy = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      messenger.showSnackBar(SnackBar(content: Text('Could not regenerate.\n$error')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Link for ${widget.adjudicator.name}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Send this to the judge - no account and no login needed. Anyone '
            'holding it can submit ballots as this adjudicator, so treat it '
            'like a password.',
          ),
          const SizedBox(height: 12),
          SelectableText(_link, style: const TextStyle(fontFamily: 'monospace')),
          const SizedBox(height: 12),
          Text(
            'The host shown is wherever this page is open right now. If you are '
            'running locally, replace it with your deployed site before sending.',
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : _regenerate,
          child: const Text('Regenerate'),
        ),
        TextButton(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: _link));
            Navigator.of(context).pop();
          },
          child: const Text('Copy'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Done'),
        ),
      ],
    );
  }
}
