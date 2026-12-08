import 'package:flutter_test/flutter_test.dart';

import 'package:bloodbank/services/appointment_service.dart';

void main() {
  group('appointment self-check validation', () {
    test('accepts inclusive age and weight boundaries', () {
      expect(validateAge('18'), isNull);
      expect(validateAge('65'), isNull);
      expect(validateWeight('50'), isNull);
      expect(validateWeight('250'), isNull);
    });

    test('rejects invalid ages and weights', () {
      expect(validateAge(''), isNotNull);
      expect(validateAge('18.5'), isNotNull);
      expect(validateAge('66'), isNotNull);
      expect(validateWeight('49.9'), isNotNull);
      expect(validateWeight('250.1'), isNotNull);
      expect(validateWeight('not a number'), isNotNull);
    });
  });

  test(
    'appointment time validation mirrors the 30-minute and 60-day policy',
    () {
      final now = DateTime.utc(2026, 1, 1, 12);
      expect(
        validateScheduledAt(
          now.add(const Duration(minutes: 30)),
          null,
          now: now,
        ),
        isNull,
      );
      expect(
        validateScheduledAt(
          now.add(const Duration(minutes: 29)),
          null,
          now: now,
        ),
        isNotNull,
      );
      expect(
        validateScheduledAt(
          now.add(const Duration(days: 60, seconds: 1)),
          null,
          now: now,
        ),
        isNotNull,
      );
    },
  );

  test(
    'upcoming list includes scheduled appointments through the 12-hour window',
    () {
      final now = DateTime.utc(2026, 1, 1, 12);
      final appointments = [
        AppointmentModel(
          id: 'later',
          donorId: 'donor',
          hospitalName: 'Later Hospital',
          lat: 30,
          lng: 70,
          scheduledAt: now.add(const Duration(days: 2)),
          status: AppointmentStatus.scheduled,
        ),
        AppointmentModel(
          id: 'cancelled',
          donorId: 'donor',
          hospitalName: 'Cancelled Hospital',
          lat: 30,
          lng: 70,
          scheduledAt: now.add(const Duration(hours: 1)),
          status: AppointmentStatus.cancelled,
        ),
        AppointmentModel(
          id: 'soon',
          donorId: 'donor',
          hospitalName: 'Soon Hospital',
          lat: 30,
          lng: 70,
          scheduledAt: now.add(const Duration(hours: 1)),
          status: AppointmentStatus.scheduled,
        ),
      ];

      expect(
        upcomingAppointments(
          appointments,
          now: now,
        ).map((appointment) => appointment.id),
        ['soon', 'later'],
      );
    },
  );
}
