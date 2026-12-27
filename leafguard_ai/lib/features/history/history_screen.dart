import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../core/config.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/shared_widgets.dart';
import '../../data/models/scan_record.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  String? _selectedFilter; // null = All
  String _searchQuery = '';
  bool _showSearch = false;

  Future<bool> _confirmDelete(BuildContext context, ScanRecord scan) async {
    final res = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Scan?'),
        content: Text(
          'Delete report ${scan.reportId} (${AppConfig.formatDiseaseName(scan.disease)})? This removes its saved images.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    return res ?? false;
  }

  String _dateGroupLabel(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return 'Earlier';
  }

  @override
  Widget build(BuildContext context) {
    final historyAsync = ref.watch(scanHistoryProvider);
    final statsAsync = ref.watch(scanStatsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan History'),
        actions: [
          IconButton(
            tooltip: 'Search scans',
            icon: Icon(_showSearch ? Icons.close : Icons.search),
            onPressed: () {
              setState(() {
                _showSearch = !_showSearch;
                if (!_showSearch) _searchQuery = '';
              });
            },
          ),
        ],
      ),
      body: SafeArea(
        child: historyAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Center(child: Text('Error loading history: $err')),
          data: (allScans) {
            final stats = statsAsync.value;
            final filtered = allScans.where((s) {
              if (_selectedFilter != null && s.disease != _selectedFilter) {
                return false;
              }
              if (_searchQuery.trim().isNotEmpty) {
                final q = _searchQuery.trim().toLowerCase();
                final name = AppConfig.formatDiseaseName(s.disease).toLowerCase();
                final dateStr =
                    DateFormat('yyyy-MM-dd MMM d').format(s.createdDate).toLowerCase();
                return name.contains(q) ||
                    s.reportId.toLowerCase().contains(q) ||
                    dateStr.contains(q);
              }
              return true;
            }).toList();

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_showSearch) ...[
                  TextField(
                    autofocus: true,
                    onChanged: (v) => setState(() => _searchQuery = v),
                    decoration: InputDecoration(
                      hintText: 'Search by disease, date, or report ID...',
                      prefixIcon: const Icon(Icons.search),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                // Overview Stats
                Row(
                  children: [
                    Expanded(
                      child: _StatTile(
                        label: 'Total Scans',
                        value: '${stats?.total ?? allScans.length}',
                        color: AppColors.botanicalGreen,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _StatTile(
                        label: 'Healthy',
                        value: '${stats?.healthy ?? 0}',
                        color: AppColors.diseaseHealthy,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _StatTile(
                        label: 'Diseases',
                        value: '${stats?.diseased ?? 0}',
                        color: AppColors.diseaseEarlyBlight,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Filter Chips
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      FilterChip(
                        label: const Text('All'),
                        selected: _selectedFilter == null,
                        onSelected: (_) => setState(() => _selectedFilter = null),
                      ),
                      const SizedBox(width: 8),
                      ...AppConfig.expectedClassNames.map((raw) {
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: FilterChip(
                            label: Text(AppConfig.formatDiseaseName(raw)),
                            selected: _selectedFilter == raw,
                            onSelected: (_) =>
                                setState(() => _selectedFilter = raw),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                if (allScans.isEmpty)
                  LeafCard(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.history_outlined,
                          size: 48,
                          color: AppColors.mutedSage,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'No scans yet',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Your saved tomato leaf analyses will appear here for offline review.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          onPressed: () => context.go('/scan'),
                          icon: const Icon(Icons.camera_alt_outlined),
                          label: const Text('Scan Your First Leaf'),
                        ),
                      ],
                    ),
                  )
                else if (filtered.isEmpty)
                  const LeafCard(
                    child: Center(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('No scans match your filter.'),
                      ),
                    ),
                  )
                else
                  ..._buildGroupedList(context, filtered),
              ],
            );
          },
        ),
      ),
    );
  }

  List<Widget> _buildGroupedList(
    BuildContext context,
    List<ScanRecord> scans,
  ) {
    final widgets = <Widget>[];
    String? currentGroup;
    for (final scan in scans) {
      final grp = _dateGroupLabel(scan.createdDate);
      if (grp != currentGroup) {
        currentGroup = grp;
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 8),
            child: Text(
              grp,
              style: Theme.of(context).textTheme.labelMedium,
            ),
          ),
        );
      }

      final color = AppColors.forDisease(scan.disease);
      final timeStr = DateFormat('MMM d, HH:mm').format(scan.createdDate);
      widgets.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Dismissible(
            key: ValueKey(scan.id),
            direction: DismissDirection.endToStart,
            confirmDismiss: (_) => _confirmDelete(context, scan),
            onDismissed: (_) =>
                ref.read(scanHistoryProvider.notifier).deleteScan(scan.id),
            background: Container(
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: 20),
              decoration: BoxDecoration(
                color: AppColors.diseaseLateBlight,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(Icons.delete_outline, color: Colors.white),
            ),
            child: GestureDetector(
              onLongPress: () async {
                if (await _confirmDelete(context, scan)) {
                  await ref
                      .read(scanHistoryProvider.notifier)
                      .deleteScan(scan.id);
                }
              },
              child: LeafCard(
                padding: const EdgeInsets.all(12),
                onTap: () => context.push('/scan-details/${scan.id}'),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: File(scan.thumbPath).existsSync()
                          ? Image.file(
                              File(scan.thumbPath),
                              width: 58,
                              height: 58,
                              fit: BoxFit.cover,
                            )
                          : Container(
                              width: 58,
                              height: 58,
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
                            AppConfig.formatDiseaseName(scan.disease),
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '$timeStr  •  ${scan.reportId}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Conf: ${(scan.confidence * 100).toStringAsFixed(1)}%  •  Area: ${scan.affectedPct.toStringAsFixed(1)}%',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    StatusPill(label: scan.severity, color: color),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    return widgets;
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _StatTile({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return LeafCard(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      child: Column(
        children: [
          Text(
            value,
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  color: color,
                ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
