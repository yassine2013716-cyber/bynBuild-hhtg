import 'dart:math';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'content.dart';
import 'prayer.dart';

class Cfg {
  double? lat, lng;
  int method = 0;
  bool prayer = true, duas = true, adhkar = true;

  static Future<Cfg> load() async {
    final p = await SharedPreferences.getInstance();
    final c = Cfg();
    c.lat = p.getDouble('lat');
    c.lng = p.getDouble('lng');
    c.method = (p.getInt('method') ?? 0).clamp(0, kMethods.length - 1);
    c.prayer = p.getBool('prayer') ?? true;
    c.duas = p.getBool('duas') ?? true;
    c.adhkar = p.getBool('adhkar') ?? true;
    return c;
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    if (lat != null) await p.setDouble('lat', lat!);
    if (lng != null) await p.setDouble('lng', lng!);
    await p.setInt('method', method);
    await p.setBool('prayer', prayer);
    await p.setBool('duas', duas);
    await p.setBool('adhkar', adhkar);
  }
}

class Notifier {
  static final _p = FlutterLocalNotificationsPlugin();
  static AndroidFlutterLocalNotificationsPlugin? get _a =>
      _p.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  static Future<void> init() async {
    tzdata.initializeTimeZones();
    try {
      final name = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(name));
    } catch (_) {}
    await _p.initialize(const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')));
    final a = _a;
    if (a == null) return;
    await a.createNotificationChannel(
        const AndroidNotificationChannel('prayer2', 'تنبيه الصلاة', importance: Importance.max));
    await a.createNotificationChannel(
        const AndroidNotificationChannel('duas2', 'الأدعية', importance: Importance.high));
    await a.createNotificationChannel(
        const AndroidNotificationChannel('adhkar2', 'الأذكار', importance: Importance.high));
  }

  static Future<int> pendingCount() async {
    try {
      return (await _p.pendingNotificationRequests()).length;
    } catch (_) {
      return 0;
    }
  }

  static Future<bool> askPermissions() async {
    final a = _a;
    if (a == null) return true;
    final ok = await a.requestNotificationsPermission();
    try {
      if (await a.canScheduleExactNotifications() != true) {
        await a.requestExactAlarmsPermission();
      }
    } catch (_) {}
    return ok ?? true;
  }

  static NotificationDetails _d(String ch, String body) => NotificationDetails(
        android: AndroidNotificationDetails(ch, ch == 'prayer2' ? 'تنبيه الصلاة' : (ch == 'duas2' ? 'الأدعية' : 'الأذكار'),
            importance: ch == 'prayer2' ? Importance.max : Importance.high,
            priority: Priority.high,
            styleInformation: BigTextStyleInformation(body)),
      );

  static Future<void> test() async {
    final m = kPrayerMsgs[Random().nextInt(kPrayerMsgs.length)];
    final body = '${m.t}\n${m.s}';
    await _p.show(1, 'تجربة: حان الآن وقت الصلاة', body, _d('prayer2', body));
  }

  /// يجدول تنبيهات 7 أيام قادمة. يرجع عدد التنبيهات.
  static Future<int> scheduleAll(Cfg c) async {
    await _p.cancelAll();
    if (c.lat == null || c.lng == null) return 0;
    final now = DateTime.now();
    final rnd = Random();
    final method = kMethods[c.method];
    var id = 100;
    var n = 0;

    Future<void> put(DateTime when, String title, String body, String ch) async {
      if (!when.isAfter(now.add(const Duration(seconds: 5)))) return;
      final date = tz.TZDateTime.from(when, tz.local);
      final det = _d(ch, body);
      try {
        await _p.zonedSchedule(id, title, body, date, det,
            androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
            uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime);
      } catch (_) {
        try {
          await _p.zonedSchedule(id, title, body, date, det,
              androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
              uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime);
        } catch (_) {
          return;
        }
      }
      id++;
      n++;
    }

    final msgs = List<Msg>.of(kPrayerMsgs)..shuffle(rnd);
    var k = 0;
    final duaQ = <Msg>[];

    Future<void> adhkarSeq(DateTime start, List<Msg> items, String title) async {
      var at = start;
      var i = 0;
      while (i < items.length) {
        final cnt = (items.length - i > 1 && rnd.nextBool()) ? 2 : 1;
        final body = items.sublist(i, i + cnt).map((m) => '${m.t}\n(${m.s})').join('\n\n');
        i += cnt;
        await put(at, title, body, 'adhkar2');
        at = at.add(Duration(minutes: 20 + rnd.nextInt(16)));
      }
    }

    for (var d = 0; d < 7; d++) {
      final day = DateTime(now.year, now.month, now.day + d);
      final t = computeTimes(day, c.lat!, c.lng!, method);

      if (c.prayer) {
        final list = [('الفجر', t.fajr), ('الظهر', t.dhuhr), ('العصر', t.asr), ('المغرب', t.maghrib), ('العشاء', t.isha)];
        for (final e in list) {
          final m = msgs[k % msgs.length];
          k++;
          await put(e.$2, 'حان الآن وقت صلاة ${e.$1}', '${m.t}\n${m.s}', 'prayer2');
        }
      }

      if (c.adhkar) {
        await adhkarSeq(t.fajr.add(const Duration(minutes: 20)), kMorning, 'من أذكار الصباح');
        await adhkarSeq(t.asr.add(const Duration(minutes: 30)), kEvening, 'من أذكار المساء');
      }

      if (c.duas) {
        var at = t.sunrise.add(Duration(minutes: 15 + rnd.nextInt(25)));
        final end = t.isha.add(const Duration(minutes: 60));
        while (at.isBefore(end)) {
          if (duaQ.isEmpty) duaQ.addAll(List<Msg>.of(kDuas)..shuffle(rnd));
          final m = duaQ.removeLast();
          await put(at, 'دعاء', '${m.t}\n(${m.s})', 'duas2');
          at = at.add(Duration(minutes: 30 + rnd.nextInt(61)));
        }
      }
    }
    return n;
  }
}
