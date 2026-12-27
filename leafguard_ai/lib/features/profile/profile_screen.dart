import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/config.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/shared_widgets.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  Future<void> _editNameDialog(
    BuildContext context,
    WidgetRef ref,
    String currentName,
  ) async {
    final ctrl = TextEditingController(text: currentName);
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Profile Name'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(hintText: 'Enter your name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (res != null) {
      await ref.read(preferencesProvider.notifier).setProfileName(res);
    }
  }

  void _showLanguageSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Language', style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 8),
            const ListTile(
              leading: Icon(Icons.check_circle, color: AppColors.botanicalGreen),
              title: Text('English'),
              subtitle: Text('Active'),
            ),
            const ListTile(
              enabled: false,
              leading: Icon(Icons.translate_outlined),
              title: Text('Spanish / Hindi / French'),
              subtitle: Text('More languages planned'),
            ),
          ],
        ),
      ),
    );
  }

  void _showInfoDialog(BuildContext context, String title, String body) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: Text(body)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _showAttributionDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Dataset & Asset Attribution'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'PlantDoc Dataset Imagery',
                style: Theme.of(ctx).textTheme.titleSmall,
              ),
              const SizedBox(height: 4),
              const Text(
                'Source: PlantDoc Dataset (github.com/pratikkayal/PlantDoc-Dataset)\n'
                'Authors: Davinder Singh, Naman Jain, Pranjali Jain, Pratik Kayal, Sudhakar Kumawat, Nipun Batra\n'
                'License: Creative Commons Attribution 4.0 International (CC BY 4.0)',
              ),
              const SizedBox(height: 14),
              Text(
                'Pretrained Model & Processing',
                style: Theme.of(ctx).textTheme.titleSmall,
              ),
              const SizedBox(height: 4),
              const Text(
                '• EfficientNetB0 backbone fine-tuned on PlantVillage tomato classes\n'
                '• On-device inference via TensorFlow Lite / LiteRT\n'
                '• Grad-CAM-guided HSV color analysis via OpenCV (opencv_dart)',
              ),
              const SizedBox(height: 14),
              Text(
                'Bundled Typography',
                style: Theme.of(ctx).textTheme.titleSmall,
              ),
              const SizedBox(height: 4),
              const Text(
                'Inter and Manrope fonts (SIL Open Font License 1.1), bundled offline.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefsAsync = ref.watch(preferencesProvider);
    final statsAsync = ref.watch(scanStatsProvider);
    final storageAsync = ref.watch(storageUsageBytesProvider);

    final prefs = prefsAsync.value;
    final name = prefs?.profileName ?? 'Grower';
    final themeMode = prefs?.themeMode ?? ThemeMode.system;
    final notifs = prefs?.notificationsEnabled ?? true;
    final stats = statsAsync.value;

    return Scaffold(
      appBar: AppBar(title: const Text('Profile & Settings')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Profile Card
            LeafCard(
              child: Row(
                children: [
                  const CircleAvatar(
                    radius: 28,
                    backgroundColor: AppColors.botanicalGreen,
                    child: Icon(Icons.person_outline,
                        color: AppColors.pureWhite, size: 28),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name,
                            style: Theme.of(context).textTheme.titleLarge),
                        Text(
                          'Local Offline Profile',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Edit profile name',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => _editNameDialog(context, ref, name),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Usage Overview
            LeafCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Usage Overview',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _MiniStat(
                        label: 'Total Scans',
                        value: '${stats?.total ?? 0}',
                      ),
                      _MiniStat(
                        label: 'Healthy',
                        value: '${stats?.healthy ?? 0}',
                      ),
                      _MiniStat(
                        label: 'Diseases',
                        value: '${stats?.diseased ?? 0}',
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Preferences
            LeafCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 6),
                  Text('Preferences',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 10),
                  SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(
                          value: ThemeMode.light, label: Text('Light')),
                      ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
                      ButtonSegment(
                          value: ThemeMode.system, label: Text('System')),
                    ],
                    selected: {themeMode},
                    onSelectionChanged: (s) =>
                        ref.read(preferencesProvider.notifier).setThemeMode(s.first),
                  ),
                  const SizedBox(height: 6),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Plant Care Tip Badge'),
                    subtitle: const Text('Show notification dot on Home'),
                    value: notifs,
                    onChanged: (v) => ref
                        .read(preferencesProvider.notifier)
                        .setNotificationsEnabled(v),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.language_outlined),
                    title: const Text('Language'),
                    subtitle: const Text('English'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _showLanguageSheet(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // AI & Model Information
            LeafCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('AI & Model Information',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 10),
                  const _KvRow(label: 'Model', value: AppConfig.modelName),
                  const _KvRow(label: 'Supported Categories', value: '4'),
                  const _KvRow(
                      label: 'Image Processing', value: 'Grad-CAM + HSV'),
                  const _KvRow(label: 'Execution', value: 'On-device (TFLite)'),
                  const _KvRow(
                    label: 'Internet Requirement',
                    value: 'Not required',
                  ),
                  const Divider(height: 20),
                  Text(
                    'Model Performance',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '• ${AppConfig.modelPerformanceLab}\n'
                    '• ${AppConfig.modelPerformanceReal}\n\n'
                    '${AppConfig.modelPerformanceNote}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Storage & Data
            LeafCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 6),
                  Text('Storage & Data',
                      style: Theme.of(context).textTheme.titleMedium),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.folder_outlined),
                    title: const Text('Storage Usage'),
                    subtitle: Text(
                      storageAsync.when(
                        data: _formatBytes,
                        loading: () => 'Calculating...',
                        error: (_, _) => '0 B',
                      ),
                    ),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.delete_outline,
                      color: AppColors.diseaseLateBlight,
                    ),
                    title: const Text('Clear Scan History'),
                    onTap: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Clear All Scans?'),
                          content: const Text(
                            'This will permanently delete all saved scans and their images from this device.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(ctx).pop(false),
                              child: const Text('Cancel'),
                            ),
                            TextButton(
                              onPressed: () => Navigator.of(ctx).pop(true),
                              child: const Text('Clear All'),
                            ),
                          ],
                        ),
                      );
                      if (ok == true) {
                        await ref.read(scanHistoryProvider.notifier).clearAll();
                      }
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // About
            LeafCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 6),
                  Text('About', style: Theme.of(context).textTheme.titleMedium),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('About LeafGuard AI'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _showInfoDialog(
                      context,
                      'About LeafGuard AI',
                      'LeafGuard AI is an offline tomato leaf disease detection and severity estimation app powered by EfficientNetB0 (6-view TTA) and Grad-CAM-guided HSV analysis.\n\n${AppConfig.disclaimerText}',
                    ),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('How It Works'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _showInfoDialog(
                      context,
                      'How It Works',
                      '1. ${AppConfig.stage1Label}\n2. ${AppConfig.stage2Label}\n3. ${AppConfig.stage3Label}\n\n${AppConfig.affectedAreaMethodNote}',
                    ),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Privacy Policy'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _showInfoDialog(
                      context,
                      'Privacy Policy',
                      'Your tomato leaf images and analysis results stay 100% on your device. LeafGuard AI requires no account, collects no analytics, and uses no internet connection for core features.',
                    ),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Dataset & Asset Attribution'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _showAttributionDialog(context),
                  ),
                  const ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('App Version'),
                    trailing: Text(AppConfig.appVersion),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Center(
              child: Text(
                'Made with care for healthier plants.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;
  const _MiniStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(value, style: Theme.of(context).textTheme.headlineMedium),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

class _KvRow extends StatelessWidget {
  final String label;
  final String value;
  const _KvRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodySmall),
          Text(
            value,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
    );
  }
}
