import 'dart:io';

import 'package:bloodbank/l10n/strings_en.dart';
import 'package:bloodbank/l10n/strings_ur.dart';
import 'package:bloodbank/screens/notification/notification_routing.dart';
import 'package:bloodbank/services/appointment_service.dart';
import 'package:bloodbank/services/hospital_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final now = DateTime.utc(2026, 12, 6, 6);

  group('appointment self-check (age 18–65, weight ≥ 50 kg)', () {
    test('age', () {
      expect(validateAge('18'), isNull);
      expect(validateAge('65'), isNull);
      expect(validateAge(''), 'schedule.err.ageRequired');
      expect(validateAge('17'), 'schedule.err.ageRange');
      expect(validateAge('66'), 'schedule.err.ageRange');
      expect(validateAge('30.5'), 'schedule.err.ageWhole');
    });

    test('weight', () {
      expect(validateWeight('50'), isNull);
      expect(validateWeight('72,5'), isNull);
      expect(validateWeight(''), 'schedule.err.weightRequired');
      expect(validateWeight('49.9'), 'schedule.err.weightMin');
      expect(validateWeight('0'), 'schedule.err.weightInvalid');
      expect(validateWeight('400'), 'schedule.err.weightInvalid');
      expect(validateWeight('abc'), 'schedule.err.weightInvalid');
    });
  });

  group('appointment time', () {
    test('not in the past, within 60 days', () {
      expect(validateScheduledAt(null, null, now: now), 'schedule.err.timeRequired');
      expect(validateScheduledAt(now.add(const Duration(days: 1)), null, now: now), isNull);
      expect(validateScheduledAt(now.subtract(const Duration(hours: 1)), null, now: now),
          'schedule.err.past');
      expect(validateScheduledAt(now.add(const Duration(minutes: 10)), null, now: now),
          'schedule.err.past');
      expect(validateScheduledAt(now.add(const Duration(days: 61)), null, now: now),
          'schedule.err.tooFar');
    });

    test('on or after the next eligible UTC day (90-day rule)', () {
      final last = DateTime.utc(2026, 10, 1, 15); // eligible from 2026-12-30
      final eligible = DateTime.utc(2026, 12, 30);
      expect(validateScheduledAt(eligible.subtract(const Duration(minutes: 1)), last, now: now),
          'schedule.err.notEligible');
      expect(validateScheduledAt(eligible, last, now: now), isNull);
      expect(earliestBookable(last, now: now), eligible);
      expect(earliestBookable(null, now: now), now.add(const Duration(minutes: 30)));
      expect(latestBookable(now: now), now.add(const Duration(days: 60)));
    });
  });

  test('AppointmentModel parsing and upcoming filter', () {
    final a = AppointmentModel.fromMap('a1', {
      'donorId': 'd',
      'hospitalName': 'Mayo',
      'lat': 31.5,
      'lng': 74.3,
      'scheduledAt': now.add(const Duration(days: 2)),
      'status': 'scheduled',
      'selfCheck': {'age': 30, 'weightKg': 70.5, 'declared': true},
    });
    expect(a.age, 30);
    expect(a.weightKg, 70.5);
    expect(a.hospitalId, isNull);
    final overdue = AppointmentModel.fromMap('a2', {
      'status': 'scheduled',
      'scheduledAt': now.subtract(const Duration(hours: 13)),
    });
    final recent = AppointmentModel.fromMap('a3', {
      'status': 'scheduled',
      'scheduledAt': now.subtract(const Duration(hours: 1)),
    });
    final cancelled = AppointmentModel.fromMap('a4', {
      'status': 'cancelled',
      'scheduledAt': now.add(const Duration(days: 1)),
    });
    expect(upcomingAppointments([a, overdue, recent, cancelled], now: now).map((x) => x.id),
        ['a3', 'a1']);
  });

  group('Nominatim', () {
    final body = File('test/fixtures/nominatim_search.json').readAsStringSync();

    test('parses jsonv2 results and skips invalid coordinates', () {
      final r = NominatimClient.parse(body);
      expect(r, hasLength(2));
      expect(r[0].name, 'Mayo Hospital');
      expect(r[0].lat, closeTo(31.5681, 1e-9));
      expect(r[0].lng, closeTo(74.3134, 1e-9));
      expect(r[0].address, contains('Lahore'));
      // Empty name falls back to the first part of display_name.
      expect(r[1].name, 'Model Town Clinic');
      expect(NominatimClient.parse('not json'), isEmpty);
      expect(NominatimClient.parse('{"error":"x"}'), isEmpty);
    });

    test('builds a Pakistan-only jsonv2 query', () {
      final uri = NominatimClient.buildUri(' Mayo Hospital ');
      expect(uri.host, 'nominatim.openstreetmap.org');
      expect(uri.path, '/search');
      expect(uri.queryParameters['format'], 'jsonv2');
      expect(uri.queryParameters['countrycodes'], 'pk');
      expect(uri.queryParameters['q'], 'Mayo Hospital');
    });

    test('sends a User-Agent, throttles to 1 request/s and caches', () async {
      final calls = <DateTime>[];
      final client = NominatimClient(
        client: MockClient((req) async {
          calls.add(DateTime.now());
          expect(req.headers['User-Agent'], NominatimClient.userAgent);
          return http.Response(body, 200);
        }),
        minInterval: const Duration(milliseconds: 300),
      );
      expect(await client.search('ab'), isEmpty); // too short: no request
      await client.search('Mayo');
      await client.search('mayo'); // cached
      await client.search('Jinnah');
      expect(calls, hasLength(2));
      expect(calls[1].difference(calls[0]), greaterThanOrEqualTo(const Duration(milliseconds: 290)));
      final failing = NominatimClient(client: MockClient((_) async => http.Response('busy', 429)));
      expect(failing.search('Mayo'), throwsException);
    });
  });

  test('HospitalModel payload and Urdu display name', () {
    final h = HospitalModel.fromMap('h1', {
      'name': 'Mayo Hospital',
      'nameUr': 'میو ہسپتال',
      'city': 'Lahore',
      'lat': 31.5,
      'lng': 74.3,
      'verified': true,
    });
    expect(h.displayName(), 'Mayo Hospital');
    expect(h.displayName(urdu: true), 'میو ہسپتال');
    final p = h.toPayload();
    expect(p.keys, isNot(contains('phone')));
    expect(p['verified'], true);
    expect(hospitalSearchKey('  Mayo   HOSPITAL '), 'mayo hospital');
  });

  test('blood drive payload sends UTC ISO dates', () {
    final p = bloodDrivePayload(
      title: ' Drive ',
      description: '',
      organizerName: '',
      organizerPhone: '',
      location: 'UET',
      latitude: 31.5,
      longitude: 74.3,
      start: DateTime.utc(2026, 12, 10, 4),
      end: DateTime.utc(2026, 12, 10, 10),
      bloodGroups: const ['O+'],
      target: 50,
    );
    expect(p['title'], 'Drive');
    expect(p['startDate'], '2026-12-10T04:00:00.000Z');
    expect(p.containsKey('organizerName'), isFalse);
  });

  test('appointment reminders open the eligibility screen', () {
    expect(notificationTargetFor('appointment_reminder', {'appointmentId': 'a1'}).destination,
        NotificationDestination.eligibility);
  });

  test('every scheduling string exists in English and Urdu', () {
    final keys = enStrings.keys.where((k) =>
        k.startsWith('schedule.') ||
        k.startsWith('appointments.') ||
        k.startsWith('hospitals.') ||
        k.startsWith('admin.hospitals.') ||
        k.startsWith('admin.drives.'));
    expect(keys.length, greaterThan(60));
    for (final k in keys) {
      expect(urStrings[k], isNotNull, reason: k);
    }
  });
}
