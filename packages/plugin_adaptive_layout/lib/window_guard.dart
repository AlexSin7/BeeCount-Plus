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
  const WindowGuard({super.key, required this.child});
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
    return ProtectedViewport(metrics: data, child: widget.child);
  }
}

class ProtectedViewport extends StatelessWidget {
  const ProtectedViewport(
      {super.key, required this.metrics, required this.child});
  final List<double> metrics;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final m = MediaQuery.of(context);
    final safe = windowInsets(m, metrics);
    final consumed = EdgeInsets.only(
        left: safe.left,
        right: safe.right,
        top: math.max(0, safe.top - m.padding.top));
    final adjusted = m
        .removePadding(removeLeft: true, removeRight: true)
        .copyWith(
            size: Size(m.size.width - consumed.horizontal,
                m.size.height - consumed.vertical));
    return ColoredBox(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: Padding(
            padding: consumed,
            child: ClipRect(child: MediaQuery(data: adjusted, child: child))));
  }
}
