import 'dart:math';

import 'activity_reading.dart';

class SensorReading {
  const SensorReading({
    required this.entryId,
    required this.timestamp,
    this.plRaw,
    this.prRaw,
    this.mlMagnitude,
    this.mrMagnitude,
    this.mlX,
    this.mlY,
    this.mrX,
    this.mrY,
    this.ax,
    this.ay,
    this.az,
    this.gx,
    this.gy,
    this.gz,
    this.activity,
  });

  final int entryId;
  final DateTime timestamp;
  final double? plRaw;
  final double? prRaw;

  // Legacy / BLE dual-IMU fields
  final double? mlMagnitude;
  final double? mrMagnitude;
  final double? mlX;
  final double? mlY;
  final double? mrX;
  final double? mrY;

  // Proto 5 Channel 1 (3465279) single-MPU 6-axis IMU fields
  final double? ax;
  final double? ay;
  final double? az;
  final double? gx;
  final double? gy;
  final double? gz;

  // Optional correlated activity classification from Channel 2 (3604886)
  final MaternalActivity? activity;

  /// ADS1115 GAIN_ONE converts 16-bit signed ADC count to volts (±4.096 V / 32768)
  double? get plVoltage => plRaw == null ? null : plRaw! * 0.000125;
  double? get prVoltage => prRaw == null ? null : prRaw! * 0.000125;

  /// 3-axis accelerometer magnitude in m/s² when Proto 5 XYZ fields are present.
  double? get accelMagnitude {
    if (ax == null || ay == null || az == null) return null;
    return sqrt(ax! * ax! + ay! * ay! + az! * az!);
  }

  /// 3-axis gyroscope RMS/magnitude in rad/s when Proto 5 gyro fields are present.
  double? get gyroMagnitude {
    if (gx == null || gy == null || gz == null) return null;
    return sqrt(gx! * gx! + gy! * gy! + gz! * gz!);
  }

  SensorReading copyWith({MaternalActivity? activity}) {
    return SensorReading(
      entryId: entryId,
      timestamp: timestamp,
      plRaw: plRaw,
      prRaw: prRaw,
      mlMagnitude: mlMagnitude,
      mrMagnitude: mrMagnitude,
      mlX: mlX,
      mlY: mlY,
      mrX: mrX,
      mrY: mrY,
      ax: ax,
      ay: ay,
      az: az,
      gx: gx,
      gy: gy,
      gz: gz,
      activity: activity ?? this.activity,
    );
  }

  factory SensorReading.fromThingSpeak(Map<String, dynamic> json) {
    double? number(String key) {
      final value = json[key];
      if (value == null || value.toString().trim().isEmpty) return null;
      return double.tryParse(value.toString());
    }

    final f3 = number('field3');
    final f4 = number('field4');
    final f5 = number('field5');
    final f6 = number('field6');
    final f7 = number('field7');
    final f8 = number('field8');

    return SensorReading(
      entryId: int.tryParse('${json['entry_id'] ?? 0}') ?? 0,
      timestamp: DateTime.tryParse('${json['created_at'] ?? ''}')?.toLocal() ??
          DateTime.fromMillisecondsSinceEpoch(0),
      plRaw: number('field1'),
      prRaw: number('field2'),
      mlMagnitude: f3,
      mrMagnitude: f4,
      mlX: f5,
      mlY: f6,
      mrX: f7,
      mrY: f8,
      ax: f3,
      ay: f4,
      az: f5,
      gx: f6,
      gy: f7,
      gz: f8,
    );
  }
}
