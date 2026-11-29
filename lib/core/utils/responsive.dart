import 'package:flutter/widgets.dart';

/// Kelas lebar layar responsif sesuai G5.4:
/// - [compact]  < 600 dp   (ponsel portrait)
/// - [medium]   600–839 dp (tablet kecil / ponsel landscape lebar)
/// - [expanded] >= 840 dp  (tablet lebar / desktop)
enum WindowSizeClass {
  compact,
  medium,
  expanded;

  static WindowSizeClass ofWidth(double width) {
    if (width < 600) return WindowSizeClass.compact;
    if (width < 840) return WindowSizeClass.medium;
    return WindowSizeClass.expanded;
  }

  static WindowSizeClass of(BuildContext context) {
    return ofWidth(MediaQuery.sizeOf(context).width);
  }

  bool get isCompact => this == WindowSizeClass.compact;
  bool get isMedium => this == WindowSizeClass.medium;
  bool get isExpanded => this == WindowSizeClass.expanded;
}

class ResponsiveMetrics {
  ResponsiveMetrics._();

  static const double maxContentWidth = 1200;
  static const double roomCardMaxExtent = 360;

  /// Gunakan NavigationRail bila bukan compact, atau saat ponsel berada di orientasi landscape
  /// dengan lebar cukup (>= 520 dp) agar area vertikal tetap lapang (G5.4).
  static bool useNavigationRail(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    if (size.width >= 600) return true;
    final isLandscape = size.width > size.height;
    return isLandscape && size.width >= 480;
  }

  static int catalogColumnsForWidth(double width) {
    if (width < 600) return 1;
    if (width < 840) return 2;
    if (width < 1120) return 3;
    return 4;
  }
}

/// Membatasi lebar konten maksimum 1200 dp dan memusatkannya pada layar lebar (G5.4).
class CenteredContent extends StatelessWidget {
  const CenteredContent({
    super.key,
    required this.child,
    this.maxWidth = ResponsiveMetrics.maxContentWidth,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(
          padding: padding,
          child: child,
        ),
      ),
    );
  }
}
