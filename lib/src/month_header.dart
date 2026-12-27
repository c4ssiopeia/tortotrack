import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'logical_day.dart';
import 'theme.dart';

/// Month switcher above the List and Graph pages.
///
/// Mockup (List/Graph.dc.html): 52 px row, 12 px side padding, 44×44 arrow
/// buttons, month title in Bricolage Grotesque 19/700. The disabled "next"
/// arrow (already on the current month) uses a faded text colour.
class MonthHeader extends StatelessWidget {
  const MonthHeader({
    super.key,
    required this.month,
    required this.onPrev,
    required this.onNext,
    this.onTap,
  });

  final DateTime month;
  final VoidCallback onPrev;
  final VoidCallback? onNext; // null = already on current month (> shown disabled)
  final VoidCallback? onTap;  // opens the month/year picker

  /// Row height from the mockup.
  static const double height = 52;

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    final label = DateFormat('MMMM yyyy').format(month);
    final disabled = c.textMuted.withValues(alpha: 0.55);
    return SizedBox(
      height: height,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            _Arrow(
              icon: Icons.chevron_left,
              tooltip: 'Previous month',
              onPressed: onPrev,
              color: c.text,
              disabledColor: disabled,
            ),
            Expanded(
              child: Semantics(
                button: onTap != null,
                hint: onTap != null ? 'Pick a month' : null,
                child: InkWell(
                  onTap: onTap,
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox(
                    height: 44,
                    child: Center(
                      child: Text(
                        label,
                        style: TextStyle(
                          fontFamily: TortoFonts.heading,
                          fontWeight: FontWeight.w700,
                          fontSize: 19,
                          color: c.text,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            _Arrow(
              icon: Icons.chevron_right,
              tooltip: 'Next month',
              onPressed: onNext,
              color: c.text,
              disabledColor: disabled,
            ),
          ],
        ),
      ),
    );
  }
}

class _Arrow extends StatelessWidget {
  const _Arrow({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    required this.color,
    required this.disabledColor,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final Color color;
  final Color disabledColor;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 44,
        height: 44,
        child: IconButton(
          padding: EdgeInsets.zero,
          tooltip: tooltip,
          icon: Icon(icon, size: 28),
          color: color,
          disabledColor: disabledColor,
          onPressed: onPressed,
        ),
      );
}

// Opens a compact year + month picker dialog.
// Calls [onSelected] with the chosen month as DateTime(year, month, 1).
Future<void> showMonthYearPicker(
  BuildContext context,
  DateTime current,
  void Function(DateTime) onSelected,
) async {
  final now = logicalToday(DateTime.now());
  int dialogYear = current.year;

  const shortMonths = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) {
        return AlertDialog(
          title: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                icon: const Icon(Icons.chevron_left),
                onPressed: () => setDialogState(() => dialogYear--),
              ),
              Text(
                dialogYear.toString(),
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
              IconButton(
                icon: const Icon(Icons.chevron_right),
                onPressed: dialogYear >= now.year
                    ? null
                    : () => setDialogState(() => dialogYear++),
              ),
            ],
          ),
          contentPadding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          actionsAlignment: MainAxisAlignment.center,
          actions: [
            OutlinedButton(
              onPressed: () {
                final now = logicalToday(DateTime.now());
                final currentMonth = DateTime(now.year, now.month);
                Navigator.of(ctx).pop();
                onSelected(currentMonth);
              },
              child: const Text('Today'),
            ),
          ],
          content: SizedBox(
            width: 240,
            child: GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              mainAxisSpacing: 4,
              crossAxisSpacing: 4,
              childAspectRatio: 2.2,
              children: List.generate(12, (i) {
                final monthNum = i + 1;
                final isFuture = dialogYear > now.year ||
                    (dialogYear == now.year && monthNum > now.month);
                final isSelected =
                    dialogYear == current.year && monthNum == current.month;
                return TextButton(
                  onPressed: isFuture
                      ? null
                      : () {
                          Navigator.of(ctx).pop();
                          onSelected(DateTime(dialogYear, monthNum));
                        },
                  style: isSelected
                      ? TextButton.styleFrom(
                          backgroundColor:
                              Theme.of(ctx).colorScheme.primaryContainer,
                        )
                      : null,
                  child: Text(shortMonths[i]),
                );
              }),
            ),
          ),
        );
      },
    ),
  );
}
