import 'package:flutter/material.dart';
import '../config/theme.dart';

/// One row of a block: the Facturen tab's days, the Voorraad's categories.
/// A day's documents read as one connected block —
/// a single rounded outline with thin dividers between the rows — but each
/// row is its own list item drawing its own slice of that outline: the first
/// the rounded top with the day in it, the last the rounded bottom. So the
/// list builds rows lazily as they scroll in, rather than a whole day at once.
///
/// The day sits in the top border the way a filled input field carries its
/// label: the outline breaks around it ([OutlineInputBorder]'s gap).
class InvoiceGroupRow extends StatelessWidget {
  final Widget child;

  /// Where the row sits in its block. Sorted by amount every invoice is a
  /// block of its own: first and last.
  final bool first, last;

  /// The day, in the first row's top border. Null when sorted by amount,
  /// where the days are mixed.
  final String? label;

  const InvoiceGroupRow({
    super.key,
    required this.child,
    required this.first,
    required this.last,
    this.label,
  });

  /// Where the break in the border starts, from the block's left edge — past
  /// the rounded corner, in line with the rows' text.
  static const _labelInset = 10.0;

  /// Clear border either side of the label's text.
  static const _labelGap = 4.0;

  static const _labelStyle = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.6,
  );

  @override
  Widget build(BuildContext context) {
    final line = AppTheme.borderOf(context);
    final r = Radius.circular(AppTheme.radiusLg - 2);
    final text = first ? label?.toUpperCase() : null;
    final style = DefaultTextStyle.of(context).style
        .merge(_labelStyle)
        .copyWith(color: AppTheme.onSurfaceVariant(context));

    // Measured the way the Text below lays out, so the break fits it.
    var labelWidth = 0.0, labelHeight = 0.0;
    if (text != null) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      labelWidth = painter.width;
      labelHeight = painter.height;
      painter.dispose();
    }

    final content = ColoredBox(color: AppTheme.surf(context), child: child);
    // One clip per row, and the cheap kinds: a rectangle in the middle of a
    // block, a rounded rectangle at its ends — never a path.
    final clipped = first || last
        ? ClipRRect(
            borderRadius: BorderRadius.vertical(
              top: first ? r : Radius.zero,
              bottom: last ? r : Radius.zero,
            ),
            child: content,
          )
        : ClipRect(child: content);

    final row = CustomPaint(
      // On top: under the row's opaque background the outline would be
      // covered where it curves, thinning the corners.
      foregroundPainter: _RowOutlinePainter(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.all(r),
          borderSide: BorderSide(color: line),
        ),
        openTop: !first,
        openBottom: !last,
        radius: r.x,
        gapStart: _labelInset,
        gapExtent: text == null ? 0 : labelWidth + _labelGap * 2,
      ),
      child: clipped,
    );

    if (text == null) {
      return Padding(
        padding: EdgeInsets.only(bottom: last && label == null ? 6 : 0),
        child: row,
      );
    }
    // The label's middle on the border line: half of it above the row.
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Padding(
            padding: EdgeInsets.only(top: labelHeight / 2),
            child: row,
          ),
          Positioned(
            top: 0,
            left: _labelInset + _labelGap,
            child: IgnorePointer(
              child: Text(text, style: style, maxLines: 1, softWrap: false),
            ),
          ),
        ],
      ),
    );
  }
}

/// Paints one row's slice of its block's outline. The whole rounded outline
/// is drawn round a box stretched past the row's open ends and clipped to the
/// row, so a middle row shows only the two sides, the first the rounded top
/// (broken from [gapStart] for [gapExtent] around the day), the last the
/// rounded bottom. A row below another draws the divider along its top.
class _RowOutlinePainter extends CustomPainter {
  final OutlineInputBorder border;
  final bool openTop, openBottom;
  final double radius, gapStart, gapExtent;
  const _RowOutlinePainter({
    required this.border,
    required this.openTop,
    required this.openBottom,
    required this.radius,
    required this.gapStart,
    required this.gapExtent,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final reach = radius + 2;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    border.paint(
      canvas,
      Rect.fromLTRB(
        0,
        openTop ? -reach : 0,
        size.width,
        size.height + (openBottom ? reach : 0),
      ),
      gapStart: openTop ? null : gapStart,
      gapExtent: openTop ? 0 : gapExtent,
      gapPercentage: 1,
      textDirection: TextDirection.ltr,
    );
    if (openTop) {
      final w = border.borderSide.width;
      canvas.drawLine(
        Offset(0, w / 2),
        Offset(size.width, w / 2),
        border.borderSide.toPaint(),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RowOutlinePainter old) =>
      old.border != border ||
      old.openTop != openTop ||
      old.openBottom != openBottom ||
      old.radius != radius ||
      old.gapStart != gapStart ||
      old.gapExtent != gapExtent;
}
