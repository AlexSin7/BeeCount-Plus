import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_adaptive_layout/window_guard.dart';

void main() {
  test('不累加安全区，拒绝上一窗口数据，普通手机不增加边距', () {
    const media = MediaQueryData(
        size: Size(457, 678),
        padding: EdgeInsets.only(right: 64),
        viewPadding: EdgeInsets.only(right: 64));
    expect(
        windowInsets(media, [457, 678, 0, 64, 0, 400, 70, 457, 172]).right, 64);
    expect(windowInsets(media, [951, 669, 99, 95, 0]).right, 64);
    expect(
        windowInsets(const MediaQueryData(size: Size(390, 844)),
            [390, 844, 0, 0, 59, 135, 0, 255, 55]),
        const EdgeInsets.only(top: 59));
  });
  testWidgets('外屏到内屏再返回，右侧状态区、左侧状态区和底栏均不覆盖内容', (t) async {
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    for (final s in [
      const Size(457, 678),
      const Size(951, 669),
      const Size(457, 678)
    ]) {
      for (final left in [false, true]) {
        t.view.physicalSize = s;
        final r = left
            ? const Rect.fromLTRB(0, 36, 72, 180)
            : Rect.fromLTRB(s.width - 72, 36, s.width, 180);
        await t.pumpWidget(MaterialApp(
            home: ProtectedViewport(
                metrics: [
              s.width,
              s.height,
              0,
              0,
              0,
              r.left,
              r.top,
              r.right,
              r.bottom
            ],
                child: Scaffold(
                    extendBody: false,
                    bottomNavigationBar:
                        const SizedBox(key: Key('nav'), height: 105),
                    body: Column(children: [
                      const TextField(),
                      Expanded(
                          child: ListView(children: [
                        for (var i = 0; i < 20; i++)
                          ListTile(title: Text('row $i'))
                      ]))
                    ])))));
        await t.pump();
        if (s == const Size(457, 678) &&
            !left &&
            find.text('draft').evaluate().isEmpty)
          await t.enterText(find.byType(TextField), 'draft');
        expect(find.text('draft'), findsOneWidget);
        expect(t.getRect(find.byType(TextField)).overlaps(r), isFalse);
        expect(t.getRect(find.byType(ListView)).overlaps(r), isFalse);
        expect(t.getRect(find.byType(ListView)).bottom,
            lessThanOrEqualTo(t.getRect(find.byKey(const Key('nav'))).top));
        expect(t.takeException(), isNull);
      }
    }
  });
  testWidgets('侧栏仅在启用且系统提供足够空间时出现，切换保留输入', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(457, 678);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    for (final mode in ['bottom', 'right', 'short', 'right', 'disabled']) {
      final active = mode != 'disabled';
      await t.pumpWidget(MaterialApp(
          home: ProtectedViewport(
              adaptive: active,
              metrics: [
                457,
                678,
                0,
                80,
                0,
                377,
                12,
                457,
                161,
                if (mode != 'bottom') ...[
                  -2,
                  1,
                  387,
                  190,
                  443,
                  mode == 'short' ? 320 : 650
                ]
              ],
              child: TabShell(
                  adaptive: active,
                  body: const TextField(),
                  navigation: (side) => SizedBox(
                      height: 56, child: Text(side ? 'rail' : 'bottom'))))));
      await t.pump();
      if (mode == 'bottom') await t.enterText(find.byType(TextField), '128.50');
      expect(find.text('128.50'), findsOneWidget);
      expect(find.text(mode == 'right' ? 'rail' : 'bottom'), findsOneWidget);
      expect(t.takeException(), isNull);
    }
  });
}
