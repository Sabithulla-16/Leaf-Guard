import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../features/analysis/analysis_screen.dart';
import '../../features/history/history_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/library/disease_detail_screen.dart';
import '../../features/library/disease_library_screen.dart';
import '../../features/preview/preview_screen.dart';
import '../../features/profile/profile_screen.dart';
import '../../features/results/results_screen.dart';
import '../../features/scan_details/scan_details_screen.dart';
import '../../features/scanner/scanner_screen.dart';
import '../../ml/analysis_pipeline.dart';
import '../widgets/main_shell.dart';

class PreviewArgs {
  final String imagePath;
  final String source; // 'camera' | 'gallery'

  const PreviewArgs({
    required this.imagePath,
    required this.source,
  });
}

class ResultsArgs {
  final AnalysisResult result;
  final String imagePath;
  final String source;

  const ResultsArgs({
    required this.result,
    required this.imagePath,
    required this.source,
  });
}

final rootNavigatorKey = GlobalKey<NavigatorState>();

final appRouter = GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: '/home',
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) {
        return MainShell(navigationShell: navigationShell);
      },
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/home',
              builder: (context, state) => const HomeScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/scan',
              builder: (context, state) => const ScannerScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/history',
              builder: (context, state) => const HistoryScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/profile',
              builder: (context, state) => const ProfileScreen(),
            ),
          ],
        ),
      ],
    ),
    GoRoute(
      path: '/preview',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) {
        final args = state.extra as PreviewArgs;
        return PreviewScreen(args: args);
      },
    ),
    GoRoute(
      path: '/analysis',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) {
        final args = state.extra as PreviewArgs;
        return AnalysisScreen(args: args);
      },
    ),
    GoRoute(
      path: '/results',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) {
        final args = state.extra as ResultsArgs;
        return ResultsScreen(args: args);
      },
    ),
    GoRoute(
      path: '/library',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => const DiseaseLibraryScreen(),
      routes: [
        GoRoute(
          path: ':id',
          parentNavigatorKey: rootNavigatorKey,
          builder: (context, state) {
            final id = state.pathParameters['id']!;
            return DiseaseDetailScreen(conditionId: id);
          },
        ),
      ],
    ),
    GoRoute(
      path: '/scan-details/:id',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) {
        final id = state.pathParameters['id']!;
        return ScanDetailsScreen(scanId: id);
      },
    ),
  ],
);
