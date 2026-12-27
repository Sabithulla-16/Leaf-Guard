import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/shared_widgets.dart';

class DiseaseDetailScreen extends ConsumerWidget {
  final String conditionId;

  const DiseaseDetailScreen({super.key, required this.conditionId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final libraryAsync = ref.watch(diseaseLibraryProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Condition Guide')),
      body: SafeArea(
        child: libraryAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Center(child: Text('Error: $err')),
          data: (data) {
            final cond = data.byId(conditionId);
            if (cond == null) {
              return const Center(child: Text('Condition not found.'));
            }
            final color = AppColors.forDisease(cond.id);

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.asset(
                    cond.imageAsset,
                    height: 200,
                    width: double.infinity,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            cond.name,
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                          Text(
                            cond.scientificName,
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(fontStyle: FontStyle.italic),
                          ),
                        ],
                      ),
                    ),
                    StatusPill(label: cond.name, color: color),
                  ],
                ),
                const SizedBox(height: 12),
                LeafCard(
                  child: Text(
                    cond.summary,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
                const SizedBox(height: 12),
                _BulletSection(title: 'Symptoms', items: cond.symptoms),
                const SizedBox(height: 12),
                _BulletSection(
                  title: 'Causes & Favorable Conditions',
                  items: cond.causesAndConditions,
                ),
                const SizedBox(height: 12),
                _BulletSection(title: 'Prevention', items: cond.prevention),
                const SizedBox(height: 12),
                _BulletSection(title: 'Management', items: cond.management),
                const SizedBox(height: 12),
                LeafCard(
                  borderColor: AppColors.diseaseEarlyBlight.withValues(alpha: 0.4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'When to Seek Help',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        cond.whenToSeekHelp,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                const DisclaimerBanner(),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _BulletSection extends StatelessWidget {
  final String title;
  final List<String> items;

  const _BulletSection({required this.title, required this.items});

  @override
  Widget build(BuildContext context) {
    return LeafCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          ...items.map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('•  '),
                  Expanded(
                    child: Text(
                      item,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
