import 'package:flutter/material.dart';
import '../config/theme.dart';

/// One segment of a [SlidingSegments]: an icon, a label and an optional
/// badge count on the icon (0 hides it).
class SlidingSegment {
  final IconData icon;
  final String label;
  final int badge;

  const SlidingSegment(this.icon, this.label, {this.badge = 0});
}

/// A two-or-more segment switch whose highlight slides to the picked
/// segment (Voertuigen: Scooters / Overig, Voorraad: Voorraad / Gereserveerd).
///
/// Given [pages], the highlight sits on the page controller's position, so it
/// slides along with a tap's page animation and follows a swipe under the
/// finger. Without one it animates to [selected] by itself.
class SlidingSegments extends StatelessWidget {
  final PageController? pages;

  /// The selected segment; with [pages], used until the pages are built.
  final int selected;
  final ValueChanged<int> onSelected;
  final List<SlidingSegment> segments;

  const SlidingSegments({
    super.key,
    this.pages,
    required this.selected,
    required this.onSelected,
    required this.segments,
  });

  @override
  Widget build(BuildContext context) {
    final controller = pages;
    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: AppTheme.surf(context),
        borderRadius: BorderRadius.circular(AppTheme.radius),
        border: Border.all(color: AppTheme.borderOf(context)),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final width = box.maxWidth / segments.length;
          if (controller == null) {
            return TweenAnimationBuilder<double>(
              tween: Tween(end: selected.toDouble()),
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
              builder: (context, position, _) =>
                  _layers(context, position, width),
            );
          }
          return AnimatedBuilder(
            animation: controller,
            builder: (context, _) {
              final position =
                  controller.hasClients &&
                      controller.position.hasContentDimensions &&
                      controller.page != null
                  ? controller.page!
                  : selected.toDouble();
              return _layers(context, position, width);
            },
          );
        },
      ),
    );
  }

  Widget _layers(BuildContext context, double position, double width) {
    final dark = AppTheme.isDark(context);
    final active = dark ? Colors.white : AppTheme.primary;
    final muted = AppTheme.onSurfaceVariant(context);
    return Stack(
      children: [
        Positioned(
          left: position * width,
          top: 0,
          bottom: 0,
          width: width,
          child: Container(
            decoration: BoxDecoration(
              color: AppTheme.primary.withAlpha(dark ? 60 : 30),
              borderRadius: BorderRadius.circular(AppTheme.radius - 1),
            ),
          ),
        ),
        // Filled, so each segment runs the full height and its label sits
        // in the middle rather than at the top.
        Positioned.fill(
          child: Row(
            children: [
              for (var i = 0; i < segments.length; i++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == selected,
                    child: InkWell(
                      onTap: () => onSelected(i),
                      borderRadius: BorderRadius.circular(AppTheme.radius - 1),
                      child: _segment(
                        segments[i],
                        Color.lerp(
                          active,
                          muted,
                          (position - i).abs().clamp(0.0, 1.0),
                        )!,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _segment(SlidingSegment segment, Color color) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Badge(
          isLabelVisible: segment.badge > 0,
          label: Text('${segment.badge}'),
          child: Icon(segment.icon, size: 18, color: color),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            segment.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: color, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
