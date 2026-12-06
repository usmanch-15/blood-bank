import 'dart:io';

import 'package:bloodbank/models/commitment_model.dart';
import 'package:bloodbank/services/live_location_service.dart';
import 'package:bloodbank/services/route_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

/// Moves [p] north by [meters] (1° latitude ≈ 111.2 km).
LatLng north(LatLng p, double meters) =>
    LatLng(p.latitude + meters / 111195, p.longitude);

void main() {
  const a = LatLng(31.5204, 74.3587);
  const b = LatLng(31.5309, 74.3712);
  final t0 = DateTime.utc(2026, 12, 5, 10);

  group('LocationThrottle', () {
    test('first fix is always sent', () {
      expect(LocationThrottle().shouldSend(a, t0), isTrue);
    });

    test('not more often than every 10 s, even when moving', () {
      final th = LocationThrottle()..markSent(a, t0);
      expect(th.shouldSend(north(a, 200), t0.add(const Duration(seconds: 5))), isFalse);
      expect(th.shouldSend(north(a, 200), t0.add(const Duration(seconds: 10))), isTrue);
    });

    test('after 10 s only if moved ≥ 25 m', () {
      final th = LocationThrottle()..markSent(a, t0);
      final t = t0.add(const Duration(seconds: 15));
      expect(th.shouldSend(north(a, 10), t), isFalse);
      expect(th.shouldSend(north(a, 24), t), isFalse);
      expect(th.shouldSend(north(a, 26), t), isTrue);
    });

    test('heartbeat every 30 s while stationary', () {
      final th = LocationThrottle()..markSent(a, t0);
      expect(th.shouldSend(a, t0.add(const Duration(seconds: 29))), isFalse);
      expect(th.shouldSend(a, t0.add(const Duration(seconds: 30))), isTrue);
    });

    test('markSent / reset', () {
      final th = LocationThrottle()..markSent(a, t0);
      expect(th.lastSentAt, t0);
      th.reset();
      expect(th.lastSentAt, isNull);
      expect(th.shouldSend(a, t0), isTrue);
    });
  });

  group('OSRM parsing', () {
    test('parses the fixture route', () {
      final body = File('test/fixtures/osrm_route.json').readAsStringSync();
      final r = RouteService.parseOsrm(body, now: t0)!;
      expect(r.isFallback, isFalse);
      expect(r.points, hasLength(4));
      expect(r.points.first.latitude, closeTo(31.5204, 1e-9)); // [lng, lat] swapped
      expect(r.points.first.longitude, closeTo(74.3587, 1e-9));
      expect(r.distanceKm, closeTo(2.8754, 1e-9));
      expect(r.duration, const Duration(seconds: 499));
      expect(r.hasEta, isTrue);
      expect(r.computedAt, t0);
    });

    test('rejects error codes, empty routes and garbage', () {
      expect(RouteService.parseOsrm('{"code":"NoRoute","routes":[]}'), isNull);
      expect(RouteService.parseOsrm('{"code":"Ok","routes":[]}'), isNull);
      expect(RouteService.parseOsrm('not json'), isNull);
      expect(RouteService.parseOsrm('[]'), isNull);
      expect(
          RouteService.parseOsrm(
              '{"code":"Ok","routes":[{"distance":1,"duration":1,"geometry":{"coordinates":[[74,31]]}}]}'),
          isNull,
          reason: 'needs ≥ 2 points');
      expect(
          RouteService.parseOsrm(
              '{"code":"Ok","routes":[{"distance":"1","duration":1,"geometry":{"coordinates":[[74,31],[74.1,31.1]]}}]}'),
          isNull);
    });

    test('buildUri uses lng,lat order and geojson', () {
      final u = RouteService.buildUri(a, b);
      expect(u.toString(),
          'https://router.project-osrm.org/route/v1/driving/74.3587,31.5204;74.3712,31.5309?overview=full&geometries=geojson');
    });
  });

  group('RouteService.route (mock HTTP, no network)', () {
    test('success', () async {
      final body = File('test/fixtures/osrm_route.json').readAsStringSync();
      final svc = RouteService(client: MockClient((_) async => http.Response(body, 200)));
      final r = await svc.route(a, b);
      expect(r.isFallback, isFalse);
      expect(r.duration, const Duration(seconds: 499));
    });

    test('HTTP error → straight-line fallback without ETA', () async {
      final svc = RouteService(client: MockClient((_) async => http.Response('busy', 429)));
      final r = await svc.route(a, b);
      expect(r.isFallback, isTrue);
      expect(r.duration, isNull);
      expect(r.points, [a, b]);
      expect(r.distanceKm, closeTo(1.65, 0.1));
    });

    test('exception / timeout → fallback', () async {
      final svc = RouteService(
        client: MockClient((_) async => throw http.ClientException('offline')),
      );
      expect((await svc.route(a, b)).isFallback, isTrue);
      final slow = RouteService(
        timeout: const Duration(milliseconds: 10),
        client: MockClient((_) async {
          await Future<void>.delayed(const Duration(milliseconds: 200));
          return http.Response('{}', 200);
        }),
      );
      expect((await slow.route(a, b)).isFallback, isTrue);
    });
  });

  group('RouteTracker', () {
    bool should({
      LatLng? from,
      LatLng to = b,
      LatLng? lastFrom = a,
      LatLng? lastTo = b,
      DateTime? lastAt,
      bool fallback = false,
      required Duration after,
    }) =>
        RouteTracker.shouldReroute(
          from: from ?? a,
          to: to,
          lastFrom: lastFrom,
          lastTo: lastTo,
          lastAt: lastAt ?? t0,
          lastWasFallback: fallback,
          now: t0.add(after),
        );

    test('first route', () {
      expect(
          RouteTracker.shouldReroute(
              from: a, to: b, lastFrom: null, lastTo: null, lastAt: null,
              lastWasFallback: false, now: t0),
          isTrue);
    });

    test('moved > 150 m re-routes early (after 5 s floor)', () {
      expect(should(from: north(a, 200), after: const Duration(seconds: 3)), isFalse);
      expect(should(from: north(a, 200), after: const Duration(seconds: 6)), isTrue);
      expect(should(from: north(a, 100), after: const Duration(seconds: 20)), isFalse);
    });

    test('every 30 s only when moved or last was fallback', () {
      expect(should(after: const Duration(seconds: 31)), isFalse);
      expect(should(from: north(a, 30), after: const Duration(seconds: 31)), isTrue);
      expect(should(fallback: true, after: const Duration(seconds: 31)), isTrue);
      expect(should(fallback: true, after: const Duration(seconds: 20)), isFalse);
    });

    test('destination change re-routes', () {
      expect(should(to: north(b, 500), after: const Duration(seconds: 1)), isTrue);
    });

    test('caches and de-duplicates requests', () async {
      var calls = 0;
      final body = File('test/fixtures/osrm_route.json').readAsStringSync();
      var now = t0;
      final tracker = RouteTracker(
        RouteService(client: MockClient((_) async {
          calls++;
          return http.Response(body, 200);
        })),
        clock: () => now,
      );
      final r1 = tracker.update(a, b);
      final r2 = tracker.update(a, b);
      expect(identical(await r1, await r2), isTrue);
      expect(calls, 1);
      now = t0.add(const Duration(seconds: 40));
      await tracker.update(north(a, 10), b); // barely moved: cached
      expect(calls, 1);
      await tracker.update(north(a, 300), b);
      expect(calls, 2);
    });
  });

  group('TrackingFormat', () {
    test('ETA text', () {
      final ok = RouteResult(
          points: const [a, b],
          distanceKm: 4.27,
          duration: const Duration(minutes: 11, seconds: 10),
          isFallback: false,
          computedAt: t0);
      expect(TrackingFormat.eta(ok), 'Arrives in ~12 min · 4.3 km');
      final fb = RouteService.straightLine(a, b, now: t0);
      expect(TrackingFormat.eta(fb), startsWith('ETA unavailable · ~1.'));
      expect(TrackingFormat.eta(fb), endsWith('km away (straight line)'));
    });

    test('durations and distances', () {
      expect(TrackingFormat.duration(const Duration(seconds: 20)), '1 min');
      expect(TrackingFormat.duration(const Duration(minutes: 60)), '1 h');
      expect(TrackingFormat.duration(const Duration(minutes: 75)), '1 h 15 min');
      expect(TrackingFormat.distance(0.004), '10 m');
      expect(TrackingFormat.distance(0.856), '860 m');
      expect(TrackingFormat.distance(3.21), '3.2 km');
      expect(TrackingFormat.distance(12.6), '13 km');
    });

    test('staleness after 2 minutes', () {
      expect(TrackingFormat.isStale(null, t0), isTrue);
      expect(TrackingFormat.isStale(t0, t0.add(const Duration(seconds: 119))), isFalse);
      expect(TrackingFormat.isStale(t0, t0.add(const Duration(seconds: 121))), isTrue);
    });

    test('last updated label', () {
      expect(TrackingFormat.lastUpdated(null, t0), 'Waiting for first location…');
      expect(TrackingFormat.lastUpdated(t0, t0.add(const Duration(seconds: 3))), 'Updated just now');
      expect(TrackingFormat.lastUpdated(t0, t0.add(const Duration(seconds: 42))), 'Updated 42 s ago');
      expect(TrackingFormat.lastUpdated(t0, t0.add(const Duration(minutes: 3))), 'Updated 3 min ago');
      expect(TrackingFormat.lastUpdated(t0, t0.add(const Duration(minutes: 130))), 'Updated 2 h ago');
    });
  });

  group('models', () {
    test('LiveLocation.fromMap', () {
      final l = LiveLocation.fromMap({
        'requestId': 'r1', 'donorId': 'd1', 'requesterId': 'q1', 'lat': 31.5, 'lng': 74,
        'accuracy': 9, 'heading': null, 'speed': 3.5, 'active': true,
      })!;
      expect(l.point, const LatLng(31.5, 74));
      expect(l.accuracy, 9);
      expect(l.heading, isNull);
      expect(l.active, isTrue);
      expect(LiveLocation.fromMap({'lat': 120, 'lng': 0}), isNull);
      expect(LiveLocation.fromMap(null), isNull);
      expect(LiveLocation.idFor('r1', 'd1'), 'r1_d1');
    });

    test('CommitmentModel travel status', () {
      final c = CommitmentModel.fromMap({'status': 'agreed', 'travelStatus': 'on_the_way'},
          requestId: 'r1', donorId: 'd1');
      expect(c.isOnTheWay, isTrue);
      expect(c.hasArrived, isFalse);
      expect(CommitmentModel.fromMap({'status': 'agreed'}, requestId: 'r', donorId: 'd').travelStatus,
          'none');
      expect(CommitmentModel.fromMap({'travelStatus': 'bogus'}, requestId: 'r', donorId: 'd').travelStatus,
          'none');
      expect(CommitmentModel.fromMap({'travelStatus': 'arrived'}, requestId: 'r', donorId: 'd').hasArrived,
          isTrue);
    });
  });
}
