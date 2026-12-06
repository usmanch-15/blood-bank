import 'package:bloodbank/models/blood_request_model.dart';
import 'package:bloodbank/models/commitment_model.dart';
import 'package:bloodbank/screens/requests/widgets/donor_travel_panel.dart';
import 'package:bloodbank/screens/requests/widgets/live_donor_tracker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

BloodRequestModel request({String status = 'accepted'}) => BloodRequestModel(
      id: 'r1',
      requesterId: 'q1',
      requesterName: 'Ali',
      bloodGroup: 'A+',
      hospitalName: 'Mayo Hospital',
      requiredBy: DateTime.now().add(const Duration(days: 1)),
      status: status,
    );

CommitmentModel commitment(String status, [String travel = 'none']) =>
    CommitmentModel(
        requestId: 'r1', donorId: 'd1', status: status, travelStatus: travel);

Widget wrap(Widget w) => MaterialApp(home: Scaffold(body: SingleChildScrollView(child: w)));

void main() {
  testWidgets('donor panel hidden until agreed', (t) async {
    await t.pumpWidget(wrap(DonorTravelPanel(
        request: request(), commitment: commitment('accepted'))));
    expect(find.text("I'm on my way"), findsNothing);
  });

  testWidgets('donor panel hidden when request closed', (t) async {
    await t.pumpWidget(wrap(DonorTravelPanel(
        request: request(status: 'fulfilled'), commitment: commitment('agreed'))));
    expect(find.text("I'm on my way"), findsNothing);
  });

  testWidgets('agreed donor sees trip buttons', (t) async {
    await t.pumpWidget(wrap(DonorTravelPanel(
        request: request(), commitment: commitment('agreed'))));
    expect(find.text("I'm on my way"), findsOneWidget);
    expect(find.text("I've arrived"), findsOneWidget);
  });

  testWidgets('on the way (not sharing) offers share + arrived', (t) async {
    await t.pumpWidget(wrap(DonorTravelPanel(
        request: request(), commitment: commitment('agreed', 'on_the_way'))));
    expect(find.text("You're on your way"), findsOneWidget);
    expect(find.text('Live location is not being shared'), findsOneWidget);
    expect(find.text('Share live location'), findsOneWidget);
    expect(find.text("I've arrived"), findsOneWidget);
  });

  testWidgets('arrived donor sees next step', (t) async {
    await t.pumpWidget(wrap(DonorTravelPanel(
        request: request(), commitment: commitment('agreed', 'arrived'))));
    expect(find.textContaining('You have arrived'), findsOneWidget);
  });

  testWidgets('requester sees arrival; nothing before travel', (t) async {
    await t.pumpWidget(wrap(LiveDonorTracker(
        request: request(), commitment: commitment('agreed', 'arrived'))));
    expect(find.textContaining('Arrived at the hospital'), findsOneWidget);
    await t.pumpWidget(wrap(LiveDonorTracker(
        key: const ValueKey('b'), request: request(), commitment: commitment('agreed'))));
    expect(find.textContaining('Arrived'), findsNothing);
    expect(find.textContaining('On the way'), findsNothing);
  });
}
