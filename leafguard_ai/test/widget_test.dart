import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leafguard_ai/main.dart';

void main() {
  testWidgets('LeafGuardApp builds cleanly', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: LeafGuardApp()));
    await tester.pump();
    expect(find.text('LeafGuard AI'), findsOneWidget);
  });
}
