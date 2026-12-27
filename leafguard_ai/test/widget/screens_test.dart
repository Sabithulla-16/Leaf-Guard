import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leafguard_ai/core/config.dart';
import 'package:leafguard_ai/core/providers/app_providers.dart';
import 'package:leafguard_ai/core/router/app_router.dart';
import 'package:leafguard_ai/core/theme/app_theme.dart';
import 'package:leafguard_ai/data/models/scan_record.dart';
import 'package:leafguard_ai/data/repositories/disease_library_repository.dart';
import 'package:leafguard_ai/data/repositories/preferences_service.dart';
import 'package:leafguard_ai/data/repositories/scan_repository.dart';
import 'package:leafguard_ai/features/history/history_screen.dart';
import 'package:leafguard_ai/features/home/home_screen.dart';
import 'package:leafguard_ai/features/results/results_screen.dart';
import 'package:leafguard_ai/ml/analysis_pipeline.dart';

class _FakeHistoryNotifier extends ScanHistoryNotifier {
  final List<ScanRecord> items;
  _FakeHistoryNotifier(this.items);

  @override
  Future<List<ScanRecord>> build() async => items;
}

class _FakePrefsNotifier extends PreferencesNotifier {
  @override
  Future<AppPreferences> build() async => const AppPreferences(
        themeMode: ThemeMode.light,
        notificationsEnabled: true,
        hapticsEnabled: true,
        profileName: 'Tester',
      );
}

ScanRecord _sampleRecord() => ScanRecord(
      id: 'id-1',
      reportId: 'LG-20261209-0001',
      createdAt: DateTime.now().millisecondsSinceEpoch,
      source: 'camera',
      filename: 'leaf.jpg',
      width: 600,
      height: 600,
      disease: 'Tomato___Early_blight',
      confidence: 0.88,
      probs: const [0.02, 0.88, 0.05, 0.05],
      affectedPct: 18.4,
      severity: 'Medium',
      lowConfidence: false,
      originalPath: '/nonexistent/orig.jpg',
      processedPath: '/nonexistent/proc.jpg',
      thumbPath: '/nonexistent/thumb.jpg',
      modelName: AppConfig.modelName,
      modelVersion: AppConfig.modelVersion,
    );

void main() {
  testWidgets('HomeScreen renders scanner card and supported conditions',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          scanHistoryProvider.overrideWith(() => _FakeHistoryNotifier([])),
          preferencesProvider.overrideWith(() => _FakePrefsNotifier()),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const HomeScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('LeafGuard AI'), findsOneWidget);
    expect(find.text('AI Leaf Scanner'), findsOneWidget);
    expect(find.text('Scan a Leaf'), findsOneWidget);
    expect(find.text('Upload from Gallery'), findsOneWidget);
    expect(find.text('Early Blight'), findsOneWidget);
    expect(find.text('Late Blight'), findsOneWidget);
  });

  testWidgets('ResultsScreen shows low-confidence banner when confidence < 0.75',
      (tester) async {
    final res = AnalysisResult(
      disease: 'Tomato___Late_blight',
      confidence: 0.55,
      probs: const [0.15, 0.15, 0.55, 0.15],
      affectedPct: 22.0,
      severity: 'Medium',
      lowConfidence: true,
      originalWidth: 256,
      originalHeight: 256,
      originalRgb: Uint8List(256 * 256 * 3),
      overlayRgb256: Uint8List(256 * 256 * 3),
      elapsedMs: 420,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          diseaseLibraryProvider.overrideWith(
            (ref) async => const DiseaseLibraryData(
              conditions: [],
              didYouKnow: [],
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: ResultsScreen(
            args: ResultsArgs(
              result: res,
              imagePath: '/nonexistent/test.jpg',
              source: 'gallery',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(AppConfig.lowConfidenceBanner), findsOneWidget);
    expect(find.text('55.0% conf.'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('22.0%'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('22.0%'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text(AppConfig.disclaimerText),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text(AppConfig.disclaimerText), findsOneWidget);
  });

  testWidgets('HistoryScreen renders empty state and populated list',
      (tester) async {
    // Empty state
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          scanHistoryProvider.overrideWith(() => _FakeHistoryNotifier([])),
          scanStatsProvider.overrideWith(
            (ref) async => const ScanStats(total: 0, healthy: 0, diseased: 0),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const HistoryScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No scans yet'), findsOneWidget);

    // Populated state
    final rec = _sampleRecord();
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          scanHistoryProvider.overrideWith(() => _FakeHistoryNotifier([rec])),
          scanStatsProvider.overrideWith(
            (ref) async => const ScanStats(total: 1, healthy: 0, diseased: 1),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const HistoryScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Early Blight'), findsWidgets);
    expect(find.text('Today'), findsOneWidget);
  });
}
