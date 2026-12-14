import 'package:etude_timer/ui/controller.dart';
import 'package:etude_timer/ui/fr_localizations.dart';
import 'package:etude_timer/ui/theme.dart';
import 'package:etude_timer/ui/widgets/markers_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

/// Affiche le panneau des repères d'un cours, avec [texts] comme repères ouverts.
Future<(AppController, String)> _pump(WidgetTester t, List<String> texts, {bool emphasize = false}) async {
  final clock = FakeClock();
  final d = Device.create(clock);
  final c = buildTestController(d);
  final ue = d.store.addUE('Mathématiques');
  final course = d.store.addCourse('Analyse', ue.id);
  for (final text in texts) {
    clock.advance(seconds: 1);
    d.store.addNote(course.id, text);
  }
  await t.pumpWidget(MaterialApp(
    theme: buildTheme(Brightness.dark),
    locale: const Locale('fr'),
    supportedLocales: const [Locale('fr')],
    localizationsDelegates: const [
      FrMaterialLocalizations.delegate,
      DefaultWidgetsLocalizations.delegate,
      FrCupertinoDelegate(),
    ],
    home: Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: MarkersPanel(c: c, courseId: course.id, emphasize: emphasize),
      ),
    ),
  ));
  return (c, course.id);
}

Future<void> _end(WidgetTester t, AppController c) async {
  await t.pumpWidget(const SizedBox());
  c.dispose();
}

/// L'ouverture automatique d'un repère mis en avant n'a lieu que sur ordinateur.
final _desktop = TargetPlatformVariant.only(TargetPlatform.linux);

void main() {
  testWidgets('2 repères ; ✓ sur l\'un en laisse 1 et le marque fait', (t) async {
    final (c, id) = await _pump(t, ['page 12', 'exercice 4']);
    expect(find.text('page 12'), findsOneWidget);
    expect(find.text('exercice 4'), findsOneWidget);
    expect(find.text('+ repère'), findsOneWidget);
    await t.tap(find.byTooltip('Fait').first);
    await t.pump();
    expect(find.text('page 12'), findsNothing);
    expect(find.text('exercice 4'), findsOneWidget);
    final note = c.store.data.notes.firstWhere((n) => n.text == 'page 12');
    expect(note.done, isTrue);
    expect(c.store.openNotesFor(id).map((n) => n.text), ['exercice 4']);
    await _end(t, c);
  });

  testWidgets('toucher le texte ouvre un champ ; Entrée enregistre', (t) async {
    final (c, id) = await _pump(t, ['page 12']);
    await t.tap(find.text('page 12'));
    await t.pump();
    expect(find.byType(TextField), findsOneWidget);
    await t.enterText(find.byType(TextField), 'page 15');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pump();
    expect(find.byType(TextField), findsNothing);
    expect(find.text('page 15'), findsOneWidget);
    expect(c.store.openNotesFor(id).single.text, 'page 15');
    await _end(t, c);
  });

  testWidgets('Échap annule la modification', (t) async {
    final (c, id) = await _pump(t, ['page 12']);
    await t.tap(find.text('page 12'));
    await t.pump();
    await t.enterText(find.byType(TextField), 'page 99');
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pump();
    expect(find.byType(TextField), findsNothing);
    expect(c.store.openNotesFor(id).single.text, 'page 12');
    await _end(t, c);
  });

  testWidgets('la perte du focus enregistre', (t) async {
    final (c, id) = await _pump(t, ['page 12', 'exercice 4']);
    await t.tap(find.text('page 12'));
    await t.pump();
    await t.enterText(find.byType(TextField), 'page 13');
    // Toucher l'autre repère : le premier champ perd le focus.
    await t.tap(find.text('exercice 4'));
    await t.pump();
    expect(c.store.openNotesFor(id).first.text, 'page 13');
    await _end(t, c);
  });

  testWidgets('« + repère » ouvre un champ ; Entrée ajoute le repère', (t) async {
    final (c, id) = await _pump(t, []);
    await t.tap(find.text('+ repère'));
    await t.pump();
    await t.enterText(find.byType(TextField), 'chapitre 3');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pump();
    expect(c.store.openNotesFor(id).single.text, 'chapitre 3');
    expect(find.text('chapitre 3'), findsOneWidget);
    await _end(t, c);
  });

  testWidgets('5 repères : 3 lignes puis « +2 », qui déplie la liste', (t) async {
    final (c, _) = await _pump(t, ['r1', 'r2', 'r3', 'r4', 'r5']);
    expect(find.text('r1'), findsOneWidget);
    expect(find.text('r3'), findsOneWidget);
    expect(find.text('r4'), findsNothing);
    expect(find.text('+2'), findsOneWidget);
    await t.tap(find.text('+2'));
    await t.pump();
    expect(find.text('r4'), findsOneWidget);
    expect(find.text('r5'), findsOneWidget);
    expect(find.text('+2'), findsNothing);
    await _end(t, c);
  });

  testWidgets('mis en avant : le premier repère s\'ouvre en édition', (t) async {
    final (c, _) = await _pump(t, ['page 12', 'exercice 4'], emphasize: true);
    await t.pump();
    expect(find.byType(TextField), findsOneWidget);
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text, 'page 12');
    await _end(t, c);
  }, variant: _desktop);

  testWidgets('mis en avant : une seule ouverture automatique par mise en avant', (t) async {
    final (c, _) = await _pump(t, ['page 12'], emphasize: true);
    await t.pump();
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pump();
    expect(find.byType(TextField), findsNothing);
    // Un autre changement de données reconstruit le panneau : pas de nouvelle ouverture.
    c.store.addNote(c.store.data.courses.single.id, 'exercice 4');
    await t.pump();
    await t.pump();
    expect(find.byType(TextField), findsNothing);
    await _end(t, c);
  }, variant: _desktop);
}
