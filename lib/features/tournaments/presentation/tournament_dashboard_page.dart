import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/shareable_link.dart';
import '../../../core/widgets/loading_view.dart';
import '../../auth/application/auth_providers.dart';
import '../application/tournament_providers.dart';
import '../domain/tournament.dart';
import 'delete_tournament_dialog.dart';

/// The shell everything else attaches to: one tile per tournament-scoped
/// feature, plus the link out to this tournament's public tab site - which is
/// otherwise reachable only by typing the URL, since the public site has no
/// reason to link back into the admin area.
class TournamentDashboardPage extends ConsumerWidget {
  const TournamentDashboardPage({super.key, required this.tournamentId});

  final String tournamentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tournamentAsync = ref.watch(tournamentByIdProvider(tournamentId));
    final profile = ref.watch(currentUserProfileProvider).valueOrNull;
    // Client-side, so it's UX only - firestore.rules is the real gate that
    // stops a non-admin from actually saving an edit even if they somehow
    // reach the form directly by URL.
    final canManage = profile?.isAdminOf(tournamentId) ?? false;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/admin'),
        ),
        title: tournamentAsync.when(
          data: (tournament) => Text(tournament?.name ?? 'Tournament'),
          loading: () => const Text('Tournament'),
          error: (_, __) => const Text('Tournament'),
        ),
        actions: [
          if (canManage)
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: 'Edit tournament',
              onPressed: () => context.go('/admin/tournaments/$tournamentId/edit'),
            ),
          if (canManage)
            PopupMenuButton<String>(
              onSelected: (value) {
                if (value == 'delete') {
                  _confirmDelete(context, ref, tournamentAsync.valueOrNull);
                }
              },
              itemBuilder: (context) => const [
                PopupMenuItem(value: 'delete', child: Text('Delete tournament')),
              ],
            ),
        ],
      ),
      body: tournamentAsync.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView(message: 'Could not load this tournament.\n$error'),
        data: (tournament) {
          if (tournament == null) {
            return const Center(child: Text('This tournament no longer exists.'));
          }
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  children: [
                    Chip(
                      label: Text(
                        '${tournament.format.label} \u00b7 ${tournament.format.teamsPerRoom} teams per room',
                      ),
                    ),
                    if (!canManage)
                      const Chip(
                        avatar: Icon(Icons.visibility_outlined, size: 16),
                        label: Text('View only \u2014 not your tournament'),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                _PublicSiteCard(slug: tournament.slug),
                const SizedBox(height: 20),
                Text('Set up next', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                Expanded(
                  child: GridView.count(
                    crossAxisCount: 2,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 1.3,
                    children: [
                      _DashboardTile(
                        icon: Icons.groups_outlined,
                        label: 'Participants',
                        onTap: () => context.go('/admin/tournaments/$tournamentId/participants'),
                      ),
                      _DashboardTile(
                        icon: Icons.gavel_outlined,
                        label: 'Adjudicators',
                        onTap: () => context.go('/admin/tournaments/$tournamentId/adjudicators'),
                      ),
                      _DashboardTile(
                        icon: Icons.place_outlined,
                        label: 'Venues',
                        onTap: () => context.go('/admin/tournaments/$tournamentId/venues'),
                      ),
                      _DashboardTile(
                        icon: Icons.grid_view_outlined,
                        label: 'Draw',
                        onTap: () => context.go('/admin/tournaments/$tournamentId/draw'),
                      ),
                      _DashboardTile(
                        icon: Icons.forum_outlined,
                        label: 'Motions',
                        onTap: () => context.go('/admin/tournaments/$tournamentId/motions'),
                      ),
                      // There is no standalone ballots index - the only ballot
                      // route is /draw/{roundId}/ballot/{debateId}, so a ballot
                      // is always reached through the room it belongs to. The
                      // tile still belongs here, because "where do I enter
                      // results" is the question people arrive with; it just
                      // has to say where it lands them.
                      _DashboardTile(
                        icon: Icons.fact_check_outlined,
                        label: 'Ballots',
                        onTap: () => context.go('/admin/tournaments/$tournamentId/ballots'),
                      ),
                      _DashboardTile(
                        icon: Icons.bar_chart_outlined,
                        label: 'Standings',
                        onTap: () => context.go('/admin/tournaments/$tournamentId/standings'),
                      ),
                      _DashboardTile(
                        icon: Icons.emoji_events_outlined,
                        label: 'Break & knockouts',
                        onTap: () => context.go('/admin/tournaments/$tournamentId/break'),
                      ),
                      _DashboardTile(
                        icon: Icons.rate_review_outlined,
                        label: 'Feedback',
                        onTap: () => context.go('/admin/tournaments/$tournamentId/feedback'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    Tournament? tournament,
  ) async {
    if (tournament == null) return;
    final uid = ref.read(currentUserProfileProvider).valueOrNull?.uid;
    if (uid == null) return;

    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => DeleteTournamentDialog(tournament: tournament),
    );
    if (confirmed != true) return;

    // Leave first. The cascade removes the documents this page is streaming,
    // so staying here would make it flicker through "no longer exists" while
    // the walk is still running.
    router.go('/admin');
    messenger.showSnackBar(SnackBar(content: Text('Deleting ${tournament.name}...')));

    try {
      final deleted = await ref.read(tournamentRepositoryProvider).deleteWithContents(
            id: tournament.id,
            currentUid: uid,
          );
      messenger.showSnackBar(
        SnackBar(content: Text('Deleted ${tournament.name} and $deleted documents.')),
      );
    } catch (error) {
      // A partial cascade is the realistic failure here, so say so rather
      // than implying nothing happened.
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Deleting ${tournament.name} failed part way through. Some of its data may '
            'still exist - try again.\n$error',
          ),
        ),
      );
    }
  }
}

class _DashboardTile extends StatelessWidget {
  const _DashboardTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.subtitle,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// Only for tiles whose destination isn't what the label implies - currently
  /// just Ballots, which lands on the round list rather than a ballot index.
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      color: scheme.primaryContainer,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: scheme.onPrimaryContainer),
              const SizedBox(height: 8),
              Text(
                label,
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: scheme.onPrimaryContainer, fontWeight: FontWeight.w600),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  textAlign: TextAlign.center,
                  // A grid cell has a fixed height, so an unbounded subtitle is
                  // a RenderFlex overflow waiting for a narrow phone.
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: scheme.onPrimaryContainer.withValues(alpha: 0.75),
                      ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The way an admin gets to their own tab site. Worth its own card rather than
/// a tile: the useful artefact is the *link* to paste into a group chat, and a
/// tile can only navigate.
class _PublicSiteCard extends StatelessWidget {
  const _PublicSiteCard({required this.slug});

  final String slug;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final link = shareableLink('/public/$slug');
    final messenger = ScaffoldMessenger.of(context);

    return Card(
      margin: EdgeInsets.zero,
      color: scheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Row(
          children: [
            Icon(Icons.public, color: scheme.onSecondaryContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Public tab site',
                    style: Theme.of(context)
                        .textTheme
                        .labelLarge
                        ?.copyWith(color: scheme.onSecondaryContainer),
                  ),
                  const SizedBox(height: 2),
                  SelectableText(
                    link,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      color: scheme.onSecondaryContainer,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Draws, motions, standings and the break stay hidden here '
                    'until each is released.',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: scheme.onSecondaryContainer.withValues(alpha: 0.8),
                        ),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.copy_outlined),
              tooltip: 'Copy link',
              onPressed: () {
                Clipboard.setData(ClipboardData(text: link));
                messenger.showSnackBar(
                  const SnackBar(content: Text('Public link copied.')),
                );
              },
            ),
            TextButton(
              onPressed: () => context.go('/public/$slug'),
              child: const Text('Open'),
            ),
          ],
        ),
      ),
    );
  }
}
