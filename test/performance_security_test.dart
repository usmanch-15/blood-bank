import 'dart:convert';

import 'package:bloodbank/core/api/api_client.dart';
import 'package:bloodbank/core/errors/app_exceptions.dart';
import 'package:bloodbank/utils/auth_abuse_guard.dart';
import 'package:bloodbank/widgets/app_custom_widgets.dart';
import 'package:bloodbank/widgets/donor_feed_widgets.dart';
import 'package:bloodbank/widgets/loading_shimmer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('ApiClient forwards idempotency, App Check, and Turnstile headers safely', () async {
    final captured = <String, String?>{};
    final client = ApiClient(
      client: MockClient((request) async {
        captured['idem'] = request.headers['X-Idempotency-Key'];
        captured['appCheck'] = request.headers['X-Firebase-AppCheck'];
        captured['turnstile'] = request.headers['X-Turnstile-Token'];
        return http.Response(jsonEncode({'result': {'ok': true}}), 200);
      }),
      idTokenProvider: () async => 'token-123',
      appCheckTokenProvider: () async => 'app-check-jwt',
      turnstileTokenProvider: (workflow) async => 'turnstile-$workflow',
    );

    final result = await client.call(
      'createBloodRequest',
      {'requestId': 'req-1'},
      'req_req-1',
    );
    expect(result, {'ok': true});
    expect(captured['idem'], 'req_req-1');
    expect(captured['appCheck'], 'app-check-jwt');
    expect(captured['turnstile'], 'turnstile-createBloodRequest');
  });

  test('ApiClient omits optional security headers when providers return null', () async {
    final captured = <String, bool>{};
    final client = ApiClient(
      client: MockClient((request) async {
        captured['hasIdem'] = request.headers.containsKey('X-Idempotency-Key');
        captured['hasAppCheck'] = request.headers.containsKey('X-Firebase-AppCheck');
        captured['hasTurnstile'] = request.headers.containsKey('X-Turnstile-Token');
        return http.Response(jsonEncode({'result': {'ok': true}}), 200);
      }),
      idTokenProvider: () async => 'token-123',
    );

    await client.call('getRequest', {'requestId': 'r1'});
    expect(captured['hasIdem'], isFalse);
    expect(captured['hasAppCheck'], isFalse);
    expect(captured['hasTurnstile'], isFalse);
  });

  test('AuthAbuseGuard enforces progressive login cooldown, resets on success, and throttles resets', () {
    var clock = DateTime.utc(2027, 1, 1, 12, 0, 0);
    final guard = AuthAbuseGuard(now: () => clock);
    const email = 'User@Example.com';

    for (var i = 0; i < 4; i++) {
      guard.checkLoginAllowed(email);
      guard.recordLoginFailure(email);
    }
    guard.checkLoginAllowed(email); // 4 failures allowed without cooldown
    guard.recordLoginFailure(email); // 5th failure triggers 15s cooldown

    expect(() => guard.checkLoginAllowed(email), throwsA(isA<AuthException>()));

    clock = clock.add(const Duration(seconds: 16));
    guard.checkLoginAllowed(email);
    guard.recordLoginSuccess(email);

    // Password reset 60s cooldown per normalized email
    guard.checkResetAllowed(email);
    guard.recordResetSent('user@example.com');
    expect(() => guard.checkResetAllowed(email), throwsA(isA<AuthException>()));

    clock = clock.add(const Duration(seconds: 61));
    guard.checkResetAllowed(email);
  });

  testWidgets(
    'LoadingShimmer respects disabled animations and LazyNetworkImage renders safe fallback',
    (tester) async {
      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  LoadingShimmer.card(height: 60),
                  LazyNetworkImage(
                    imageUrl: '',
                    height: 80,
                    fallback: Text('No Banner'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(find.byType(LoadingShimmer), findsOneWidget);
      expect(find.text('No Banner'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Safe avatars fall back cleanly without uncaught exceptions', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              DonorMarkerAvatar(bloodGroup: 'AB+', imageUrl: null),
              ProfileCard(name: 'Sara', subtitle: 'Donor'),
            ],
          ),
        ),
      ),
    );
    expect(find.text('AB+'), findsOneWidget);
    expect(find.text('Sara'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
