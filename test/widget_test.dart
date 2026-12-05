// Widget-level smoke test that needs no Firebase: renders a tier-progress
// readout built from the pure reward domain code inside a MaterialApp.
import 'package:bloodbank/utils/reward_tiers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _TierCard extends StatelessWidget {
  const _TierCard(this.points);
  final int points;

  @override
  Widget build(BuildContext context) {
    final p = TierProgress.forPoints(points);
    return Column(
      children: [
        Text(p.tier.label),
        LinearProgressIndicator(value: p.fraction),
        Text(p.nextTier == null
            ? 'Top tier'
            : '${p.pointsToNext} points to ${p.nextTier!.label}'),
      ],
    );
  }
}

void main() {
  testWidgets('tier card shows tier and points to next tier', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(colorSchemeSeed: const Color(0xFFDC143C)),
      home: const Scaffold(body: _TierCard(1250)),
    ));
    expect(find.text('Silver'), findsOneWidget);
    expect(find.text('1750 points to Gold'), findsOneWidget);
    final bar = tester
        .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
    expect(bar.value, closeTo(0.125, 1e-9));
  });

  testWidgets('top tier', (tester) async {
    await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: _TierCard(6000))));
    expect(find.text('Platinum'), findsOneWidget);
    expect(find.text('Top tier'), findsOneWidget);
  });
}
