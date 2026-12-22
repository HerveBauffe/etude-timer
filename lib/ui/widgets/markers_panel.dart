import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/models.dart';
import '../controller.dart';
import '../layout.dart';
import '../theme.dart';

/// Repères ouverts d'un cours (« où j'en suis »), une ligne chacun, modifiables sur place.
///
/// Au plus [kMaxMarkerRows] lignes, puis une ligne « +N » qui déplie la liste ; sinon une ligne
/// « + repère » pour en ajouter un. Toucher un texte l'ouvre en saisie : Entrée ou la perte du focus
/// enregistre, Échap annule. ✓ marque le repère comme fait (il disparaît).
///
/// [emphasize] (pause Pomodoro, bilan Flow Zone) : bordure braise ; sur ordinateur, le premier repère
/// s'ouvre aussi en saisie une fois par mise en avant (pas sur Android/iOS : le clavier logiciel
/// s'ouvrirait de lui-même à chaque pause).
class MarkersPanel extends StatefulWidget {
  final AppController c;
  final String courseId;
  final bool emphasize;
  const MarkersPanel({super.key, required this.c, required this.courseId, this.emphasize = false});

  @override
  State<MarkersPanel> createState() => _MarkersPanelState();
}

/// Plateforme tactile (clavier logiciel) : pas d'ouverture automatique de la saisie.
bool get _touchPlatform =>
    defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;

/// Identifiant de saisie d'un nouveau repère (aucun repère réel n'a un id vide).
const String _kNew = '';

class _MarkersPanelState extends State<MarkersPanel> {
  final TextEditingController _text = TextEditingController();
  final FocusNode _focus = FocusNode(debugLabel: 'repère');

  /// Repère en saisie ([_kNew] pour un nouveau), ou null.
  String? _editingId;
  bool _expanded = false;
  bool _autoOpened = false;

  AppController get c => widget.c;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChange);
    c.newMarkerRequest.addListener(_onNewMarkerRequest);
    if (widget.emphasize) WidgetsBinding.instance.addPostFrameCallback((_) => _autoOpen());
  }

  @override
  void didUpdateWidget(MarkersPanel old) {
    super.didUpdateWidget(old);
    if (old.c != widget.c) {
      old.c.newMarkerRequest.removeListener(_onNewMarkerRequest);
      widget.c.newMarkerRequest.addListener(_onNewMarkerRequest);
    }
    if (old.courseId != widget.courseId) {
      // Autre cours : la saisie en cours est enregistrée (elle visait l'ancien cours).
      _commitDeferred(old.courseId);
      _expanded = false;
    }
    if (!widget.emphasize) {
      _autoOpened = false;
    } else if (!old.emphasize) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _autoOpen());
    }
  }

  @override
  void dispose() {
    // Saisie non validée (écran quitté au clavier) : enregistrée après le démontage.
    _commitDeferred(widget.courseId);
    c.newMarkerRequest.removeListener(_onNewMarkerRequest);
    _focus.removeListener(_onFocusChange);
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  List<Note> get _notes => c.store.openNotesFor(widget.courseId);

  void _onFocusChange() {
    if (!_focus.hasFocus) _commit();
  }

  void _onNewMarkerRequest() {
    if (!mounted) return;
    if (_notes.length > kMaxMarkerRows) setState(() => _expanded = true);
    _startEdit(_kNew);
  }

  /// Ouvre le premier repère en saisie (ou un nouveau s'il n'y en a pas), une fois par mise en avant.
  void _autoOpen() {
    if (!mounted || !widget.emphasize || _autoOpened || _editingId != null || _touchPlatform) return;
    _autoOpened = true;
    final notes = _notes;
    _startEdit(notes.isEmpty ? _kNew : notes.first.id);
  }

  void _startEdit(String id) {
    if (_editingId == id) return;
    _commit();
    final text = id == _kNew ? '' : (_noteById(id)?.text ?? '');
    _text.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
    setState(() => _editingId = id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _editingId == id) _focus.requestFocus();
    });
  }

  Note? _noteById(String id) {
    for (final n in c.store.data.notes) {
      if (n.id == id) return n;
    }
    return null;
  }

  /// Enregistre la saisie en cours et ferme le champ.
  void _commit() {
    final id = _editingId;
    if (id == null) return;
    final text = _text.text;
    if (mounted) setState(() => _editingId = null);
    _save(id, text, widget.courseId);
  }

  /// Comme [_commit], mais la modification des données attend la fin de la construction en cours
  /// (démontage ou changement de cours).
  void _commitDeferred(String courseId) {
    final id = _editingId;
    if (id == null) return;
    final text = _text.text;
    _editingId = null;
    scheduleMicrotask(() => _save(id, text, courseId));
  }

  void _save(String id, String text, String courseId) {
    final line = noteLine(text);
    if (id == _kNew) {
      if (line.isNotEmpty) c.addNote(courseId, line);
      return;
    }
    final n = _noteById(id);
    if (n != null && n.text != line) c.store.updateNoteText(id, line);
  }

  void _cancel() {
    if (_editingId == null) return;
    setState(() => _editingId = null);
    _focus.unfocus();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(listenable: c, builder: (context, _) => _build(context));
  }

  Widget _build(BuildContext context) {
    final g = GaletColors.of(context);
    final notes = _notes;
    final collapsed = !_expanded && notes.length > kMaxMarkerRows && _editingId != _kNew;
    final shown = collapsed ? notes.take(kMaxMarkerRows) : notes;
    final rows = <Widget>[
      for (final n in shown) _markerRow(g, n),
      if (collapsed) _moreRow(g, notes.length - kMaxMarkerRows) else _addRow(g, canCollapse: _expanded),
    ];
    final boxed = widget.emphasize || notes.isNotEmpty;
    return Container(
      decoration: boxed
          ? BoxDecoration(color: g.raised, borderRadius: BorderRadius.circular(kInnerRadius))
          : null,
      foregroundDecoration: widget.emphasize
          ? BoxDecoration(
              border: Border.all(color: g.braise, width: 1.5),
              borderRadius: BorderRadius.circular(kInnerRadius),
            )
          : null,
      clipBehavior: boxed ? Clip.antiAlias : Clip.none,
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: rows),
      ),
    );
  }

  Widget _markerRow(GaletColors g, Note n) {
    final editing = _editingId == n.id;
    return SizedBox(
      height: kMarkerRowHeight,
      child: Row(
        children: [
          const SizedBox(width: 12),
          Icon(Icons.bookmark_outline, size: 14, color: g.muted),
          const SizedBox(width: 8),
          Expanded(
            child: editing
                ? _field(g, hint: 'Où tu en es (page, chapitre, exercice…)')
                : Semantics(
                    button: true,
                    hint: 'Modifier le repère',
                    child: InkWell(
                      onTap: () => _startEdit(n.id),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          n.text,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 14, height: 1.2, color: g.ink),
                        ),
                      ),
                    ),
                  ),
          ),
          IconButton(
            tooltip: 'Fait',
            onPressed: () {
              if (_editingId == n.id) _cancel();
              c.store.setNoteDone(n.id, true);
            },
            icon: const Icon(Icons.check, size: 18),
            color: g.muted,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 36, height: kMarkerRowHeight),
            visualDensity: VisualDensity.compact,
          ),
          const SizedBox(width: 4),
        ],
      ),
    );
  }

  Widget _addRow(GaletColors g, {required bool canCollapse}) {
    final editing = _editingId == _kNew;
    return SizedBox(
      height: kMarkerRowHeight,
      child: Row(
        children: [
          const SizedBox(width: 12),
          if (editing) ...[
            Icon(Icons.add, size: 14, color: g.muted),
            const SizedBox(width: 8),
            Expanded(child: _field(g, hint: 'Nouveau repère')),
          ] else
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: InkWell(
                  onTap: () => _startEdit(_kNew),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
                    child: Text('+ repère', style: TextStyle(fontSize: 13, color: g.muted)),
                  ),
                ),
              ),
            ),
          if (canCollapse)
            IconButton(
              tooltip: 'Réduire',
              onPressed: () => setState(() => _expanded = false),
              icon: const Icon(Icons.expand_less, size: 18),
              color: g.muted,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 36, height: kMarkerRowHeight),
              visualDensity: VisualDensity.compact,
            ),
          const SizedBox(width: 4),
        ],
      ),
    );
  }

  Widget _moreRow(GaletColors g, int more) {
    return SizedBox(
      height: kMarkerRowHeight,
      child: Row(
        children: [
          const SizedBox(width: 12),
          Semantics(
            button: true,
            label: '$more autres repères',
            excludeSemantics: true,
            child: InkWell(
              onTap: () => setState(() => _expanded = true),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
                child: Text('+$more', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: g.muted)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _field(GaletColors g, {required String hint}) {
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): _cancel},
      child: TextField(
        controller: _text,
        focusNode: _focus,
        maxLines: 1,
        textInputAction: TextInputAction.done,
        style: TextStyle(fontSize: 14, height: 1.2, color: g.ink),
        decoration: InputDecoration(
          isDense: true,
          filled: false,
          hintText: hint,
          hintStyle: TextStyle(fontSize: 14, color: g.muted),
          contentPadding: const EdgeInsets.symmetric(vertical: 6),
          border: InputBorder.none,
        ),
        onTapOutside: (_) => _focus.unfocus(),
        onSubmitted: (_) => _commit(),
      ),
    );
  }
}
