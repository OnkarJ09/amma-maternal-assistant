import 'package:amma_app/models/activity_reading.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ActivityReading.fromThingSpeak', () {
    test('parses Channel 2 (3604886) classification and event fields', () {
      final entry = ActivityReading.fromThingSpeak({
        'entry_id': 15,
        'created_at': '2026-12-01T14:15:30Z',
        'field1': '4',
        'field2': '0',
        'field3': '1',
        'field4': '0',
        'field5': '1',
        'field6': '7',
      });

      expect(entry.entryId, 15);
      expect(entry.activity, MaternalActivity.lying);
      expect(entry.activity.shortLabel, 'LYING');
      expect(entry.maternalMotionFlag, isFalse);
      expect(entry.leftEventFlag, isTrue);
      expect(entry.rightEventFlag, isFalse);
      expect(entry.combinedEventFlag, isTrue);
      expect(entry.combinedEventCount, 7);
    });

    test('maps all activity codes 0..6 correctly', () {
      expect(MaternalActivity.fromCode(0), MaternalActivity.unknown);
      expect(MaternalActivity.fromCode(1), MaternalActivity.sitting);
      expect(MaternalActivity.fromCode(2), MaternalActivity.standing);
      expect(MaternalActivity.fromCode(3), MaternalActivity.walking);
      expect(MaternalActivity.fromCode(4), MaternalActivity.lying);
      expect(MaternalActivity.fromCode(5), MaternalActivity.sitStand);
      expect(MaternalActivity.fromCode(6), MaternalActivity.moving);
      expect(MaternalActivity.fromCode(99), MaternalActivity.unknown);
    });
  });
}
