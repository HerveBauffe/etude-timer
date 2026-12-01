import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../../core/timetable.dart';
import '../controller.dart';
import '../layout.dart';
import '../theme.dart';

/// « Lier les cours » : chaque code de l'horaire ECAM est lié à un cours, ou ignoré.
/// Les codes sans décision viennent en premier. `focusCode` met un code en évidence.
class TimetableLinksScreen extends StatelessWidget {
  final AppController c;
  final String? focusCode;
  const TimetableLinksScreen({super.key, required this.c, this.focusCode});

  static Future<void> open(BuildContext context, AppController c, {String? focusCode}) =>
      Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Lier les cours')),
          body: TimetableLinksScreen(c: c, focusCode: focusCode),
        ),
      ));

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final t = c.timetable;
        if (t == null || t.codes.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                "Aucun cours dans l'horaire pour le moment. Ajoute le lien ECAM dans les réglages.",
                style: TextStyle(color: g.muted),
              ),
            ),
          );
        }
        final d = c.store.data;
        final links = {
          for (final l in d.timetableLinks)
            if (!d.tombstones.containsKey(l.id)) l.id: l,
        };
        final codes = t.codes.toList()
          ..sort((a, b) {
            final ua = !links.containsKey(a), ub = !links.containsKey(b);
            if (ua != ub) return ua ? -1 : 1;
            return t.nameOf(a).toLowerCase().compareTo(t.nameOf(b).toLowerCase());
          });
        return ListView(
          padding: EdgeInsets.fromLTRB(isCompactWidth(context) ? 8 : 16, 8, isCompactWidth(context) ? 8 : 16, 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
              child: Text(
                'Les examens des cours liés apparaissent dans le planning. Un code ignoré disparaît de la liste « Aujourd\'hui ».',
                style: TextStyle(color: g.muted, fontSize: 13),
              ),
            ),
            for (final code in codes)
              _CodeRow(c: c, timetable: t, code: code, link: links[code], highlighted: code == focusCode),
          ],
        );
      },
    );
  }
}

class _CodeRow extends StatelessWidget {
  final AppController c;
  final Timetable timetable;
  final String code;
  final TimetableLink? link;
  final bool highlighted;
  const _CodeRow({required this.c, required this.timetable, required this.code, this.link, this.highlighted = false});

  String _state() {
    final l = link;
    if (l == null) return 'Non lié';
    if (l.ignored) return 'Ignoré';
    return c.store.courseById(l.courseId)?.name ?? 'Non lié';
  }

  Future<void> _pick(BuildContext context) async {
    final id = await showDialog<String>(context: context, builder: (_) => _CourseChoiceDialog(c: c));
    if (id != null) c.linkCode(code, courseId: id);
  }

  Future<void> _create(BuildContext context) async {
    final r = await showDialog<_NewCourse>(
      context: context,
      builder: (_) => _NewCourseDialog(
        c: c,
        name: timetable.nameOf(code),
        quadri: suggestedQuadri(timetable, code),
      ),
    );
    if (r == null) return;
    final ueId = r.ueId ?? c.store.addUE(r.newUeName!).id;
    final course = c.store.addCourse(r.name, ueId, quadri: r.quadri);
    c.linkCode(code, courseId: course.id);
  }

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    final name = timetable.nameOf(code);
    return Card(
      color: highlighted ? g.selected : g.panel,
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(child: Text(name, style: TextStyle(color: g.ink, fontSize: 15, fontWeight: FontWeight.w600))),
              if (name != code) Text(code, style: TextStyle(color: g.muted, fontSize: 12)),
            ]),
            const SizedBox(height: 2),
            Text(_state(), style: TextStyle(color: g.muted, fontSize: 13)),
            Wrap(spacing: 4, children: [
              TextButton(onPressed: () => _pick(context), child: const Text('Lier…')),
              TextButton(onPressed: () => _create(context), child: const Text('Créer')),
              TextButton(onPressed: () => c.linkCode(code, ignored: true), child: const Text('Ignorer')),
            ]),
          ],
        ),
      ),
    );
  }
}

/// Choix d'un cours existant, groupés par UE (archives comprises).
class _CourseChoiceDialog extends StatelessWidget {
  final AppController c;
  const _CourseChoiceDialog({required this.c});

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    final d = c.store.data;
    final ues = d.ues.toList()..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return SimpleDialog(
      title: const Text('Lier à un cours'),
      children: [
        if (d.courses.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Aucun cours pour le moment : utilise « Créer ».', style: TextStyle(color: g.muted)),
          ),
        for (final u in ues) ...[
          if (d.courses.any((x) => x.ueId == u.id))
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 4),
              child: Text(u.name, style: TextStyle(color: g.muted, fontSize: 13)),
            ),
          for (final x in d.courses.where((x) => x.ueId == u.id).toList()
            ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())))
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, x.id),
              child: Row(children: [
                courseDot(x.id),
                const SizedBox(width: 10),
                Expanded(child: Text(x.name)),
              ]),
            ),
        ],
      ],
    );
  }
}

class _NewCourse {
  final String name;
  final String? ueId;
  final String? newUeName;
  final int quadri;
  const _NewCourse(this.name, this.ueId, this.newUeName, this.quadri);
}

/// Nouveau cours : nom (prérempli), UE existante ou nouvelle, quadrimestre (proposé d'après l'horaire).
class _NewCourseDialog extends StatefulWidget {
  final AppController c;
  final String name;
  final int quadri;
  const _NewCourseDialog({required this.c, required this.name, required this.quadri});

  @override
  State<_NewCourseDialog> createState() => _NewCourseDialogState();
}

class _NewCourseDialogState extends State<_NewCourseDialog> {
  late final TextEditingController _name = TextEditingController(text: widget.name);
  final TextEditingController _ue = TextEditingController();
  late String? _ueId;
  late int _quadri = widget.quadri;

  @override
  void initState() {
    super.initState();
    final ues = widget.c.store.data.ues.where((u) => !u.archived).toList();
    _ueId = ues.isEmpty ? null : ues.first.id;
  }

  @override
  void dispose() {
    _name.dispose();
    _ue.dispose();
    super.dispose();
  }

  bool get _valid => _name.text.trim().isNotEmpty && (_ueId != null || _ue.text.trim().isNotEmpty);

  @override
  Widget build(BuildContext context) {
    final ues = widget.c.store.data.ues.where((u) => !u.archived).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return AlertDialog(
      title: const Text('Nouveau cours'),
      content: SizedBox(
        width: 380,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextField(
            controller: _name,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Nom du cours'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            initialValue: _ueId,
            decoration: const InputDecoration(labelText: 'UE'),
            items: [
              for (final u in ues) DropdownMenuItem(value: u.id, child: Text(u.name)),
              const DropdownMenuItem(value: null, child: Text('Nouvelle UE…')),
            ],
            onChanged: (v) => setState(() => _ueId = v),
          ),
          if (_ueId == null) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _ue,
              decoration: const InputDecoration(labelText: 'Nom de la nouvelle UE'),
              onChanged: (_) => setState(() {}),
            ),
          ],
          const SizedBox(height: 16),
          SegmentedButton<int>(
            segments: const [ButtonSegment(value: 1, label: Text('Q1')), ButtonSegment(value: 2, label: Text('Q2'))],
            selected: {_quadri},
            onSelectionChanged: (s) => setState(() => _quadri = s.first),
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
        FilledButton(
          onPressed: _valid
              ? () => Navigator.pop(
                    context,
                    _NewCourse(_name.text.trim(), _ueId, _ueId == null ? _ue.text.trim() : null, _quadri),
                  )
              : null,
          child: const Text('Créer le cours'),
        ),
      ],
    );
  }
}
