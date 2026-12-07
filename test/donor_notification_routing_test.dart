import 'package:bloodbank/screens/notification/notification_routing.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('request types route to the request', () {
    for (final t in [
      'new_request',
      'invitation',
      'donor_accepted',
      'donor_ready',
      'request_expired',
      'donation_confirmed',
    ]) {
      final r = notificationTargetFor(t, {'requestId': 'r1'});
      expect(r.destination, NotificationDestination.request, reason: t);
      expect(r.requestId, 'r1');
    }
  });

  test('sos_alert routes to SOS with linked request', () {
    final r = notificationTargetFor('sos_alert', {'sosId': 's1', 'requestId': 'r1'});
    expect(r.destination, NotificationDestination.sos);
    expect(r.sosId, 's1');
    expect(r.requestId, 'r1');
  });

  test('sos_update (owner progress) routes to SOS status', () {
    final r = notificationTargetFor('sos_update', {'sosId': 's1', 'requestId': 's1'});
    expect(r.destination, NotificationDestination.sos);
    expect(r.sosId, 's1');
    expect(r.requestId, 's1');
  });

  test('sos_alert without sosId falls back to request', () {
    final r = notificationTargetFor('sos_alert', {'requestId': 'r1'});
    expect(r.destination, NotificationDestination.request);
  });

  test('eligible_again opens eligibility', () {
    expect(notificationTargetFor('eligible_again', {}).destination,
        NotificationDestination.eligibility);
  });

  test('donation_confirmed without request opens history', () {
    expect(notificationTargetFor('donation_confirmed', {}).destination,
        NotificationDestination.history);
  });

  test('broadcast and unknown types open nothing', () {
    expect(notificationTargetFor('admin_broadcast', {}).destination,
        NotificationDestination.none);
    expect(notificationTargetFor('', {'requestId': ''}).destination,
        NotificationDestination.none);
  });

  test('legacy relatedId is used only for legacy request types', () {
    expect(
        notificationTargetFor('blood_request', {'relatedId': 'r9'}).requestId,
        'r9');
    expect(notificationTargetFor('system', {'relatedId': 'r9'}).destination,
        NotificationDestination.none);
  });
}
