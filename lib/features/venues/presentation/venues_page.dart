import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/loading_view.dart';
import '../../auth/application/auth_providers.dart';
import '../application/venue_providers.dart';
import '../domain/venue.dart';

class VenuesPage extends ConsumerWidget {
  const VenuesPage({super.key, required this.tournamentId});

  final String tournamentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final venuesAsync = ref.watch(venueListProvider(tournamentId));
    final profile = ref.watch(currentUserProfileProvider).valueOrNull;
    final canManage = profile?.isAdminOf(tournamentId) ?? false;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/admin/tournaments/$tournamentId'),
        ),
        title: const Text('Venues'),
      ),
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              onPressed: () => _showVenueDialog(context, ref),
              icon: const Icon(Icons.add),
              label: const Text('Add venue'),
            )
          : null,
      body: venuesAsync.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView(message: 'Could not load venues.\n$error'),
        data: (venues) {
          if (venues.isEmpty) {
            return const Center(child: Text('No venues yet. Add one to get started.'));
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
            itemCount: venues.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final venue = venues[index];
              return Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  leading: const Icon(Icons.place_outlined),
                  title: Text(venue.name),
                  subtitle: Text('Priority ${venue.priority}'),
                  onTap: canManage ? () => _showVenueDialog(context, ref, existing: venue) : null,
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _showVenueDialog(BuildContext context, WidgetRef ref, {Venue? existing}) async {
    final nameController = TextEditingController(text: existing?.name ?? '');
    final priorityController = TextEditingController(text: (existing?.priority ?? 0).toString());
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(existing == null ? 'Add venue' : 'Edit venue'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: nameController,
                decoration: const InputDecoration(labelText: 'Room name'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter a name' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: priorityController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Priority',
                  helperText: 'Higher priority rooms fill first',
                ),
                validator: (v) => (int.tryParse(v ?? '') == null) ? 'Enter a whole number' : null,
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

    final repository = ref.read(venueRepositoryProvider);
    final priority = int.parse(priorityController.text);
    if (existing == null) {
      await repository.create(
        tournamentId: tournamentId,
        name: nameController.text.trim(),
        priority: priority,
      );
    } else {
      await repository.update(
        existing.copyWith(name: nameController.text.trim(), priority: priority),
      );
    }
  }
}
