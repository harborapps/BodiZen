import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class FamilyApp {
  final String id, name, blurb, web, apk;
  const FamilyApp(this.id, this.name, this.blurb, this.web, this.apk);
}

const familyApps = <FamilyApp>[
  FamilyApp('shell', 'Shell', 'A private personal-growth companion: six areas of life, short lessons, check-ins and reflection.', 'https://harborapps.github.io/Successful-life/',
      'https://github.com/harborapps/Successful-life/releases/latest/download/successful-life-arm64.apk'),
  FamilyApp('bodizen', 'BodiZen', 'Strength, stretching and pain relief in one calm app.', 'https://harborapps.github.io/BodiZen/',
      'https://github.com/harborapps/BodiZen/releases/latest/download/bodizen-arm64.apk'),
  FamilyApp('spark', 'Spark', 'Random ideas, one tap at a time: hooks, small growth actions and things to create.', 'https://harborapps.github.io/Spark/',
      'https://github.com/harborapps/Spark/releases/latest/download/app-release.apk'),
];

Future<void> _go(BuildContext context, String url) async {
  final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open the link.')));
}

/// "Try our other apps": each with a link to its web app and its Android APK.
class OtherAppsSection extends StatelessWidget {
  final String currentId;
  const OtherAppsSection({super.key, required this.currentId});

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Padding(padding: EdgeInsets.only(top: 20, bottom: 6), child: Text('Try our other apps', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold))),
      const Text('Small, private apps made by the same person. Same promise: no accounts, and your data stays on your device. Each one works in your browser, and Android users can install the app.', style: TextStyle(height: 1.4)),
      const SizedBox(height: 8),
      for (final a in familyApps)
        Card(
          elevation: 0,
          margin: const EdgeInsets.only(top: 8),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(a.id == currentId ? '${a.name}  (this app)' : a.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              const SizedBox(height: 4),
              Text(a.blurb, style: const TextStyle(fontSize: 13)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 4, children: [
                if (a.id != currentId) OutlinedButton.icon(onPressed: () => _go(context, a.web), icon: const Icon(Icons.open_in_browser, size: 18), label: const Text('Open web app')),
                OutlinedButton.icon(onPressed: () => _go(context, a.apk), icon: const Icon(Icons.android, size: 18), label: const Text('Android APK')),
              ]),
            ]),
          ),
        ),
    ]);
  }
}
