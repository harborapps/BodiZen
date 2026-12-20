import 'package:flutter/material.dart';
import 'body.dart';
import 'bp.dart';
import 'desk.dart';
import 'fitness.dart';
import 'store.dart';
import 'water.dart';

/// Health tab: Body, Water, Blood pressure (adults) and Desk breaks.
class HealthPage extends StatelessWidget {
  final Store prefs;
  final String? sex;
  final bool teen;
  final Future<void> Function(String) onSex;
  const HealthPage({super.key, required this.prefs, required this.sex, required this.teen, required this.onSex});
  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      key: ValueKey('health$teen'),
      length: teen ? 4 : 5,
      child: Column(children: [
        TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [
          const Tab(text: 'Body'),
          const Tab(text: 'Basics'),
          const Tab(text: 'Water'),
          if (!teen) const Tab(text: 'Blood pressure'),
          const Tab(text: 'Desk breaks'),
        ]),
        Expanded(
          child: TabBarView(children: [
            BodyPage(prefs: prefs, sex: sex, teen: teen, onSex: onSex),
            FitnessPage(prefs: prefs, sex: sex),
            WaterPage(prefs: prefs),
            if (!teen) BpPage(prefs: prefs),
            DeskPage(prefs: prefs),
          ]),
        ),
      ]),
    );
  }
}
