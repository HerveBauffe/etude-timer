import 'package:etude_timer/ui/screens/stats_screen.dart';
import 'package:etude_timer/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

void main() {
  testWidgets('statistiques : pastille de couleur du cours', (t) async {
    t.view.physicalSize = const Size(1280, 1060);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final d = Device.create(FakeClock());
    final ue = d.store.addUE('Chimie');
    final course = d.store.addCourse('Chimie organique', ue.id);
    final st = DateTime.now().subtract(const Duration(hours: 2));
    d.store.addSession(courseId: course.id, start: st, end: st.add(const Duration(minutes: 30)), mode: 'pomodoro');
    final c = buildTestController(d);
    addTearDown(c.dispose);
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: Scaffold(body: StatsScreen(c: c)),
    ));
    await t.pump();
    expect(t.takeException(), isNull);
    expect(find.text('Chimie organique'), findsOneWidget);
    final dot = t.widget<Container>(find.byKey(ValueKey('dot-${course.id}')));
    expect((dot.decoration as BoxDecoration).color, courseColor(course.id));
  });
}
