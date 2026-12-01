import 'dart:convert';

import 'package:amma_app/services/thingspeak_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('fetches and sorts ThingSpeak feeds', () async {
    final client = MockClient((request) async {
      expect(request.url.host, 'api.thingspeak.com');
      expect(request.url.path, '/channels/3465279/feeds.json');
      return http.Response(jsonEncode({
        'feeds': [
          {'entry_id': 2, 'created_at': '2026-10-14T08:02:00Z', 'field1': '20'},
          {'entry_id': 1, 'created_at': '2026-10-14T08:01:00Z', 'field1': '10'},
        ],
      }), 200);
    });
    final service = ThingSpeakService(client: client);

    final readings = await service.fetchReadings();

    expect(readings.map((r) => r.entryId).toList(), [1, 2]);
    service.close();
  });

  test('fetches both Channel 1 (3465279) and Channel 2 (3604886) telemetry',
      () async {
    final client = MockClient((request) async {
      if (request.url.path == '/channels/3465279/feeds.json') {
        return http.Response(jsonEncode({
          'feeds': [
            {
              'entry_id': 1,
              'created_at': '2026-12-01T08:00:00Z',
              'field1': '1200',
              'field2': '1150',
              'field3': '0.1',
              'field4': '0.2',
              'field5': '9.8',
              'field6': '0.01',
              'field7': '0.02',
              'field8': '0.01',
            },
          ],
        }), 200);
      }
      if (request.url.path == '/channels/3604886/feeds.json') {
        return http.Response(jsonEncode({
          'feeds': [
            {
              'entry_id': 1,
              'created_at': '2026-12-01T08:00:10Z',
              'field1': '4',
              'field2': '0',
              'field3': '0',
              'field4': '0',
              'field5': '0',
              'field6': '0',
            },
          ],
        }), 200);
      }
      return http.Response('not found', 404);
    });

    final service = ThingSpeakService(client: client);
    final bundle = await service.fetchAllTelemetry();

    expect(bundle.readings.length, 1);
    expect(bundle.activityReadings.length, 1);
    expect(bundle.readings.first.activity?.shortLabel, 'LYING');
    expect(bundle.readings.first.accelMagnitude, closeTo(9.8025, 0.01));
    expect(bundle.readings.first.gyroMagnitude, closeTo(0.0245, 0.01));
    service.close();
  });

  test('throws a useful error for non-200 responses', () async {
    final service = ThingSpeakService(
      client: MockClient((_) async => http.Response('denied', 403)),
    );

    expect(
      service.fetchReadings(),
      throwsA(isA<ThingSpeakException>()),
    );
    service.close();
  });
}
