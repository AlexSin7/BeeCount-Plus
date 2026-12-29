import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'dart:math' as math;
import 'dart:ui' show DisplayFeature, DisplayFeatureType, DisplayFeatureState;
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
    final w = m.size.width, h = m.size.height;
    final current = metrics.length >= 5 &&
        metrics.every((v) => v.isFinite) &&
        (metrics[0] - w).abs() < 1 &&
        (metrics[1] - h).abs() < 1;
    final data = current ? metrics.take(5).toList() : <double>[];
    final folds = <Rect>[];
    Rect? guide;
    bool left = false;
    if (current) {
      for (int i = 5; i < metrics.length;) {
        final tag = metrics[i];
        if (tag == -2 && i + 6 == metrics.length) {
          left = metrics[i + 1] == 0;
          guide = Rect.fromLTRB(
              metrics[i + 2], metrics[i + 3], metrics[i + 4], metrics[i + 5]);
          break;
        }
        if (tag == -3 && i + 5 <= metrics.length) {
          folds.add(Rect.fromLTRB(
              metrics[i + 1], metrics[i + 2], metrics[i + 3], metrics[i + 4]));
          i += 5;
        } else if (i + 4 <= metrics.length) {
          data.addAll(metrics.getRange(i, i + 4));
          i += 4;
        } else {
          break;
        }
      }
    }
    final safe = windowInsets(m, data);
    Rect? rail;
    var contentTop = m.padding.top;
    double gutter = 0;
    final near = left ? safe.left : safe.right;
    final far = left ? safe.right : safe.left;
    if (adaptive && guide != null && folds.isEmpty && far < w * .15) {
      final g = guide;
      var start = math.max(g.top, safe.top) + 8;
      var edge = math.max(64.0, near);
      var centerTop = 0.0;
      for (int i = 5; i + 3 < data.length; i += 4) {
        final r = Rect.fromLTRB(data[i], data[i + 1], data[i + 2], data[i + 3]);
        final inset = left ? r.right : w - r.left;
        if (inset < w * .35 && r.top < h * .5) {
          start = math.max(start, r.bottom + 10);
          edge = math.max(edge, inset);
        } else if (r.top < safe.top && r.bottom < h * .4) {
          centerTop = math.max(centerTop, r.bottom);
        }
      }
      final end = math.min(g.bottom,
              h - math.max(m.viewPadding.bottom, m.viewInsets.bottom)) -
          12;
      final x = g.center.dx - 28;
      final needed = math.max(edge, (left ? x + 56 : w - x) + 6);
      if (g.width >= 55 &&
          x >= 0 &&
          x + 56 <= w &&
          needed <= w * .35 &&
          w - needed - far >= 320 &&
          end - start >= 270) {
        final height = math.min(336.0, end - start);
        rail = Rect.fromLTWH(left ? x : x - far, end - height, 56, height);
        gutter = needed;
        contentTop = math.max(centerTop, math.min(12, safe.top));
      }
    }
    final consumed = EdgeInsets.only(
        left: rail != null && left ? 0 : safe.left,
        right: rail != null && !left ? 0 : safe.right,
        top: rail == null ? math.max(0, safe.top - m.padding.top) : 0);
    var area = consumed.deflateRect(Offset.zero & m.size);
    // Crop the entire navigator, including modal overlays, to one continuous
    // surface while a physical division is active. Keep the child mounted.
    if (adaptive) {
      for (final fold in folds) {
        final vertical = fold.height >= fold.width;
        final gap = fold.inflate(8);
        if (!gap.overlaps(area)) continue;
        final a = vertical
            ? Rect.fromLTRB(area.left, area.top, gap.left, area.bottom)
            : Rect.fromLTRB(area.left, area.top, area.right, gap.top);
        final b = vertical
            ? Rect.fromLTRB(gap.right, area.top, area.right, area.bottom)
            : Rect.fromLTRB(area.left, gap.bottom, area.right, area.bottom);
        double usable(Rect r) => r.isEmpty
            ? 0
            : r.width *
                math.max(
                    0.0, math.min(r.bottom, h - m.viewInsets.bottom) - r.top);
        final chosen = usable(a) >= usable(b) ? a : b;
        if (!chosen.isEmpty) area = chosen;
      }
    }
    final pad = EdgeInsets.fromLTRB(
        area.left, area.top, w - area.right, h - area.bottom);
    final adjusted = m.copyWith(
        size: area.size,
        viewInsets: EdgeInsets.only(
            bottom: math.max(0, m.viewInsets.bottom - pad.bottom)),
        padding: EdgeInsets.only(
            top: area.top > consumed.top ? 0 : m.padding.top,
            bottom: area.bottom < h ? 0 : m.padding.bottom),
        viewPadding: EdgeInsets.only(
            top: area.top > consumed.top ? 0 : m.viewPadding.top,
            bottom: area.bottom < h ? 0 : m.viewPadding.bottom),
        displayFeatures: [
          ...m.displayFeatures,
          if (rail != null)
            DisplayFeature(
                bounds: Rect.fromLTWH(
                    left ? 0 : area.width - gutter, 0, gutter, area.height),
                type: DisplayFeatureType.cutout,
                state: DisplayFeatureState.unknown)
        ]);
    return ColoredBox(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: Padding(
            padding: pad,
            child: ClipRect(
                child: _BarSpace(
                    rail: rail,
                    left: left,
                    gutter: gutter,
                    top: contentTop,
                    child: MediaQuery(data: adjusted, child: child)))));
  }
}

// The final six numbers describe UIKit's bar layout guide, in window points.
class _BarSpace extends InheritedWidget {
  final Rect? rail;
  final bool left;
  final double top, gutter;
  const _BarSpace(
      {required this.rail,
      required this.left,
      required this.top,
      required this.gutter,
      required super.child});
  @override
  bool updateShouldNotify(_BarSpace old) =>
      left != old.left ||
      rail != old.rail ||
      top != old.top ||
      gutter != old.gutter;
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
                  padding: EdgeInsets.only(
                      left: rail != null && space!.left ? space.gutter : 0,
                      right: rail != null && !space!.left ? space.gutter : 0),
                  child: Builder(builder: (context) {
                    final data = MediaQuery.of(context);
                    final width = rail == null
                        ? media.size.width
                        : media.size.width - space!.gutter;
                    return MediaQuery(
                        data: data.copyWith(
                            size: Size(width, data.size.height),
                            displayFeatures:
                                rail == null ? data.displayFeatures : const []),
                        child: _InsetApplied(child: body));
                  })),
              if (rail != null)
                Positioned.fromRect(rect: rail, child: navigation(true)),
            ])));
  }
}

class _InsetApplied extends InheritedWidget {
  const _InsetApplied({required super.child});
  @override
  bool updateShouldNotify(_InsetApplied oldWidget) => false;
}

class RouteGuard extends StatelessWidget {
  final Widget child;
  const RouteGuard({super.key, required this.child});
  @override
  Widget build(BuildContext context) {
    final space = context.dependOnInheritedWidgetOfExactType<_BarSpace>();
    final alreadyInset =
        context.dependOnInheritedWidgetOfExactType<_InsetApplied>() != null;
    final media = MediaQuery.of(context);
    final gutter = alreadyInset ? 0.0 : space?.gutter ?? 0.0;
    // Full-screen routes use their own SafeArea, outside TabShell.
    final top =
        !alreadyInset && space?.rail != null ? space!.top : media.padding.top;
    return Padding(
        padding: EdgeInsets.only(
            left: space?.left == true ? gutter : 0,
            right: space?.left == true ? 0 : gutter),
        child: MediaQuery(
            data: media.copyWith(
                padding: media.padding.copyWith(top: top),
                viewPadding: media.viewPadding.copyWith(
                    top: !alreadyInset && space?.rail != null
                        ? top
                        : media.viewPadding.top),
                size: Size(media.size.width - gutter, media.size.height),
                displayFeatures: gutter > 0 ? const [] : media.displayFeatures),
            child: _InsetApplied(child: child)));
  }
}
