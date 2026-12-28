import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:beecount_adapter/beecount_adapter.dart';

void main() {
  test('屏蔽自动结算片段，保留普通备注和原数据', () {
    const line = '[HKD 100.00 → CNY 91.75 · 1 HKD = 0.917500000000 CNY]';
    const note = '午餐 2人\n$line\n$line';
    expect(displayNote(note, true), '午餐 2人\n[••••]\n[••••]');
    expect(displayNote(note, false), note);
  });
  test('后台时间写入先于校验，旧结果及异常不会提前揭开遮罩', () async {
    final gate = ResumeGate();
    final saved = Completer<void>();
    final results = <bool>[];
    var checks = 0;
    gate.pause(() => saved.future);
    final first = gate.resume(() async {
      checks++;
      return false;
    }, results.add);
    expect(checks, 0);
    gate.obscure();
    saved.complete();
    await first;
    expect(results, isEmpty);
    await gate.resume(() async => true, results.add);
    expect(results, [true]);
    await gate.resume(() async => throw StateError('test'), results.add);
    expect(results, [true, true]);
  });
  testWidgets('锁屏和隐私遮罩盖住已打开的对话框，解锁保留草稿', (t) async {
    final state = ValueNotifier(0);
    addTearDown(state.dispose);
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(MaterialApp(
        navigatorKey: nav,
        builder: (c, child) => ValueListenableBuilder<int>(
            valueListenable: state,
            builder: (c, v, _) => PrivacyLayer(
                locked: v == 2,
                obscured: v == 1,
                lockScreen: const Scaffold(body: Text('PIN')),
                child: child!)),
        home: const Scaffold()));
    showDialog<void>(
        context: nav.currentContext!,
        builder: (_) => const AlertDialog(content: TextField()));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'private');
    for (final v in [1, 2, 0]) {
      state.value = v;
      await t.pumpAndSettle();
      expect(find.text('private'), v == 0 ? findsOneWidget : findsNothing);
      expect(find.text('PIN'), v == 2 ? findsOneWidget : findsNothing);
    }
  });
}
