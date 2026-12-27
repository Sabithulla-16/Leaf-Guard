import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../../core/config.dart';
import '../../core/providers/app_providers.dart';
import '../../core/router/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/shared_widgets.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  Future<void> _pickFromGallery(BuildContext context) async {
    try {
      final picker = ImagePicker();
      final xfile = await picker.pickImage(source: ImageSource.gallery);
      if (xfile == null) return;
      if (!context.mounted) return;
      context.push('/preview', extra: PreviewArgs(imagePath: xfile.path, source: 'gallery'));
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open gallery: $e')),
      );
    }
  }

  void _showOfflineTipsSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Offline Plant Care Tips',
              style: Theme.of(ctx).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            const _TipRow(
              icon: Icons.wb_sunny_outlined,
              text: 'Scan a single tomato leaf in natural daylight against a plain background.',
            ),
            const SizedBox(height: 10),
            const _TipRow(
              icon: Icons.water_drop_outlined,
              text: 'Water at soil level in the morning so foliage dries quickly.',
            ),
            const SizedBox(height: 10),
            const _TipRow(
              icon: Icons.air_outlined,
              text: 'Prune crowded lower leaves to improve airflow and reduce humidity.',
            ),
            const SizedBox(height: 10),
            const _TipRow(
              icon: Icons.wifi_off_outlined,
              text: 'All AI classification and severity analysis runs 100% offline on your device.',
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefsAsync = ref.watch(preferencesProvider);
    final historyAsync = ref.watch(scanHistoryProvider);
    final profileName = prefsAsync.value?.profileName ?? 'Grower';
    final showNotifDot = prefsAsync.value?.notificationsEnabled ?? true;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // 1. Header
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.asset(
                    'assets/images/app_icon.png',
                    width: 42,
                    height: 42,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'LeafGuard AI',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      Text(
                        'Welcome back, $profileName',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Plant care tips',
                  onPressed: () => _showOfflineTipsSheet(context),
                  icon: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      const Icon(Icons.notifications_outlined),
                      if (showNotifDot)
                        Positioned(
                          right: 0,
                          top: 0,
                          child: Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: AppColors.freshEmerald,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // 2. Main Scanning Card
            LeafCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.asset(
                      'assets/images/hero_tomato_leaf.jpg',
                      height: 150,
                      width: double.infinity,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'AI Leaf Scanner',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Capture or upload a tomato leaf photo for offline EfficientNetB0 disease classification and Grad-CAM + HSV severity estimation.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: () => context.go('/scan'),
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: const Text('Scan a Leaf'),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () => _pickFromGallery(context),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Upload from Gallery'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // 3. Supported Conditions
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Supported Conditions',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                TextButton(
                  onPressed: () => context.push('/library'),
                  child: const Text('Disease Library'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 2.5,
              children: AppConfig.expectedClassNames.map((rawClass) {
                final label = AppConfig.formatDiseaseName(rawClass);
                final thumbAsset = switch (rawClass) {
                  'Tomato___healthy' => 'assets/images/sample_healthy.jpg',
                  'Tomato___Early_blight' => 'assets/images/early_blight.png',
                  'Tomato___Late_blight' => 'assets/images/late_blight.png',
                  'Tomato___Leaf_Mold' => 'assets/images/mold.png',
                  _ => 'assets/images/sample_healthy.jpg',
                };
                return LeafCard(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  onTap: () => context.push('/library/$rawClass'),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.asset(
                          thumbAsset,
                          width: 32,
                          height: 32,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          label,
                          style: Theme.of(context).textTheme.titleSmall,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const Icon(Icons.chevron_right, size: 18),
                    ],
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 20),

            // 4. Recent Activity
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Recent Activity',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                TextButton(
                  onPressed: () => context.go('/history'),
                  child: const Text('View All'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            historyAsync.when(
              loading: () => const Center(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: CircularProgressIndicator(),
                ),
              ),
              error: (err, _) => LeafCard(
                child: Text('Could not load recent scans: $err'),
              ),
              data: (scans) {
                if (scans.isEmpty) {
                  return LeafCard(
                    child: Row(
                      children: [
                        const Icon(
                          Icons.eco_outlined,
                          color: AppColors.mutedSage,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'No saved scans yet. Scan a tomato leaf to see your recent activity here.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  );
                }
                final recent = scans.take(3).toList();
                return Column(
                  children: recent.map((s) {
                    final color = AppColors.forDisease(s.disease);
                    final dateStr =
                        DateFormat('MMM d, HH:mm').format(s.createdDate);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: LeafCard(
                        padding: const EdgeInsets.all(12),
                        onTap: () => context.push('/scan-details/${s.id}'),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: File(s.thumbPath).existsSync()
                                  ? Image.file(
                                      File(s.thumbPath),
                                      width: 56,
                                      height: 56,
                                      fit: BoxFit.cover,
                                    )
                                  : Container(
                                      width: 56,
                                      height: 56,
                                      color: AppColors.borderGreen,
                                      child: const Icon(Icons.image_outlined),
                                    ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    AppConfig.formatDiseaseName(s.disease),
                                    style:
                                        Theme.of(context).textTheme.titleSmall,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '$dateStr  •  ${s.affectedPct.toStringAsFixed(1)}% area',
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            StatusPill(
                              label: s.severity,
                              color: color,
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _TipRow extends StatelessWidget {
  final IconData icon;
  final String text;
  const _TipRow({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: AppColors.botanicalGreen),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
        ),
      ],
    );
  }
}
