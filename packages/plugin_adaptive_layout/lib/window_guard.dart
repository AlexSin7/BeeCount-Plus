import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

// Native coordinates are window points. Never reuse the previous display's
// regions during a resize, or add a second inset over an existing safe area.
EdgeInsets windowInsets(MediaQueryData media, List<double> data) {
  final size = media.size;
  var left = media.viewPadding.left, right = media.viewPadding.right;
  var top = media.viewPadding.top;
  if (data.length >= 5 &&
      (data[0] - size.width).abs() < 1 &&
      (data[1] - size.height).abs() < 1) {
    left = math.max(left, data[2]);
    right = math.max(right, data[3]);
    top = math.max(top, data[4]);
    for (int i = 5; i + 3 < data.length; i += 4) {
      final r = Rect.fromLTRB(data[i], data[i + 1], data[i + 2], data[i + 3])
          .intersect(Offset.zero & size);
      if (r.isEmpty ||
          r.top >= size.height / 2 ||
          r.bottom <= top ||
          r.right <= left ||
          r.left >= size.width - right) continue;
      final atLeft = r.center.dx < size.width / 2;
      final side = atLeft ? r.right : size.width - r.left;
      if (side < size.width * .32 &&
          (r.height > r.width || r.top > 0 || r.bottom > size.height * .13)) {
        if (atLeft) {
          left = math.max(left, side);
        } else {
          right = math.max(right, side);
        }
      } else if (r.bottom < size.height * .4) {
        top = math.max(top, r.bottom);
      }
    }
  }
  return EdgeInsets.fromLTRB(left, top, right, 0);
}

class WindowGuard extends StatefulWidget {
  const WindowGuard({super.key, required this.child, required this.adaptive});
  final bool adaptive;
  final Widget child;
  @override
  State<WindowGuard> createState() => _WindowGuardState();
}

class _WindowGuardState extends State<WindowGuard> with WidgetsBindingObserver {
  static const channel = MethodChannel('plus/window');
  List<double> data = const [];
  int sequence = 0;
  bool get ios => defaultTargetPlatform == TargetPlatform.iOS;
  @override
  void initState() {
    super.initState();
    if (ios) {
      WidgetsBinding.instance.addObserver(this);
      channel.setMethodCallHandler((call) async {
        if (call.method == 'changed') read();
      });
      read();
    }
  }

  @override
  void didChangeMetrics() => read();
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) read();
  }

  Future<void> read() async {
    final ticket = ++sequence;
    try {
      final values = await channel.invokeListMethod<num>('metrics');
      if (mounted && ticket == sequence && values != null)
        setState(() => data = values.map((v) => v.toDouble()).toList());
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }

  @override
  void dispose() {
    if (ios) {
      WidgetsBinding.instance.removeObserver(this);
      channel.setMethodCallHandler(null);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!ios) return widget.child;
    return ProtectedViewport(
        metrics: data, adaptive: widget.adaptive, child: widget.child);
  }
}

class ProtectedViewport extends StatelessWidget {
  const ProtectedViewport(
      {super.key,
      required this.metrics,
      required this.child,
      this.adaptive = true});
  final bool adaptive;
  final List<double> metrics;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final m = MediaQuery.of(context);
    final guide = metrics.length >= 11 && metrics[metrics.length - 6] == -2;
    final data = guide ? metrics.sublist(0, metrics.length - 6) : metrics;
    final safe = windowInsets(m, data);
    final w = m.size.width, h = m.size.height;
    Rect? rail;
    var contentTop = m.padding.top;
    double gutter = 0;
    if (adaptive &&
        guide &&
        metrics[metrics.length - 5] == 1 &&
        (data[0] - w).abs() < 1 &&
        (data[1] - h).abs() < 1 &&
        safe.left < w * .15) {
      final g = Rect.fromLTRB(
          metrics[metrics.length - 4],
          metrics[metrics.length - 3],
          metrics[metrics.length - 2],
          metrics.last);
      var start = math.max(g.top, safe.top) + 8;
      var edge = math.min(w - 64, w - safe.right);
      var centerTop = 0.0;
      for (var i = 5; i + 3 < data.length; i += 4) {
        final r = Rect.fromLTRB(data[i], data[i + 1], data[i + 2], data[i + 3]);
        if (r.left > w * .65 && r.top < h * .5) {
          start = math.max(start, r.bottom + 10);
          edge = math.min(edge, r.left);
        } else if (r.top < safe.top && r.bottom < h * .4) {
          centerTop = math.max(centerTop, r.bottom);
        }
      }
      final end = math.min(g.bottom,
              h - math.max(m.viewPadding.bottom, m.viewInsets.bottom)) -
          12;
      final x = g.center.dx - 28;
      if (g.width >= 55 &&
          x >= w * .65 &&
          x >= 326 &&
          edge - safe.left >= 320 &&
          end - start >= 270 &&
          x + 56 <= g.right + 1 &&
          x >= g.left - 1) {
        rail = Rect.fromLTWH(x - safe.left, end - math.min(336, end - start),
            56, math.min(336, end - start));
        gutter = math.max(w - edge, w - x + 6);
        contentTop = math.max(centerTop, math.min(12, safe.top));
      }
    }
    final consumed = EdgeInsets.only(
        left: safe.left,
        right: rail == null ? safe.right : 0,
        top: rail == null ? math.max(0, safe.top - m.padding.top) : 0);
    final adjusted = m
        .removePadding(removeLeft: true, removeRight: true)
        .copyWith(
            size: Size(m.size.width - consumed.horizontal,
                m.size.height - consumed.vertical));
    return ColoredBox(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: Padding(
            padding: consumed,
            child: ClipRect(
                child: _BarSpace(
                    rail: rail,
                    gutter: gutter,
                    top: contentTop,
                    child: MediaQuery(data: adjusted, child: child)))));
  }
}

// The final six numbers describe UIKit's bar layout guide, in window points.
class _BarSpace extends InheritedWidget {
  final Rect? rail;
  final double top, gutter;
  const _BarSpace(
      {required this.rail,
      required this.top,
      required this.gutter,
      required super.child});
  @override
  bool updateShouldNotify(_BarSpace old) =>
      rail != old.rail || top != old.top || gutter != old.gutter;
}

class TabShell extends StatelessWidget {
  final bool adaptive;
  final Widget body;
  final Widget Function(bool vertical) navigation;
  final Widget? floatingActionButton;
  const TabShell(
      {super.key,
      required this.adaptive,
      required this.body,
      required this.navigation,
      this.floatingActionButton});
  @override
  Widget build(BuildContext context) {
    final space = context.dependOnInheritedWidgetOfExactType<_BarSpace>();
    final media = MediaQuery.of(context);
    final rail = adaptive ? space?.rail : null;
    final top = rail == null ? media.padding.top : space!.top;
    return MediaQuery(
        data: media.copyWith(
            padding: media.padding.copyWith(top: top),
            viewPadding: media.viewPadding.copyWith(top: top)),
        child: Scaffold(
            extendBody: !adaptive,
            floatingActionButton: floatingActionButton,
            bottomNavigationBar: rail == null ? navigation(false) : null,
            body: Stack(fit: StackFit.expand, children: [
              Padding(
                  padding:
                      EdgeInsets.only(right: rail == null ? 0 : space!.gutter),
                  child: Builder(builder: (context) {
                    final data = MediaQuery.of(context);
                    final width = rail == null
                        ? media.size.width
                        : media.size.width - space!.gutter;
                    return MediaQuery(
                        data:
                            data.copyWith(size: Size(width, data.size.height)),
                        child: _TabContent(child: body));
                  })),
              if (rail != null)
                Positioned.fromRect(rect: rail, child: navigation(true)),
            ])));
  }
}

class _TabContent extends InheritedWidget {
  const _TabContent({required super.child});
  @override
  bool updateShouldNotify(_TabContent oldWidget) => false;
}

class RouteGuard extends StatelessWidget {
  final Widget child;
  const RouteGuard({super.key, required this.child});
  @override
  Widget build(BuildContext context) {
    final space = context.dependOnInheritedWidgetOfExactType<_BarSpace>();
    final inTab =
        context.dependOnInheritedWidgetOfExactType<_TabContent>() != null;
    final media = MediaQuery.of(context);
    final gutter = inTab ? 0.0 : space?.gutter ?? 0.0;
    // Full-screen routes use their own SafeArea, outside TabShell.
    final top = !inTab && space?.rail != null ? space!.top : media.padding.top;
    return Padding(
        padding: EdgeInsets.only(right: gutter),
        child: MediaQuery(
            data: media.copyWith(
                padding: media.padding.copyWith(top: top),
                viewPadding: media.viewPadding.copyWith(
                    top: !inTab && space?.rail != null
                        ? top
                        : media.viewPadding.top),
                size: Size(media.size.width - gutter, media.size.height)),
            child: child));
  }
}
