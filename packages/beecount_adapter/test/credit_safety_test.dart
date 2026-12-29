import 'dart:io';
import 'package:beecount_adapter/beecount_adapter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final g = CreditGroup('11111111-2222-4333-8444-555555555555', 'Harbor', 'CNY',
      BigInt.from(5000000), ['a']);
  CreditCardRef card(String code, BigInt? n) =>
      (id: 'a', name: 'Test', currency: code, balance: n, hidden: true);
  test('跨币种、缺失余额与重复入组均拒绝，迁移后按稳定标识匹配', () {
    expect(
        () => checkMembers([g], [card('USD', BigInt.zero)]), throwsStateError);
    expect(() => checkMembers([g], [card('CNY', null)]), throwsStateError);
    expect(
        () => packCredit([
              g,
              CreditGroup('11111111-2222-4333-8444-555555555556', 'Other',
                  'CNY', BigInt.one, ['a'])
            ]),
        throwsFormatException);
    final copy = unpackCredit(packCredit([g]));
    checkMembers(copy, [card('CNY', BigInt.from(-123))]);
    expect(
        CreditTotals.calculate(copy.single, [card('CNY', BigInt.from(-123))])!
            .used,
        BigInt.from(123));
  });
  test('关联失败不覆盖更新，关闭重开恢复且解绑不删组', () async {
    final d = await Directory.systemTemp.createTemp('credit-store-');
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    m.setMockMethodCallHandler(channel, (call) async => d.path);
    features.value = const Flags(sharedCredit: true);
    final ctl = CreditController();
    addTearDown(() async {
      ctl.dispose();
      features.value = const Flags();
      m.setMockMethodCallHandler(channel, null);
      await d.delete(recursive: true);
    });
    await ctl.reload();
    await ctl.save([], [g]);
    final stale = CreditDraft()..choose(ctl, g);
    await ctl.store!.write([
      g
    ], [
      g.members(['b'])
    ]);
    await expectLater(stale.commit(ctl, 'c', 'CNY'), throwsStateError);
    expect(ctl.owner('b')?.id, g.id);
    expect(ctl.owner('c'), isNull);
    features.value = const Flags();
    await expectLater(ctl.save(ctl.groups!, []), throwsStateError);
    features.value = const Flags(sharedCredit: true);
    await ctl.reload();
    expect(ctl.owner('b')?.id, g.id);
    final remove = CreditDraft()..choose(ctl, null);
    await remove.commit(ctl, 'b', 'CNY');
    expect(ctl.groups!.single.accountSyncIds, isEmpty);
  });
  testWidgets('大字体深色模式下超额、独立额度和缺失成员显示', (t) async {
    await t.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => t.binding.setSurfaceSize(null));
    for (final hidden in [false, true]) {
      for (final valid in [false, true]) {
        final totals = CreditTotals.calculate(
            g, valid ? [card('CNY', BigInt.from(-5200000))] : []);
        await t.pumpWidget(MaterialApp(
            theme: ThemeData.dark(),
            home: Builder(
                builder: (c) => MediaQuery(
                    data: MediaQuery.of(c)
                        .copyWith(textScaler: const TextScaler.linear(1.8)),
                    child: Scaffold(
                        body: Text(creditSummary(c, totals, hidden)))))));
        expect(
            find.textContaining(!valid
                ? 'Check shared limit'
                : hidden
                    ? '••••'
                    : '104%'),
            findsOneWidget);
        expect(t.takeException(), isNull);
      }
    }
  });
  for (final locale in [
    const Locale('zh'),
    const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
    const Locale('en')
  ]) {
    testWidgets('共享额度文案和隐藏金额 $locale', (t) async {
      final totals =
          CreditTotals.calculate(g, [card('CNY', BigInt.from(-5200000))]);
      await t.pumpWidget(Directionality(
          textDirection: TextDirection.ltr,
          child: Localizations(
              locale: locale,
              delegates: const [DefaultWidgetsLocalizations.delegate],
              child: Builder(
                  builder: (c) => Column(children: [
                        Text(creditTitle(c)),
                        Text(creditSummary(c, totals, false)),
                        Text(creditSummary(c, totals, true))
                      ])))));
      expect(find.textContaining('104%'), findsOneWidget);
      expect(find.text('••••'), findsOneWidget);
      expect(
          find.text(locale.languageCode == 'en'
              ? 'Shared credit limits'
              : locale.scriptCode == 'Hant'
                  ? '信用卡共用額度'
                  : '信用卡共享额度'),
          findsOneWidget);
    });
  }
}
