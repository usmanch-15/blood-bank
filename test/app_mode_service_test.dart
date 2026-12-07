import 'package:bloodbank/screens/auth/auth_gate.dart';
import 'package:bloodbank/services/app_mode_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('switch mode leads to the role selection route (spec 4.4)', () {
    expect(AppModeService.switchModeRoute, AppRoutes.role);
  });

  testWidgets('switchMode replaces the stack with role selection', (tester) async {
    await tester.pumpWidget(MaterialApp(
      routes: {
        '/role': (_) => const Scaffold(body: Text('role-screen')),
      },
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => AppModeService.switchMode(context, to: AppMode.donor),
            child: const Text('switch'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('switch'));
    await tester.pumpAndSettle();
    expect(find.text('role-screen'), findsOneWidget);
    expect(find.text('switch'), findsNothing);
    // Nothing to pop back to: the dashboard stack was removed.
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    expect(nav.canPop(), isFalse);
  });

  test('needsEmailSync: only when the confirmed Auth email differs', () {
    expect(needsEmailSync('new@x.pk', 'old@x.pk'), isTrue);
    expect(needsEmailSync('Same@X.pk', 'same@x.pk'), isFalse);
    expect(needsEmailSync(null, 'a@x.pk'), isFalse);
    expect(needsEmailSync('', 'a@x.pk'), isFalse);
    expect(needsEmailSync('a@x.pk', null), isFalse);
  });
}
