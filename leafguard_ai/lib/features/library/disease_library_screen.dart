import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/shared_widgets.dart';

class DiseaseLibraryScreen extends ConsumerStatefulWidget {
  const DiseaseLibraryScreen({super.key});

  @override
  ConsumerState<DiseaseLibraryScreen> createState() =>
      _DiseaseLibraryScreenState();
}

class _DiseaseLibraryScreenState extends ConsumerState<DiseaseLibraryScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final libraryAsync = ref.watch(diseaseLibraryProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Disease Library')),
      body: SafeArea(
        child: libraryAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Center(child: Text('Error loading library: $err')),
          data: (data) {
            final filtered =
                data.conditions.where((c) => c.matchesQuery(_query)).toList();

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                TextField(
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    hintText: 'Search diseases or symptoms...',
                    prefixIcon: const Icon(Icons.search),
                    filled: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide:
                          const BorderSide(color: AppColors.borderGreen),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                if (_query.isEmpty) ...[
                  LeafCard(
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.asset(
                            'assets/images/hero_tomato_leaf.jpg',
                            width: 72,
                            height: 72,
                            fit: BoxFit.cover,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Know Your Plant Better',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Offline reference guide for all 4 tomato leaf conditions supported by LeafGuard AI.',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                if (filtered.isEmpty)
                  const LeafCard(
                    child: Center(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('No matching conditions found.'),
                      ),
                    ),
                  )
                else
                  ...filtered.map((cond) {
                    final color = AppColors.forDisease(cond.id);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: LeafCard(
                        onTap: () => context.push('/library/${cond.id}'),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.asset(
                                cond.imageAsset,
                                width: 64,
                                height: 64,
                                fit: BoxFit.cover,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        width: 8,
                                        height: 8,
                                        decoration: BoxDecoration(
                                          color: color,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        cond.name,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    cond.scientificName,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(fontStyle: FontStyle.italic),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    cond.summary,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right),
                          ],
                        ),
                      ),
                    );
                  }),

                if (data.didYouKnow.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  LeafCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.lightbulb_outline,
                              color: AppColors.botanicalGreen,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Did You Know?',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ...data.didYouKnow.map(
                          (tip) => Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Text(
                              '• $tip',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
