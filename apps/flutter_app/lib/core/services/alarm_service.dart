import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'alarm_sound_stub.dart'
    if (dart.library.html) 'alarm_sound_web.dart' as alarm_sound;

class AlarmService {
  static final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  static bool _initialized = false;

  static Future<void> initialize() async {
    if (_initialized) return;

    await alarm_sound.initializeAlarmSound();

    if (kIsWeb) {
      _initialized = true;
      return;
    }

    const android = AndroidInitializationSettings('@mipmap/ic_launcher');

    const settings = InitializationSettings(
      android: android,
    );

    await _notifications.initialize(settings);
    _initialized = true;
  }

  static Future<void> unlockSound() async {
    await initialize();
    await alarm_sound.unlockAlarmSound();
  }

  static Future<void> testAlarm({
    String title = '💊 MedGuardian',
    String body = 'Es hora de tomar tu medicamento.',
  }) async {
    await initialize();

    await alarm_sound.playAlarmSound(
      title: title,
      body: body,
    );

    if (kIsWeb) return;

    const android = AndroidNotificationDetails(
      'medguardian_alarm',
      'Alarmas',
      channelDescription: 'Recordatorios de medicamentos',
      importance: Importance.max,
      priority: Priority.max,
      playSound: true,
    );

    const details = NotificationDetails(
      android: android,
    );

    await _notifications.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title,
      body,
      details,
    );
  }
}
