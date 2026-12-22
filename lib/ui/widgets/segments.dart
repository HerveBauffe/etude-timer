import 'package:flutter/material.dart';

import '../theme.dart';

/// Choix exclusif en segments reliés : le segment choisi est une pilule à la couleur d'accent, les
/// autres n'ont de grands arrondis qu'aux extrémités. [onChanged] null = désactivé.
class Segments<T> extends StatelessWidget {
  final List<(T, String)> items;
  final T selected;
  final ValueChanged<T>? onChanged;

  /// Remplit la largeur disponible, à parts égales.
  final bool expand;
  final double height;
  const Segments({
    super.key,
    required this.items,
    required this.selected,
    required this.onChanged,
    this.expand = false,
    this.height = 44,
  });

  @override
  Widget build(BuildContext context) {
    final g = GaletColors.of(context);
    final round = Radius.circular(height / 2);
    const inner = Radius.circular(10);

    Widget segment(int i) {
      final (value, label) = items[i];
      final on = value == selected;
      final enabled = onChanged != null && !on;
      final radius = BorderRadius.horizontal(
        left: on || i == 0 ? round : inner,
        right: on || i == items.length - 1 ? round : inner,
      );
      return Semantics(
        button: true,
        selected: on,
        enabled: onChanged != null,
        inMutuallyExclusiveGroup: true,
        child: Material(
          color: on ? g.accent : g.track,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            onTap: enabled ? () => onChanged!(value) : null,
            child: Container(
              height: height,
              padding: EdgeInsets.symmetric(horizontal: expand ? 8 : 14),
              alignment: expand ? Alignment.center : null,
              child: Center(
                widthFactor: 1,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: on ? g.onAccent : g.ink.withValues(alpha: onChanged == null ? 0.5 : 1),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 3),
          expand ? Expanded(child: segment(i)) : Flexible(flex: 4 + items[i].$2.length, child: segment(i)),
        ],
      ],
    );
  }
}
