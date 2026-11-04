import 'package:bloodbank/screens/receiver/request_notification_status_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('empty request status offers retry, wider radius, and SOS', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: RequestNotificationStatusScreen(
          requestId: 'request-1',
          bloodGroup: 'O+',
          units: 2,
          initialNotifiedCount: 0,
          initialRadiusKm: 5,
          initialStatus: 'complete',
        ),
      ),
    );

    expect(find.text('Donors notified: 0'), findsOneWidget);
    expect(find.text('Widen to 10 km'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('SOS'), findsOneWidget);
  });

  testWidgets('request status shows the donor notification count', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: RequestNotificationStatusScreen(
          requestId: 'request-2',
          bloodGroup: 'A+',
          units: 1,
          initialNotifiedCount: 3,
          initialRadiusKm: 10,
          initialStatus: 'complete',
        ),
      ),
    );

    expect(find.text('Donors notified: 3'), findsOneWidget);
    expect(find.text('No matching donors were notified yet.'), findsNothing);
  });
}
