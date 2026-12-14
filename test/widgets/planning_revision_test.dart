import 'package:etude_timer/core/util.dart';
import 'package:etude_timer/core/models.dart';
import 'package:etude_timer/ui/controller.dart';
import 'package:etude_timer/ui/fr_localizations.dart';
import 'package:etude_timer/ui/screens/planning_screen.dart';
import 'package:etude_timer/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

void main() {
  testWidgets(
    'toucher une révision du planning ouvre le minuteur sur son cours',
    (t) async {
      t.view.physicalSize = const Size(1280, 920);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final d = Device.create(FakeClock());
      final ue = d.store.addUE('Chimie');
      final course = d.store.addCourse('Chimie organique', ue.id);
      d.store.addPlan(
        kind: PlanKind.revision,
        title: 'Chapitre 4',
        courseId: course.id,
        date: dateKey(DateTime.now()),
      );
      final c = buildTestController(d);
      addTearDown(c.dispose);
      c.setView(AppView.planning);
      await t.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          locale: const Locale('fr'),
          supportedLocales: const [Locale('fr')],
          localizationsDelegates: const [
            FrMaterialLocalizations.delegate,
            DefaultWidgetsLocalizations.delegate,
          FrCupertinoDelegate(),
          ],
          home: Scaffold(body: PlanningScreen(c: c)),
        ),
      );
      await t.pump();
      await t.tap(find.textContaining('Chapitre 4').first);
      await t.pump();
      expect(c.view, AppView.timer);
      expect(c.selectedCourseId, course.id);
    },
  );
}
