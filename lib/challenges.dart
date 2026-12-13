import 'package:flutter/material.dart';
import 'planner.dart';
import 'store.dart';

const challenges = <(String, String)>[
  ('Move every day', 'Walk or stretch for at least 10 minutes.'),
  ('Walk outside, no headphones', 'Walk outdoors for 20 minutes without a screen or audio.'),
  ('Morning stretch', 'Stretch your neck, shoulders, back and hips for five minutes after waking.'),
  ('Strength three times', 'Do one bodyweight workout from the Fitness tab, three days this week.'),
  ('Break up sitting', 'Stand up and move for two minutes every hour you are sitting.'),
  ('Water first', 'Drink a full glass of water before anything else.'),
  ('Lights out on time', 'Go to bed at your planned time.'),
  ('Phone out of the bedroom', 'Charge your phone outside the bedroom each night.'),
  ('Calm minute', 'Do one minute of breathing on the Breathe tab once a day.'),
  ('Easy evening stretch', 'Spend five minutes loosening whatever feels tight before bed.'),
];

class ChallengesPage extends StatelessWidget {
  final Store prefs;
  final Future<void> Function() onChanged;
  const ChallengesPage({super.key, required this.prefs, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('7-day challenges')),
      body: ListView(padding: const EdgeInsets.all(18), children: [
        const Text('Pick one small challenge for a week. It is added to your goals, and you can tick each day.'),
        const SizedBox(height: 10),
        for (final c in challenges)
          Card(
            elevation: 0,
            child: ListTile(
              title: Text(c.$1, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(c.$2),
              trailing: FilledButton.tonal(
                onPressed: () async {
                  await addGoal(prefs, title: '7 days: ${c.$1}', note: c.$2, imp: 6, days: 7, link: c.$1 == 'Strength three times' ? 'workout' : c.$1 == 'Calm minute' ? 'calm' : '');
                  await onChanged();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Started: ${c.$1}. Find it under Goals.')));
                    Navigator.pop(context);
                  }
                },
                child: const Text('Start'),
              ),
            ),
          ),
      ]),
    );
  }
}
