import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/activity_reading.dart';
import '../models/sensor_reading.dart';

class ThingSpeakTelemetryBundle {
  const ThingSpeakTelemetryBundle({
    required this.readings,
    required this.activityReadings,
  });

  final List<SensorReading> readings;
  final List<ActivityReading> activityReadings;
}

class ThingSpeakService {
  ThingSpeakService({
    http.Client? client,
    this.channelId = '3465279',
    this.activityChannelId = '3604886',
    this.readApiKey = const String.fromEnvironment('THINGSPEAK_READ_API_KEY'),
    this.activityReadApiKey =
        const String.fromEnvironment('THINGSPEAK_ACTIVITY_READ_API_KEY'),
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final String channelId;
  final String activityChannelId;
  final String readApiKey;
  final String activityReadApiKey;

  Uri _feedsUri(String targetChannelId, String apiKey, {int results = 30}) {
    return Uri.https(
      'api.thingspeak.com',
      '/channels/$targetChannelId/feeds.json',
      {
        'results': '$results',
        if (apiKey.isNotEmpty) 'api_key': apiKey,
      },
    );
  }

  Future<List<Map<String, dynamic>>> _fetchRawFeeds(
    String targetChannelId,
    String apiKey, {
    int results = 30,
  }) async {
    final response = await _client
        .get(_feedsUri(targetChannelId, apiKey, results: results))
        .timeout(const Duration(seconds: 12));

    if (response.statusCode != 200) {
      throw ThingSpeakException(
        'ThingSpeak channel $targetChannelId returned HTTP ${response.statusCode}.',
      );
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> || decoded['feeds'] is! List) {
      throw ThingSpeakException(
        'Unexpected response from ThingSpeak channel $targetChannelId.',
      );
    }

    return (decoded['feeds'] as List).whereType<Map<String, dynamic>>().toList();
  }

  Future<List<SensorReading>> fetchReadings({int results = 30}) async {
    final feeds = await _fetchRawFeeds(channelId, readApiKey, results: results);
    final readings = feeds
        .map(SensorReading.fromThingSpeak)
        .where((reading) => reading.timestamp.millisecondsSinceEpoch > 0)
        .toList()
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
    return readings;
  }

  Future<List<ActivityReading>> fetchActivityReadings({int results = 30}) async {
    final feeds = await _fetchRawFeeds(
      activityChannelId,
      activityReadApiKey,
      results: results,
    );
    final activities = feeds
        .map(ActivityReading.fromThingSpeak)
        .where((entry) => entry.timestamp.millisecondsSinceEpoch > 0)
        .toList()
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
    return activities;
  }

  /// Fetches Channel 1 (raw sensor telemetry) and Channel 2 (activity & events)
  /// concurrently, correlating each sensor frame with its nearest classification.
  Future<ThingSpeakTelemetryBundle> fetchAllTelemetry({int results = 60}) async {
    final readingsFuture = fetchReadings(results: results);
    final activityFuture = fetchActivityReadings(results: results).catchError(
      (_) => <ActivityReading>[],
    );

    final readings = await readingsFuture;
    final activities = await activityFuture;

    if (activities.isEmpty) {
      return ThingSpeakTelemetryBundle(
        readings: readings,
        activityReadings: activities,
      );
    }

    final correlated = readings.map((r) {
      ActivityReading? nearest;
      var bestDiffMs = 25000; // Channels are staggered by 10s in AMMA_Proto5_V5.ino
      for (final act in activities) {
        final diffMs = r.timestamp.difference(act.timestamp).inMilliseconds.abs();
        if (diffMs <= bestDiffMs) {
          bestDiffMs = diffMs;
          nearest = act;
        }
      }
      return nearest != null ? r.copyWith(activity: nearest.activity) : r;
    }).toList();

    return ThingSpeakTelemetryBundle(
      readings: correlated,
      activityReadings: activities,
    );
  }

  void close() => _client.close();
}

class ThingSpeakException implements Exception {
  const ThingSpeakException(this.message);
  final String message;

  @override
  String toString() => message;
}
