import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_adaptive_layout/plugin_adaptive_layout.dart';

void main() {
  testWidgets('键盘、安全区、字体、弹窗和前后台变化保持草稿', (t) async {
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.binding.setSurfaceSize(const Size(1024, 800));
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(MaterialApp(
        navigatorKey: nav,
        theme: ThemeData.dark(),
        home: Scaffold(
            body: AdaptivePair(
                enabled: true,
                primary: const TextField(),
                secondary: Builder(
                    builder: (c) => TextButton(
                        onPressed: () => showDialog<void>(
                            context: c,
                            builder: (_) =>
                                const AlertDialog(title: Text('确认'))),
                        child: const Text('open')))))));
    await t.enterText(find.byType(TextField), 'HKD -128.50');
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    t.view.viewInsets = const FakeViewPadding(bottom: 320);
    addTearDown(t.view.resetViewInsets);
    t.view.padding = const FakeViewPadding(left: 32, right: 12);
    addTearDown(t.view.resetPadding);
    t.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    for (final s in [
      const Size(390, 844),
      const Size(844, 390),
      const Size(1024, 850)
    ]) {
      await t.binding.setSurfaceSize(s);
      await t.pump();
      expect(find.text('确认'), findsOneWidget);
      expect(t.takeException(), isNull);
    }
    nav.currentState!.pop();
    await t.pumpAndSettle();
    expect(find.text('HKD -128.50'), findsOneWidget);
  });
}
