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

const harborUrl = 'https://harborapps.github.io/Harbor/';

/// "Try our other apps": one link to Harbor, the page that lists every app.
class OtherAppsSection extends StatelessWidget {
  final String currentId;
  const OtherAppsSection({super.key, required this.currentId});

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Padding(padding: EdgeInsets.only(top: 20, bottom: 6), child: Text('Try our other apps', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold))),
      const Text('Small, private apps made by the same person. Same promise: no accounts, and your data stays on your device. See them all on Harbor.', style: TextStyle(height: 1.4)),
      const SizedBox(height: 10),
      Card(
        elevation: 0,
        child: ListTile(
          leading: const Icon(Icons.sailing_outlined),
          title: const Text('Harbor', style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: const Text('Every app in one place, with web and Android links'),
          trailing: const Icon(Icons.open_in_new),
          onTap: () => _go(context, harborUrl),
        ),
      ),
    ]);
  }
}
