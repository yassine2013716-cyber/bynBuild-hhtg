import 'dart:math';

class Method {
  final String name;
  final double fajr, isha;
  final int ishaMin;
  const Method(this.name, this.fajr, this.isha, [this.ishaMin = 0]);
}

const kMethods = <Method>[
  Method('أم القرى (السعودية)', 18.5, 0, 90),
  Method('رابطة العالم الإسلامي', 18, 17),
  Method('الهيئة المصرية', 19.5, 17.5),
  Method('كراتشي', 18, 18),
  Method('أمريكا الشمالية', 15, 15),
  Method('الكويت', 18, 17.5),
  Method('قطر', 18, 0, 90),
  Method('الخليج / دبي', 18.2, 18.2),
];

class DayTimes {
  final DateTime fajr, sunrise, dhuhr, asr, maghrib, isha;
  const DayTimes(this.fajr, this.sunrise, this.dhuhr, this.asr, this.maghrib, this.isha);
}

double _rad(double d) => d * pi / 180;
double _deg(double r) => r * 180 / pi;
double _fix(double a, double b) {
  a = a - b * (a / b).floorToDouble();
  return a < 0 ? a + b : a;
}

double _julian(int y, int m, int d) {
  if (m <= 2) {
    y -= 1;
    m += 12;
  }
  final a = (y / 100).floor();
  final b = 2 - a + (a / 4).floor();
  return (365.25 * (y + 4716)).floor() + (30.6001 * (m + 1)).floor() + d + b - 1524.5;
}

List<double> _sun(double jd) {
  final d = jd - 2451545.0;
  final g = _fix(357.529 + 0.98560028 * d, 360);
  final q = _fix(280.459 + 0.98564736 * d, 360);
  final l = _fix(q + 1.915 * sin(_rad(g)) + 0.020 * sin(_rad(2 * g)), 360);
  final e = 23.439 - 0.00000036 * d;
  final ra = _fix(_deg(atan2(cos(_rad(e)) * sin(_rad(l)), cos(_rad(l)))) / 15, 24);
  final eqt = q / 15 - ra;
  final decl = _deg(asin(sin(_rad(e)) * sin(_rad(l))));
  return [decl, eqt];
}

double _noon(double jd, double t) => _fix(12 - _sun(jd + t)[1], 24);

double _angleTime(double jd, double lat, double angle, double t, bool ccw) {
  final decl = _sun(jd + t)[0];
  final noon = _noon(jd, t);
  final arg = ((-sin(_rad(angle)) - sin(_rad(decl)) * sin(_rad(lat))) /
          (cos(_rad(decl)) * cos(_rad(lat))))
      .clamp(-1.0, 1.0)
      .toDouble();
  final h = _deg(acos(arg)) / 15;
  return noon + (ccw ? -h : h);
}

double _asr(double jd, double lat, double t) {
  final decl = _sun(jd + t)[0];
  final angle = -_deg(atan(1 / (1 + tan(_rad((lat - decl).abs())))));
  return _angleTime(jd, lat, angle, t, false);
}

DayTimes computeTimes(DateTime day, double lat, double lng, Method m) {
  final tzh = DateTime(day.year, day.month, day.day, 12).timeZoneOffset.inMinutes / 60.0;
  final jd = _julian(day.year, day.month, day.day) - lng / 360.0;
  var t = <String, double>{'fajr': 5, 'sunrise': 6, 'dhuhr': 12, 'asr': 13, 'sunset': 18, 'isha': 18};
  for (var i = 0; i < 2; i++) {
    double p(String k) => t[k]! / 24;
    t = {
      'fajr': _angleTime(jd, lat, m.fajr, p('fajr'), true),
      'sunrise': _angleTime(jd, lat, 0.833, p('sunrise'), true),
      'dhuhr': _noon(jd, p('dhuhr')),
      'asr': _asr(jd, lat, p('asr')),
      'sunset': _angleTime(jd, lat, 0.833, p('sunset'), false),
      'isha': _angleTime(jd, lat, m.ishaMin > 0 ? 0.833 : m.isha, p('isha'), false),
    };
  }
  double adj(double h) => h + tzh - lng / 15;
  final sunset = adj(t['sunset']!);
  final isha = m.ishaMin > 0 ? sunset + m.ishaMin / 60 : adj(t['isha']!);
  DateTime dt(double h) {
    final mins = (_fix(h, 24) * 60).round();
    return DateTime(day.year, day.month, day.day).add(Duration(minutes: mins));
  }

  return DayTimes(dt(adj(t['fajr']!)), dt(adj(t['sunrise']!)), dt(adj(t['dhuhr']!) + 1 / 60),
      dt(adj(t['asr']!)), dt(sunset), dt(isha));
}

String fmt(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'ص' : 'م'}';
}
