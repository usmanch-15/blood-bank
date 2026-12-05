import 'package:bloodbank/screens/receiver/blood_request_form_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('UnitsStepper shows the value and stays within 1–10',
      (tester) async {
    var units = 1;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => UnitsStepper(
            value: units,
            onChanged: (v) => setState(() => units = v),
          ),
        ),
      ),
    ));

    Text valueText() => tester.widget<Text>(find.byKey(const ValueKey('units-value')));
    expect(valueText().data, '1');

    // Minus is disabled at 1.
    await tester.tap(find.byTooltip('Fewer units'));
    await tester.pump();
    expect(units, 1);

    for (var i = 0; i < 15; i++) {
      await tester.tap(find.byTooltip('More units'));
      await tester.pump();
    }
    expect(units, 10);
    expect(valueText().data, '10');

    await tester.tap(find.byTooltip('Fewer units'));
    await tester.pump();
    expect(units, 9);
  });
}
