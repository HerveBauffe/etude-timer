import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../controller.dart';
import 'dialogs.dart';

/// Cours visibles (filtre de quadri) proposés dans la boîte d'un élément du planning, triés par
/// libellé ; [alsoInclude] ajoute un cours masqué (élément existant d'un autre quadri).
List<({String id, String label})> planCourseOptions(AppController c, {String? alsoInclude}) {
  final ids = {...c.visibleIds, if (alsoInclude != null && c.store.courseById(alsoInclude) != null) alsoInclude};
  return [for (final id in ids) (id: id, label: c.courseLabel(id))]
    ..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
}

/// Ouvre la boîte « nouvel élément » du planning et crée l'élément. Renvoie sa date, ou null
/// (annulé, ou aucun cours visible : message « Aucun cours en … »).
Future<String?> addPlanWithDialog(BuildContext context, AppController c,
    {required PlanKind kind, required String date}) async {
  final options = planCourseOptions(c);
  if (options.isEmpty) {
    c.showMessage("Aucun cours en ${c.quadri.label} : crée-en d'abord un dans l'onglet Cours.");
    return null;
  }
  final r = await promptPlan(
    context,
    courses: options,
    kind: kind,
    date: date,
    courseId: c.selectedCourseId != null && c.isCourseVisible(c.selectedCourseId) ? c.selectedCourseId : null,
  );
  if (r == null || r.delete) return null;
  c.store.addPlan(
    kind: r.kind,
    title: r.title,
    courseId: r.courseId,
    date: r.date,
    time: r.time,
    estimatedMinutes: r.estimatedMinutes,
  );
  return r.date;
}
