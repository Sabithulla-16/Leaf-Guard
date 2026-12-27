import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/models/scan_record.dart';
import '../../data/repositories/disease_library_repository.dart';
import '../../data/repositories/preferences_service.dart';
import '../../data/repositories/scan_repository.dart';
import '../../ml/analysis_pipeline.dart';
import '../../ml/tflite_service.dart';

final scanRepositoryProvider = Provider<ScanRepository>((ref) {
  return ScanRepository();
});

final preferencesServiceProvider = Provider<PreferencesService>((ref) {
  return PreferencesService();
});

final diseaseLibraryRepositoryProvider =
    Provider<DiseaseLibraryRepository>((ref) {
  return DiseaseLibraryRepository();
});

final tfliteServiceProvider = Provider<TfliteService>((ref) {
  final service = TfliteService();
  ref.onDispose(service.dispose);
  return service;
});

final analysisPipelineProvider = Provider<AnalysisPipeline>((ref) {
  return AnalysisPipeline(ref.watch(tfliteServiceProvider));
});

final diseaseLibraryProvider = FutureProvider<DiseaseLibraryData>((ref) async {
  return ref.watch(diseaseLibraryRepositoryProvider).load();
});

final scanHistoryProvider =
    AsyncNotifierProvider<ScanHistoryNotifier, List<ScanRecord>>(
  ScanHistoryNotifier.new,
);

class ScanHistoryNotifier extends AsyncNotifier<List<ScanRecord>> {
  @override
  Future<List<ScanRecord>> build() async {
    return ref.watch(scanRepositoryProvider).getAllScans();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(scanRepositoryProvider).getAllScans(),
    );
  }

  Future<void> addScan(ScanRecord record) async {
    await ref.read(scanRepositoryProvider).insertScan(record);
    await refresh();
  }

  Future<void> deleteScan(String id) async {
    await ref.read(scanRepositoryProvider).deleteScan(id);
    await refresh();
  }

  Future<void> clearAll() async {
    await ref.read(scanRepositoryProvider).clearAllScans();
    await refresh();
  }
}

final scanStatsProvider = FutureProvider<ScanStats>((ref) async {
  ref.watch(scanHistoryProvider);
  return ref.read(scanRepositoryProvider).getStats();
});

final storageUsageBytesProvider = FutureProvider<int>((ref) async {
  ref.watch(scanHistoryProvider);
  return ref.read(scanRepositoryProvider).getStorageUsageBytes();
});

final preferencesProvider =
    AsyncNotifierProvider<PreferencesNotifier, AppPreferences>(
  PreferencesNotifier.new,
);

class PreferencesNotifier extends AsyncNotifier<AppPreferences> {
  @override
  Future<AppPreferences> build() async {
    return ref.watch(preferencesServiceProvider).load();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    await ref.read(preferencesServiceProvider).setThemeMode(mode);
    final current = state.value;
    if (current != null) {
      state = AsyncData(current.copyWith(themeMode: mode));
    }
  }

  Future<void> setNotificationsEnabled(bool enabled) async {
    await ref.read(preferencesServiceProvider).setNotificationsEnabled(enabled);
    final current = state.value;
    if (current != null) {
      state = AsyncData(current.copyWith(notificationsEnabled: enabled));
    }
  }

  Future<void> setHapticsEnabled(bool enabled) async {
    await ref.read(preferencesServiceProvider).setHapticsEnabled(enabled);
    final current = state.value;
    if (current != null) {
      state = AsyncData(current.copyWith(hapticsEnabled: enabled));
    }
  }

  Future<void> setProfileName(String name) async {
    await ref.read(preferencesServiceProvider).setProfileName(name);
    final current = state.value;
    if (current != null) {
      state = AsyncData(
        current.copyWith(
          profileName: name.trim().isEmpty ? 'Grower' : name.trim(),
        ),
      );
    }
  }
}
