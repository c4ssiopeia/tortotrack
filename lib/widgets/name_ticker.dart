import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import '../src/text_measure.dart';

/// How long a cut-off name stands still before it starts to move.
const Duration tickerStartHold = Duration(seconds: 2);

/// Scroll speed in dp per second; faster only to keep [tickerMaxScroll].
const double tickerSpeed = 30;

/// Longest time for the way to the end. With [tickerEndHold] and
/// [tickerReturn] every pass is over 4.8 s after its first movement: content
/// that moves by itself for more than 5 s would need a pause button (WCAG
/// 2.2.2).
const Duration tickerMaxScroll = Duration(milliseconds: 2800);

/// How long the end of the name stays readable.
const Duration tickerEndHold = Duration(milliseconds: 1500);

/// How long the way back to the start takes, whatever the distance.
const Duration tickerReturn = Duration(milliseconds: 500);

/// Widest soft fade at a cut-off edge.
const double tickerFadeWidth = 20;

Duration _scrollTime(double overflow) {
  final time = Duration(
      microseconds:
          (overflow / tickerSpeed * Duration.microsecondsPerSecond).round());
  return time < tickerMaxScroll ? time : tickerMaxScroll;
}

/// Length of one whole pass for a name that is [overflow] dp too wide.
Duration tickerPassDuration(double overflow) =>
    tickerStartHold + _scrollTime(overflow) + tickerEndHold + tickerReturn;

/// How far the name is moved to the left, [elapsed] after the start of a pass:
/// stand still, scroll at constant speed until the end shows, pause, go back.
/// 0 before and after the pass.
double tickerOffset(Duration elapsed, double overflow) {
  if (overflow <= 0) return 0;
  var t = elapsed - tickerStartHold;
  if (t <= Duration.zero) return 0;
  final scroll = _scrollTime(overflow);
  if (t < scroll) {
    return overflow * (t.inMicroseconds / scroll.inMicroseconds);
  }
  t -= scroll + tickerEndHold;
  if (t <= Duration.zero) return overflow;
  if (t >= tickerReturn) return 0;
  return overflow *
      (1 -
          Curves.easeInOut
              .transform(t.inMicroseconds / tickerReturn.inMicroseconds));
}

/// A name on one line, followed by an optional [icon] or muted [note].
///
/// A name that fits is plain text. One that does not fit moves like a slow
/// news ticker, once, as soon as it is really in view (not while it is below
/// the fold, see [tickerOffset] for the movement), and then rests at its start
/// with a soft fade at the cut-off end. The pages create
/// this widget anew each time they are opened, so that is one pass per visit;
/// rebuilds (a tally was tapped) neither restart nor disturb it.
///
/// With "remove animations" set in the system nothing moves; the name wraps and
/// is shown in full instead (names have at most 36 characters). [icon] and
/// [note] stay in place in every case.
class NameTicker extends StatefulWidget {
  const NameTicker({
    super.key,
    required this.name,
    required this.style,
    this.icon,
    this.iconColor,
    this.note,
    this.noteStyle,
  });

  final String name;

  /// Needs a font size; the icon grows with it under a large system font.
  final TextStyle style;

  final IconData? icon;
  final Color? iconColor;

  /// Short text after the name, e.g. "· archived".
  final String? note;
  final TextStyle? noteStyle;

  static const double iconSize = 20;

  @override
  State<NameTicker> createState() => _NameTickerState();
}

class _NameTickerState extends State<NameTicker>
    with SingleTickerProviderStateMixin {
  // Not created lazily: dispose() needs it, and there it would be too late.
  late final Ticker _ticker;
  final _elapsed = ValueNotifier<Duration>(Duration.zero);

  /// How much too wide the name was at the last layout; 0 = it fits.
  double _overflow = 0;

  /// The one pass has started (or is not wanted): never start again.
  bool _passUsed = false;

  /// A look after the next frame is already asked for.
  bool _checkPending = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _checkAfterFrame();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _passUsed = true;
      _rest();
    }
  }

  /// Looks again after the next frame, whatever causes it: scrolling, the
  /// keyboard, a changed list. Requests no frame itself, so a waiting name
  /// costs nothing while the page stands still.
  void _checkAfterFrame() {
    if (_checkPending) return;
    _checkPending = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _checkPending = false;
      _startIfInView();
    });
  }

  void _startIfInView() {
    if (!mounted || _passUsed) return;
    if (_overflow <= 0) {
      _passUsed = true; // fits, nothing to show
    } else if (!_ticker.muted && _inView()) {
      _passUsed = true;
      _ticker.start();
    } else {
      _checkAfterFrame();
    }
  }

  /// Whether the whole line lies inside the screen and inside every scroll
  /// area around it (the page, and the tabs while they are being swiped).
  bool _inView() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return false;
    bool within(Size area, [RenderObject? ancestor]) {
      final at = box.localToGlobal(Offset.zero, ancestor: ancestor);
      // Half a dp of tolerance for rounding.
      return (Offset.zero & area)
          .inflate(0.5)
          .expandToInclude(at & box.size) ==
          (Offset.zero & area).inflate(0.5);
    }

    for (RenderObject? p = box.parent; p != null; p = p.parent) {
      if (p is RenderAbstractViewport && p is RenderBox) {
        if (!within((p as RenderBox).size, p)) return false;
      } else if (p is RenderView) {
        if (!within(p.size)) return false;
      }
    }
    return true;
  }

  @override
  void didUpdateWidget(NameTicker old) {
    super.didUpdateWidget(old);
    // Renamed, or another category moved into this row: a new name gets its
    // own pass, from its start.
    if (old.name != widget.name) {
      _rest();
      _passUsed = MediaQuery.disableAnimationsOf(context);
      _checkAfterFrame();
    }
  }

  void _onTick(Duration elapsed) {
    if (elapsed >= tickerPassDuration(_overflow) || _overflow <= 0) {
      _rest();
    } else {
      _elapsed.value = elapsed;
    }
  }

  void _rest() {
    _ticker.stop();
    _elapsed.value = Duration.zero;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _elapsed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final icon = widget.icon;
    final note = widget.note;
    final tail = <InlineSpan>[
      const TextSpan(text: ' '),
      if (icon != null)
        WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Icon(icon,
                size: NameTicker.iconSize, color: widget.iconColor)),
      if (note != null) TextSpan(text: note, style: widget.noteStyle),
    ];

    return LayoutBuilder(builder: (context, box) {
      final nameWidth = measureText(context, widget.name, widget.style).width;
      final fontSize = widget.style.fontSize!;
      var tailWidth = measureText(context, ' ', widget.style).width;
      if (icon != null) {
        // Text scales the widgets inside it like its own font.
        tailWidth += NameTicker.iconSize *
            MediaQuery.textScalerOf(context).scale(fontSize) /
            fontSize;
      }
      if (note != null) {
        tailWidth += measureText(
                context, note, widget.style.merge(widget.noteStyle))
            .width;
      }

      if (nameWidth + tailWidth <= box.maxWidth) {
        _overflow = 0;
        return Text.rich(
          TextSpan(children: [TextSpan(text: widget.name), ...tail]),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: widget.style,
        );
      }

      // Text rounds its width up to whole pixels.
      final room = box.maxWidth - tailWidth.ceilToDouble();
      _overflow = nameWidth.ceilToDouble() - room;
      return Row(children: [
        Expanded(
          child: still
              ? Text(widget.name, style: widget.style)
              : _MovingName(
                  name: widget.name,
                  style: widget.style,
                  overflow: _overflow,
                  elapsed: _elapsed),
        ),
        Text.rich(TextSpan(children: tail), maxLines: 1, style: widget.style),
      ]);
    });
  }
}

/// The window through which a too long name is seen.
class _MovingName extends StatelessWidget {
  const _MovingName({
    required this.name,
    required this.style,
    required this.overflow,
    required this.elapsed,
  });

  final String name;
  final TextStyle style;
  final double overflow;
  final ValueNotifier<Duration> elapsed;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: ClipRect(
        child: ValueListenableBuilder<Duration>(
          valueListenable: elapsed,
          // Laid out once; a frame only moves it.
          child: Text(name,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.visible,
              style: style),
          builder: (context, elapsed, child) {
            final offset = tickerOffset(elapsed, overflow);
            return ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (rect) => _fade(
                rect,
                // An edge fades only as far as text is hidden behind it, so
                // the first and the last letter are fully visible.
                left: offset.clamp(0, tickerFadeWidth),
                right: (overflow - offset).clamp(0, tickerFadeWidth),
              ),
              child: Transform.translate(
                  offset: Offset(-offset, 0), child: child),
            );
          },
        ),
      ),
    );
  }

  static Shader _fade(Rect rect,
      {required double left, required double right}) {
    const solid = Color(0xFFFFFFFF);
    const clear = Color(0x00FFFFFF);
    final w = rect.width <= 0 ? 1.0 : rect.width;
    // At most half the width each, so the stops stay in order.
    final l = (left / w).clamp(0.0, 0.5);
    final r = (right / w).clamp(0.0, 0.5);
    return LinearGradient(
      colors: [l > 0 ? clear : solid, solid, solid, r > 0 ? clear : solid],
      stops: [0, l, 1 - r, 1],
    ).createShader(rect);
  }
}
