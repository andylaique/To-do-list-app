import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'store.dart';

class Notifier {
  static final _p = FlutterLocalNotificationsPlugin();
  static const _pre = [1440, 60, 15, 0];      // minutes before start
  static const _nag = [15, 30, 60, 120];      // minutes after start, until marked done

  static Future<void> init() async {
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation(await FlutterTimezone.getLocalTimezone()));
    await _p.initialize(const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(),
    ));
    final android = _p.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestNotificationsPermission();
    await android?.requestExactAlarmsPermission();
    await _scheduleDailyReview();
  }

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails('zeta_reminders', 'Zeta reminders',
        importance: Importance.max, priority: Priority.high),
    iOS: DarwinNotificationDetails(),
  );

  static Future<void> _at(int id, String title, String body, DateTime when) async {
    if (when.isBefore(DateTime.now())) return;
    await _p.zonedSchedule(id, title, body, tz.TZDateTime.from(when, tz.local), _details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime);
  }

  static Future<void> schedule(Ev e) async {
    await cancel(e);
    for (var i = 0; i < _pre.length; i++) {
      final m = _pre[i];
      await _at(e.n * 10 + i, m == 0 ? 'Now: ${e.title}' : 'Upcoming: ${e.title}',
          m == 0 ? 'Starting now' : 'In ${m >= 60 ? '${m ~/ 60} h' : '$m min'}', e.start.subtract(Duration(minutes: m)));
    }
    for (var i = 0; i < _nag.length; i++) {
      await _at(e.n * 10 + 4 + i, 'Still pending: ${e.title}', 'Mark it done or postpone it.', e.start.add(Duration(minutes: _nag[i])));
    }
  }

  static Future<void> cancel(Ev e) async {
    for (var i = 0; i < 8; i++) { await _p.cancel(e.n * 10 + i); }
  }

  static Future<void> _scheduleDailyReview() async {
    var t = tz.TZDateTime.now(tz.local);
    t = tz.TZDateTime(tz.local, t.year, t.month, t.day, 20);
    if (t.isBefore(tz.TZDateTime.now(tz.local))) t = t.add(const Duration(days: 1));
    await _p.zonedSchedule(999999, 'Zeta · end-of-day review', 'Mark what you finished and postpone the rest.', t, _details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.time);
  }
}
