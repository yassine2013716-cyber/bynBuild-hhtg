import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'adhkar_page.dart';
import 'notifier.dart';
import 'prayer.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Notifier.init();
  runApp(const App());
}

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    ThemeData th(Brightness b) =>
        ThemeData(useMaterial3: true, colorSchemeSeed: const Color(0xFF0B6E4F), brightness: b);
    return MaterialApp(
      title: 'مواقيت الصلاة',
      debugShowCheckedModeBanner: false,
      theme: th(Brightness.light),
      darkTheme: th(Brightness.dark),
      builder: (c, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
      home: const Home(),
    );
  }
}

class _Err implements Exception {
  final String m;
  _Err(this.m);
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  Cfg cfg = Cfg();
  bool ready = false, busy = false;
  String? err;
  Timer? timer;
  DateTime now = DateTime.now();
  DateTime? lastSched;
  int pending = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => now = DateTime.now());
    });
    _init();
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed &&
        cfg.lat != null &&
        (lastSched == null || DateTime.now().difference(lastSched!).inHours >= 12)) {
      _resched(silent: true);
    }
  }

  Future<void> _init() async {
    cfg = await Cfg.load();
    if (mounted) setState(() => ready = true);
    final ok = await Notifier.askPermissions();
    if (!ok && mounted) setState(() => err = 'الإشعارات غير مفعّلة. فعّلها من إعدادات الهاتف ليعمل التطبيق.');
    if (cfg.lat == null) {
      await _locate();
    } else {
      await _resched(silent: true);
    }
  }

  Future<void> _resched({bool silent = false}) async {
    final n = await Notifier.scheduleAll(cfg);
    lastSched = DateTime.now();
    pending = await Notifier.pendingCount();
    if (mounted) setState(() {});
    if (!silent && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تمت جدولة $n تنبيه للأيام القادمة')));
    }
  }

  Future<void> _locate() async {
    setState(() {
      busy = true;
      err = null;
    });
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw _Err('فعّل خدمة الموقع (GPS) في هاتفك ثم أعد المحاولة');
      }
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
      if (p == LocationPermission.denied || p == LocationPermission.deniedForever) {
        throw _Err('لا يمكن ضبط الأذان بدون إذن الموقع. فعّله من إعدادات التطبيق.');
      }
      Position pos;
      try {
        pos = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(accuracy: LocationAccuracy.low, timeLimit: Duration(seconds: 25)));
      } catch (_) {
        final l = await Geolocator.getLastKnownPosition();
        if (l == null) rethrow;
        pos = l;
      }
      cfg.lat = pos.latitude;
      cfg.lng = pos.longitude;
      await cfg.save();
      await _resched();
    } on _Err catch (e) {
      err = e.m;
    } catch (_) {
      err = 'تعذّر تحديد الموقع. تأكد من تفعيل GPS وحاول مرة أخرى.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _set(void Function() f) async {
    setState(f);
    await cfg.save();
    await _resched(silent: true);
  }

  String _cd(Duration d) {
    String p(int n) => n.toString().padLeft(2, '0');
    return '${p(d.inHours)}:${p(d.inMinutes % 60)}:${p(d.inSeconds % 60)}';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('مواقيت الصلاة والأذكار'), centerTitle: true),
      body: !ready
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              if (err != null)
                Card(
                  color: cs.errorContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(err!, style: TextStyle(color: cs.onErrorContainer)),
                  ),
                ),
              ..._body(cs),
            ]),
    );
  }

  List<Widget> _body(ColorScheme cs) {
    final w = <Widget>[];
    DayTimes? t;
    if (cfg.lat != null) {
      final today = DateTime(now.year, now.month, now.day);
      t = computeTimes(today, cfg.lat!, cfg.lng!, kMethods[cfg.method]);
      final list = [('الفجر', t.fajr), ('الظهر', t.dhuhr), ('العصر', t.asr), ('المغرب', t.maghrib), ('العشاء', t.isha)];
      var nextName = 'الفجر';
      DateTime? nextTime;
      for (final e in list) {
        if (e.$2.isAfter(now)) {
          nextName = e.$1;
          nextTime = e.$2;
          break;
        }
      }
      nextTime ??= computeTimes(today.add(const Duration(days: 1)), cfg.lat!, cfg.lng!, kMethods[cfg.method]).fajr;
      w.add(Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(colors: [Color(0xFF0B6E4F), Color(0xFF138A66)]),
        ),
        child: Column(children: [
          Text('الصلاة القادمة: $nextName', style: const TextStyle(color: Colors.white, fontSize: 18)),
          const SizedBox(height: 6),
          Text(fmt(nextTime), style: const TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Text('بعد ${_cd(nextTime.difference(now))}', style: const TextStyle(color: Colors.white70, fontSize: 16)),
        ]),
      ));
      w.add(const SizedBox(height: 12));
      w.add(Card(
        child: Column(children: [
          for (final e in [list[0], ('الشروق', t.sunrise), ...list.sublist(1)])
            ListTile(
              leading: Icon(e.$1 == 'الشروق' ? Icons.wb_twilight : Icons.access_time, color: cs.primary),
              title: Text(e.$1),
              trailing: Text(fmt(e.$2), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
              selected: e.$1 == nextName,
            ),
        ]),
      ));
    } else if (!busy) {
      w.add(const Card(
          child: Padding(
              padding: EdgeInsets.all(16), child: Text('اضغط «تحديد موقعي» ليضبط التطبيق أوقات الأذان في منطقتك.'))));
    }
    w.add(const SizedBox(height: 12));
    w.add(Card(
      child: ListTile(
        leading: Icon(Icons.menu_book, color: cs.primary),
        title: const Text('الأذكار والأدعية'),
        subtitle: const Text('أذكار حسب التصنيف مع المصادر'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdhkarPage())),
      ),
    ));
    w.add(const SizedBox(height: 12));
    w.add(Card(
      child: ListTile(
        leading: Icon(Icons.location_on, color: cs.primary),
        title: Text(cfg.lat == null ? 'الموقع غير محدد' : 'الموقع محفوظ (يعمل بدون إنترنت)'),
        subtitle: cfg.lat == null ? null : Text('${cfg.lat!.toStringAsFixed(3)} ، ${cfg.lng!.toStringAsFixed(3)}\nتنبيهات مجدولة: $pending'),
        trailing: busy
            ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
            : FilledButton(onPressed: _locate, child: const Text('تحديد موقعي')),
      ),
    ));
    w.add(const SizedBox(height: 12));
    w.add(Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: DropdownButtonFormField<int>(
              value: cfg.method,
              decoration: const InputDecoration(labelText: 'طريقة الحساب', border: OutlineInputBorder()),
              items: [for (var i = 0; i < kMethods.length; i++) DropdownMenuItem(value: i, child: Text(kMethods[i].name))],
              onChanged: (v) => v == null ? null : _set(() => cfg.method = v),
            ),
          ),
          SwitchListTile(
              title: const Text('تنبيه وقت الصلاة (آية أو حديث)'),
              value: cfg.prayer,
              onChanged: (v) => _set(() => cfg.prayer = v)),
          SwitchListTile(
              title: const Text('أدعية كل نصف ساعة إلى ساعة ونصف'),
              value: cfg.duas,
              onChanged: (v) => _set(() => cfg.duas = v)),
          SwitchListTile(
              title: const Text('أذكار الصباح والمساء'),
              value: cfg.adhkar,
              onChanged: (v) => _set(() => cfg.adhkar = v)),
          Padding(
            padding: const EdgeInsets.all(8),
            child: OutlinedButton.icon(
                onPressed: Notifier.test, icon: const Icon(Icons.notifications_active), label: const Text('تجربة إشعار')),
          ),
        ]),
      ),
    ));
    w.add(const Padding(
      padding: EdgeInsets.all(12),
      child: Text(
        'افتح التطبيق مرة في الأسبوع لتجديد الجدولة، وأوقف توفير البطارية للتطبيق من إعدادات الهاتف حتى تصل التنبيهات في وقتها.',
        style: TextStyle(fontSize: 12),
        textAlign: TextAlign.center,
      ),
    ));
    return w;
  }
}
