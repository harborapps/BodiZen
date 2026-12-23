import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'about.dart';
import 'breathe.dart';
import 'checkins.dart';
import 'desk.dart';
import 'health.dart';
import 'water.dart';
import 'cloud.dart';
import 'export.dart';
import 'exercise.dart';
import 'extras_ui.dart';
import 'lock.dart';
import 'onboarding.dart';
import 'planner.dart';
import 'common.dart';
import 'review.dart';
import 'rough.dart';
import 'setup.dart';
import 'splash.dart';
import 'store.dart';
import 'tabs.dart';
import 'theme.dart';
import 'web_notes.dart';

final notifications = FlutterLocalNotificationsPlugin();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb) {
    tzdata.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.getLocation(await FlutterTimezone.getLocalTimezone()));
    } catch (_) {}
    await notifications.initialize(const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher'), iOS: DarwinInitializationSettings()));
  }
  notifier = notifications;
  runApp(const BodiZenApp());
}

class BodiZenApp extends StatelessWidget {
  const BodiZenApp({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<(ThemeMode, double)>(
        valueListenable: look,
        builder: (context, v, _) => MaterialApp(
          title: 'BodiZen',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.light),
          darkTheme: buildTheme(Brightness.dark),
          themeMode: v.$1,
          builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(v.$2)), child: child!),
          home: const Root(),
        ),
      );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  Store? prefs;
  int tab = 0;
  TabConfig tabs = TabConfig(allTabs.map((t) => t.id).toList(), <String>{}, 'goals');
  bool inSettings = false;
  String? sex;
  String? age;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    prefs = await Store.getInstance();
    final p = prefs!;
    if (p.getString('first_run') == null) await p.setString('first_run', dayKey(DateTime.now()));
    sex = p.getString('sex');
    age = ageGroupFor(p);
    _loadTabs(first: true);
    await _schedule();
    if (mounted) setState(() {});
  }

  void _loadTabs({bool first = false}) {
    tabs = TabConfig.load(prefs!);
    final v = tabs.visible;
    if (first) tab = v.indexOf(tabs.start);
    if (tab < 0 || tab >= v.length) tab = 0;
  }

  bool get teen => age == 'teen';

  Widget _pageFor(String id) {
    switch (id) {
      case 'fitness':
        return FitnessPage(prefs: prefs!, sex: sex, teen: teen, onSex: _setSex);
      case 'breathe':
        return BreathePage(prefs: prefs!);
      case 'health':
        return HealthPage(prefs: prefs!, sex: sex, teen: teen, onSex: _setSex);
      default:
        return _goalsHome();
    }
  }

  Future<void> _setSex(String s) async {
    setState(() => sex = s);
    await prefs!.setString('sex', s);
  }

  Future<void> _askPermission() async {
    if (kIsWeb) return;
    await notifications.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
    await notifications.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()?.requestPermissions(alert: true, badge: true, sound: true);
  }

  Future<void> _schedule() async {
    if (kIsWeb) return;
    try {
      await schedulePlanner(notifications, prefs!);
      await scheduleExtras(notifications, prefs!);
      await scheduleWater(notifications, prefs!);
      await scheduleDesk(notifications, prefs!);
      await scheduleCheckins(notifications, prefs!);
    } catch (_) {}
  }

  Future<void> _confirmDelete() async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('Delete all data?'),
              content: const Text('This permanently erases your body log, workouts, goals and settings from this device. It cannot be undone. Export first if you want a copy.'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete everything')),
              ],
            ));
    if (ok != true) return;
    await prefs!.disableCloud();
    await prefs!.clear();
    await AppLock.clearPin();
    if (!kIsWeb) await notifications.cancelAll();
    if (!mounted) return;
    await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => const AlertDialog(title: Text('Data deleted'), content: Text('Close the app completely and reopen it to start fresh.')));
  }

  Widget title(String text) => Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(text, style: pageTitle));
  Widget panel(Widget child) => Card(elevation: 0, color: cardBg(context), child: Padding(padding: const EdgeInsets.all(18), child: child));

  @override
  Widget build(BuildContext context) {
    if (prefs == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    return Scaffold(
      appBar: AppBar(
        leading: inSettings ? IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => setState(() => inSettings = false)) : NotesButton(prefs: prefs!, onChanged: () => setState(() {})),
        title: Text(inSettings ? 'Settings' : 'BodiZen', style: const TextStyle(fontWeight: FontWeight.bold)),
        actions: inSettings
            ? null
            : [
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert),
                  iconSize: 20,
                  tooltip: 'Menu',
                  onSelected: (v) {
                    if (v == 'settings') {
                      setState(() => inSettings = true);
                    } else if (v == 'about') {
                      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const AboutPage()));
                    } else if (v == 'privacy') {
                      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const PrivacyPage()));
                    }
                  },
                  itemBuilder: (ctx) => const [
                    PopupMenuItem<String>(value: 'settings', child: Text('Settings')),
                    PopupMenuItem<String>(value: 'privacy', child: Text('Privacy notice')),
                    PopupMenuItem<String>(value: 'about', child: Text('About and our other apps')),
                  ],
                ),
              ],
      ),
      body: SafeArea(child: inSettings ? _settings() : IndexedStack(index: tab, children: [for (final id in tabs.visible) _pageFor(id)])),
      bottomNavigationBar: tabs.visible.length < 2
          ? null
          : NavigationBar(
              selectedIndex: tab,
              onDestinationSelected: (v) => setState(() {
                tab = v;
                inSettings = false;
              }),
              destinations: [for (final id in tabs.visible) NavigationDestination(icon: Icon(tabDef(id).icon), label: tabDef(id).label)],
            ),
    );
  }

  Widget _goalsHome() {
    final p = prefs!;
    return Column(children: [
      if (extraOn(p, 'egg'))
        ExpansionTile(
          title: const Text('Your progress', style: TextStyle(fontWeight: FontWeight.w600)),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          children: [HatchingEgg(prefs: p)],
        ),
      Expanded(
        child: PlannerPage(
          prefs: p,
          onChanged: () async {
            if (mounted) setState(() {});
            await _askPermission();
            await schedulePlanner(notifications, p);
          },
        ),
      ),
      if (extraOn(p, 'rough'))
        TextButton.icon(
          onPressed: () async {
            await Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => RoughDayPage(
                        prefs: p,
                        onChanged: () async {
                          await schedulePlanner(notifications, p);
                          if (mounted) setState(() {});
                        })));
          },
          icon: const Icon(Icons.favorite_border),
          label: const Text('Having a rough day?'),
        ),
    ]);
  }

  Widget _settings() => ListView(padding: const EdgeInsets.all(18), children: [
        title('Your profile'),
        panel(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Body type for exercise (required)', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          SegmentedButton<String>(
              emptySelectionAllowed: true,
              segments: const [ButtonSegment<String>(value: 'male', label: Text('Male')), ButtonSegment<String>(value: 'female', label: Text('Female'))],
              selected: sex == null ? <String>{} : {sex!},
              onSelectionChanged: (s) async {
                if (s.isNotEmpty) await _setSex(s.first);
              }),
          const SizedBox(height: 8),
          const Text('Needed to give you the exercises made for your body, and used for body-ratio guidance. Saved on this device only. You can change it any time.', style: TextStyle(fontSize: 12, color: Colors.grey)),
        ])),
        const SizedBox(height: 14),
        title('Age group'),
        panel(Text(teen
            ? 'Teen mode (ages 13–17), used with a parent or guardian’s approval. It hides weight and BMI tracking, advanced workouts and Deep Core Foundation exercises. The app switches to Adult mode automatically on your 18th birthday. Your birthday is only stored on this phone.'
            : 'Adult mode (18+).')),
        const SizedBox(height: 14),
        title('Notifications'),
        panel(CheckinsPanel(prefs: prefs!)),
        const SizedBox(height: 14),
        title('Look and extras'),
        panel(ExtrasPanel(prefs: prefs!, onChanged: () async {
          await _schedule();
          if (mounted) setState(() {});
        })),
        const SizedBox(height: 14),
        title('Opening animation'),
        panel(SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Show opening animation'),
            subtitle: const Text('A short intro (about 2 seconds) when the app opens.'),
            value: prefs!.getBool('splash_off') != true,
            onChanged: (v) async {
              await prefs!.setBool('splash_off', !v);
              setState(() {});
            })),
        const SizedBox(height: 14),
        title('Tabs'),
        panel(TabsEditor(prefs: prefs!, onChanged: () => setState(() => _loadTabs()))),
        const SizedBox(height: 14),
        title('Backup'),
        panel(CloudBackupPanel(prefs: prefs!)),
        const SizedBox(height: 14),
        title('App lock'),
        const LockSettingsPanel(),
        const SizedBox(height: 14),
        title('Privacy & your data'),
        const Text('This app never asks for your name, address, city, ZIP code, phone number, email or any account. Nothing is sent anywhere. Your data stays on this phone unless you choose to export it and share the file yourself.'),
        const SizedBox(height: 12),
        FilledButton.icon(onPressed: () => showExportDialog(context, prefs!), icon: const Icon(Icons.archive_outlined), label: const Text('Export my data (zip)')),
        const SizedBox(height: 8),
        OutlinedButton.icon(onPressed: () => importFromZip(context, prefs!), icon: const Icon(Icons.unarchive_outlined), label: const Text('Import from a backup zip')),
        const SizedBox(height: 8),
        OutlinedButton.icon(onPressed: _confirmDelete, icon: const Icon(Icons.delete_outline), label: const Text('Delete all my data')),
        const SizedBox(height: 12),
        const Text('Storage note: your data is encrypted on this phone, with the key kept in the Android Keystore. Google backup is off unless you turn it on above, and then only a passphrase-locked copy is uploaded. Uninstalling the app deletes its data, so export first if you want to keep it or move to a new phone.', style: TextStyle(fontSize: 12, color: Colors.grey)),
      ]);
}

class Root extends StatefulWidget {
  const Root({super.key});
  @override State<Root> createState() => _RootState();
}

class _RootState extends State<Root> {
  Store? store;
  String? age;
  bool ready = false;
  bool restore = false;
  bool splashDone = false;
  bool setupDone = false;
  @override void initState() {
    super.initState();
    Store.getInstance().then((s) async {
      if (!mounted) return;
      final fresh = !s.containsKey('birth_year');
      final has = fresh ? await Store.cloudBackupExists() : false;
      if (!mounted) return;
      applyLook(s);
      setState(() { store = s; age = ageGroupFor(s); setupDone = s.getBool('setup_done') == true; restore = has; ready = true; });
    });
  }
  @override Widget build(BuildContext context) {
    if (!ready) return const ColoredBox(color: Color(0xFF121419));
    final show = !splashDone && store!.getBool('splash_off') != true && !MediaQuery.of(context).disableAnimations;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      child: show
          ? SplashScreen(key: const ValueKey('splash'), onDone: () => setState(() => splashDone = true))
          : KeyedSubtree(key: const ValueKey('app'), child: _content(context)),
    );
  }

  Widget _content(BuildContext context) {
    if (restore) return RestoreScreen(prefs: store!, onDone: () => setState(() { restore = false; age = ageGroupFor(store!); setupDone = store!.getBool('setup_done') == true; }));
    if (age == 'child') return AgeGate(prefs: store!, blocked: true, onDone: (g) => setState(() => age = g));
    if (age == null) return AgeGate(prefs: store!, onDone: (g) => setState(() => age = g));
    if (!setupDone) return SetupPage(prefs: store!, onDone: () => setState(() => setupDone = true));
    return const LockGate(child: HomePage());
  }
}
