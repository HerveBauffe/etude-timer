import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// `Draggable` qui ne démarre qu'après le même seuil qu'un clic (`kTouchSlop`), même à la souris.
///
/// Le `Draggable` standard démarre dès 1 px de mouvement à la souris : un clic au pavé tactile
/// qui bouge un peu devenait un glissement, et le clic semblait mort.
class ClickFriendlyDraggable<T extends Object> extends Draggable<T> {
  const ClickFriendlyDraggable({
    super.key,
    required super.child,
    required super.feedback,
    super.data,
    super.childWhenDragging,
  });

  @override
  MultiDragGestureRecognizer createRecognizer(GestureMultiDragStartCallback onStart) =>
      _SlopDragRecognizer(debugOwner: this)..onStart = onStart;
}

class _SlopDragRecognizer extends MultiDragGestureRecognizer {
  _SlopDragRecognizer({required super.debugOwner});

  @override
  MultiDragPointerState createNewPointerState(PointerDownEvent event) =>
      _SlopPointerState(event.position, event.kind, gestureSettings);

  @override
  String get debugDescription => 'glisser après seuil';
}

class _SlopPointerState extends MultiDragPointerState {
  _SlopPointerState(super.initialPosition, super.kind, super.deviceGestureSettings);

  @override
  void checkForResolutionAfterMove() {
    if (pendingDelta!.distance > kTouchSlop) resolve(GestureDisposition.accepted);
  }

  @override
  void accepted(GestureMultiDragStartCallback starter) => starter(initialPosition);
}
