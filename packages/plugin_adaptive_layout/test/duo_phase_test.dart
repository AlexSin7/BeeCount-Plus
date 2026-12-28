import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_adaptive_layout/window_guard.dart';
import 'package:plugin_adaptive_layout/plugin_adaptive_layout.dart';

void main() {
  testWidgets('左右分屏、纵横折痕、过期几何值与弹窗连续性', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(920, 660);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final metrics = ValueNotifier<List<double>>([]);
    addTearDown(metrics.dispose);
    final nav = GlobalKey<NavigatorState>();
    const body = Key('body');
    const bar = Key('bar');
    await t.pumpWidget(MaterialApp(
        navigatorKey: nav,
        builder: (c, child) => ValueListenableBuilder<List<double>>(
            valueListenable: metrics,
            builder: (c, m, _) => ProtectedViewport(metrics: m, child: child!)),
        home: TabShell(
            adaptive: true,
            body: const ColoredBox(
                key: body, color: Colors.blue, child: TextField()),
            navigation: (v) => SizedBox(
                key: bar, height: 68, child: Text(v ? 'side' : 'bottom')))));
    await t.enterText(find.byType(TextField), 'draft');
    for (final left in [true, false]) {
      metrics.value = [
        920,
        660,
        left ? 76 : 0,
        left ? 0 : 76,
        0,
        -2,
        left ? 0 : 1,
        left ? 12 : 852,
        150,
        left ? 68 : 908,
        620
      ];
      await t.pumpAndSettle();
      final r = t.getRect(find.byKey(bar)), b = t.getRect(find.byKey(body));
      expect(r.overlaps(b), isFalse);
      expect(r.center.dx < 460, left);
      expect(find.text('side'), findsOneWidget);
      showModalBottomSheet<void>(
          context: nav.currentContext!,
          builder: (_) => const SizedBox(
              key: Key('sheet'), width: double.infinity, height: 180));
      await t.pumpAndSettle();
      expect(t.getRect(find.byKey(const Key('sheet'))).overlaps(r), isFalse);
      nav.currentState!.pop();
      await t.pumpAndSettle();
    }
    showDialog<void>(
        context: nav.currentContext!,
        builder: (_) =>
            const AlertDialog(content: TextField(key: Key('memo'))));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('memo')), '91.75');
    for (final fold in [
      const Rect.fromLTRB(420, 0, 420, 660),
      const Rect.fromLTRB(0, 310, 920, 322),
      const Rect.fromLTRB(490, 0, 501, 660)
    ]) {
      metrics.value = [
        920,
        660,
        0,
        0,
        0,
        -3,
        fold.left,
        fold.top,
        fold.right,
        fold.bottom
      ];
      await t.pumpAndSettle();
      expect(t.getRect(find.byKey(const Key('memo'))).overlaps(fold.inflate(7)),
          isFalse);
      expect(find.text('91.75'), findsOneWidget);
      expect(t.takeException(), isNull);
    }
    metrics.value = [951, 669, 0, 0, 0, -3, 400, 0, 422, 669];
    await t.pump();
    nav.currentState!.pop();
    await t.pumpAndSettle();
    expect(t.getRect(find.byKey(body)).width, 920);
    expect(find.text('draft'), findsOneWidget);
  });
  testWidgets('按账户身份保留选择，删除或筛出后重置', (t) async {
    const target = (2, 'acct');
    final ids = ValueNotifier<Set<Object>>({target});
    addTearDown(ids.dispose);
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ValueListenableBuilder<Set<Object>>(
                valueListenable: ids,
                builder: (c, v, _) => MasterDetail(
                    enabled: true,
                    validSelections: v,
                    empty: const Text('default'),
                    child: Builder(
                        builder: (c) => TextButton(
                            onPressed: () =>
                                DetailScope.of(c)!(target, const TextField()),
                            child: const Text('select'))))))));
    await t.tap(find.text('select'));
    await t.pump();
    await t.enterText(find.byType(TextField), 'HKD');
    ids.value = {(4, 'other'), target};
    await t.pump();
    expect(find.text('HKD'), findsOneWidget);
    ids.value = {(2, 'new')};
    await t.pump();
    expect(find.text('default'), findsOneWidget);
  });
}
