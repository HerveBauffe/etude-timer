import 'package:etude_timer/core/catalog.dart';
import 'package:etude_timer/core/data_store.dart';
import 'package:etude_timer/core/merge.dart';
import 'package:etude_timer/core/models.dart';
import 'package:etude_timer/core/quadri.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  late FakeClock clock;
  late Device dev;
  late DataStore store;

  setUp(() {
    clock = FakeClock();
    dev = Device.create(clock);
    store = dev.store;
  });

  int? fromJson(Object? v) => UE.fromJson({'id': 'u', 'name': 'A', 'credits': v}).credits;

  test('JSON : crédits lus, absents, invalides', () {
    expect(fromJson(5), 5);
    expect(fromJson(5.4), 5);
    expect(UE.fromJson({'id': 'u', 'name': 'A'}).credits, isNull);
    expect(fromJson('5'), isNull);
    expect(fromJson(0), isNull);
    expect(fromJson(-3), isNull);
    expect(fromJson(99), 60);
    expect(UE(id: 'u', name: 'A', credits: 5).toJson()['credits'], 5);
  });

  test('setUECredits : borne, efface, estampille', () {
    final ue = store.addUE('Physique');
    final before = store.data.ues.single.updatedAt;
    clock.advance(minutes: 1);
    store.setUECredits(ue.id, 5);
    expect(store.data.ues.single.credits, 5);
    expect(store.data.ues.single.updatedAt, isNot(before));
    final again = DataStore(dev.paths, now: clock.call)..load();
    expect(again.data.ues.single.credits, 5);
    store.setUECredits(ue.id, 75);
    expect(store.data.ues.single.credits, 60);
    store.setUECredits(ue.id, 0);
    expect(store.data.ues.single.credits, isNull);
    store.setUECredits(ue.id, 4);
    store.setUECredits(ue.id, null);
    expect(store.data.ues.single.credits, isNull);
  });

  test('fusion : la modification la plus récente gagne, symétrique', () {
    final ue = store.addUE('Physique');
    final b = Device.create(clock);
    b.store.replaceAll(AppData.fromJson(store.data.toJson()));
    clock.advance(minutes: 1);
    store.setUECredits(ue.id, 5);
    clock.advance(minutes: 1);
    b.store.setUECredits(ue.id, 8);
    final ab = mergeData(store.data, b.store.data, now: clock.t);
    final ba = mergeData(b.store.data, store.data, now: clock.t);
    expect(ab.ues.single.credits, 8);
    expect(ba.ues.single.credits, 8);
  });

  test('folderCredits : sous-dossiers, archives, filtre', () {
    final annee = store.addFolder('2026-2027');
    final q1 = store.addFolder('Q1', parentId: annee.id);
    final vide = store.addFolder('Vide');
    final p = store.addUE('Physique', folderId: q1.id);
    store.addCourse('Mécanique', p.id, quadri: 1);
    store.setUECredits(p.id, 5);
    final m = store.addUE('Maths', folderId: annee.id);
    store.addCourse('Analyse', m.id, quadri: 2);
    store.setUECredits(m.id, 3);
    final x = store.addUE('Ancienne', folderId: annee.id);
    store.addCourse('Vieux', x.id, quadri: 1);
    store.setUECredits(x.id, 4);
    store.archiveUE(x.id, true);
    final sans = store.addUE('Sans crédits', folderId: q1.id);
    store.addCourse('Libre', sans.id, quadri: 1);
    final d = store.data;
    expect(folderCredits(d, annee.id, QuadriFilter.both), 8);
    expect(folderCredits(d, annee.id, QuadriFilter.q1), 5);
    expect(folderCredits(d, annee.id, QuadriFilter.q2), 3);
    expect(folderCredits(d, q1.id, QuadriFilter.both), 5);
    expect(folderCredits(d, vide.id, QuadriFilter.both), 0);
  });
}
