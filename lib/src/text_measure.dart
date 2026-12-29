import 'package:flutter/material.dart';

/// Size [text] takes as a [Text] with [style] at this place in the tree: with
/// the inherited text style, the system's font scale (or [textScaler]) and its
/// bold setting.
///
/// [context] must be the one the [Text] is built in (or have the same
/// [DefaultTextStyle]).
Size measureText(
  BuildContext context,
  String text,
  TextStyle style, {
  double maxWidth = double.infinity,
  int? maxLines = 1,
  TextScaler? textScaler,
}) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: DefaultTextStyle.of(context).style.merge(style).merge(
          MediaQuery.boldTextOf(context)
              ? const TextStyle(fontWeight: FontWeight.bold)
              : null),
    ),
    textDirection: Directionality.of(context),
    textScaler: textScaler ?? MediaQuery.textScalerOf(context),
    maxLines: maxLines,
  )..layout(maxWidth: maxWidth);
  final size = painter.size;
  painter.dispose();
  return size;
}
