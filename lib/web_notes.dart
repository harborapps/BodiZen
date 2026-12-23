import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'store.dart';
import 'theme.dart';

class UpdateNote {
  final String id, title, body;
  const UpdateNote(this.id, this.title, this.body);
}

/// Newest first. Only the latest five are shown.
const updateNotes = <UpdateNote>[
  UpdateNote('b0.6', 'Your personal trainer', 'A new dark look. Workouts now open with a daily plan (Push, Pull, Legs, Core or Full Body) picked from your most rested muscles, with front and back muscle maps, a recovery view and a muscle diagram on every exercise. Set your equipment, swap the plan or get a new mix. Trainer check-ins: up to 6 notifications a day at times you choose (Settings, Notifications).'),
  UpdateNote('b0.5', 'Tracker, breathing, water, blood pressure and desk breaks', 'Fitness has a new Tracker for sets, reps, weights and cardio, with last time\'s numbers, routines, a rest timer and personal bests. A new Breathe tab has six guided patterns. A new Health tab holds Body, Water (with reminders), Blood pressure (with a PDF report for your doctor) and Desk breaks (stretch and posture reminders). Goals can tick themselves from all of them.'),
  UpdateNote('b0.4', 'Goals that tick themselves', 'Link a goal to a workout, the Calm timer, a weigh-in or measurements, and it ticks itself when you do it. Exercises added to goals tick when you check them off in a workout.'),
  UpdateNote('b0.3', 'Goal ideas', 'The Goals tab now explains how it works and suggests body and health goals, some picked from your own week (workouts, weigh-ins, calm minutes). Add any of them with one tap.'),
  UpdateNote('b0.2', 'A new look', 'BodiZen has its own logo and start-up animation: a calm, strong figure with a brain you can see, in warm sand and teal. You can turn the animation off in Settings.'),
  UpdateNote('b0.1', 'Welcome to BodiZen', 'BodiZen is the fitness and body-care side of Shell, now its own app: exercise guides, body tracking, pain and tension relief, goals and a calm timer. Find our other apps under About.'),
];

/// Always points at the newest release (each build is published as the latest release).
const apkUrl = 'https://github.com/harborapps/BodiZen/releases/latest/download/bodizen-arm64.apk';

const dataNoteText =
    'This web version saves everything only in this browser, on this device. Nothing is sent to any server, so no one else can see it, and it also cannot be recovered for you.\n\n'
    'Your data can be lost if you clear browser or site data, use a private window, switch browsers or phones, or (on iPhone) leave the site unused for a while without adding it to your Home Screen.\n\n'
    'To keep it safe:\n'
    '• Add this page to your Home Screen (Share > Add to Home Screen).\n'
    '• Use the menu ⋮ > Settings > Export regularly and keep the zip file somewhere you trust.\n'
    '• To restore or move to another device, use Import in the same place.\n\n'
    'The Android app also has notifications, app lock and optional encrypted backup.';

Set<String> _cleared(Store p) => (p.getStringList('notes_cleared') ?? <String>[]).toSet();

const _dlNote = UpdateNote('dl', 'Have Android? Download the native app', 'The Android app adds reminders, app lock and optional encrypted backup.');

List<UpdateNote> _visible(Store p) {
  final c = _cleared(p);
  return [if (kIsWeb) _dlNote, ...updateNotes.take(5)].where((n) => !c.contains(n.id)).toList();
}

int noteCount(Store p) => _visible(p).length + (kIsWeb ? 1 : 0); // +1 for the permanent data note (web only)

/// Bell button with a red count, for the top-left of the web app.
class NotesButton extends StatelessWidget {
  final Store prefs;
  final VoidCallback onChanged;
  const NotesButton({super.key, required this.prefs, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final n = noteCount(prefs);
    return IconButton(
      tooltip: 'Notifications',
      onPressed: () async {
        await showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (_) => NotesSheet(prefs: prefs),
        );
        onChanged();
      },
      icon: Stack(clipBehavior: Clip.none, children: [
        const Icon(Icons.notifications_outlined),
        if (n > 0) Positioned(
          right: -6,
          top: -5,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(color: Colors.red, borderRadius: BorderRadius.circular(10)),
            child: Text('$n', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
          ),
        ),
      ]),
    );
  }
}

class NotesSheet extends StatefulWidget {
  final Store prefs;
  const NotesSheet({super.key, required this.prefs});
  @override
  State<NotesSheet> createState() => _NotesSheetState();
}

class _NotesSheetState extends State<NotesSheet> {
  bool get _min => widget.prefs.getBool('data_note_min') ?? false;

  Future<void> _clear(String id) async {
    final c = _cleared(widget.prefs)..add(id);
    await widget.prefs.setStringList('notes_cleared', c.toList());
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final list = _visible(widget.prefs);
    final dark = isDark(context);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.8),
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
          Row(children: [
            const Expanded(child: Text('Notifications', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
            if (list.isNotEmpty)
              TextButton(
                onPressed: () async {
                  final c = _cleared(widget.prefs)..addAll(list.map((e) => e.id));
                  await widget.prefs.setStringList('notes_cleared', c.toList());
                  setState(() {});
                },
                child: const Text('Clear updates'),
              ),
          ]),
          // Permanent note: can be minimized, never removed.
          if (kIsWeb) Card(
            elevation: 0,
            color: tint(context, const Color(0xFFFFF8D6)),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                InkWell(
                  onTap: () async {
                    await widget.prefs.setBool('data_note_min', !_min);
                    setState(() {});
                  },
                  child: Row(children: [
                    Container(width: 12, height: 12, decoration: const BoxDecoration(color: Color(0xFFF5B800), shape: BoxShape.circle)),
                    const SizedBox(width: 10),
                    const Expanded(child: Text('How your data is stored on the web', style: TextStyle(fontWeight: FontWeight.w700))),
                    Icon(_min ? Icons.expand_more : Icons.expand_less),
                  ]),
                ),
                if (!_min) Padding(padding: const EdgeInsets.only(top: 10), child: Text(dataNoteText, style: TextStyle(height: 1.4, color: dark ? null : Colors.black87))),
              ]),
            ),
          ),
          for (final n in list)
            Card(
              elevation: 0,
              color: cardBg(context),
              child: ListTile(
                leading: const Icon(Icons.new_releases_outlined, color: Color(0xFF21877C)),
                title: Text(n.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: n.id == 'dl'
                    ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(n.body),
                        TextButton.icon(onPressed: () => launchUrl(Uri.parse(apkUrl), mode: LaunchMode.externalApplication), icon: const Icon(Icons.download), label: const Text('Download the latest Android app')),
                      ])
                    : Text(n.body),
                isThreeLine: true,
                trailing: IconButton(tooltip: 'Clear', icon: const Icon(Icons.close), onPressed: () => _clear(n.id)),
              ),
            ),
          if (list.isEmpty) const Padding(padding: EdgeInsets.only(top: 12), child: Text('No new updates.', style: TextStyle(color: Colors.grey))),
        ]),
      ),
    );
  }
}
