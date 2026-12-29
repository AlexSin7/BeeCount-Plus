import 'package:beecount/pages/account/account_edit_page.dart';
import 'package:beecount_business_ui/beecount_business_ui.dart'
    show BeeCompactAccountRow, BeeAssetTypeGroup;
import 'package:beecount/pages/category/category_manage_page.dart';
import 'package:beecount/pages/category/category_edit_page.dart';
import 'package:beecount/providers/security_providers.dart';
import 'package:beecount/pages/auth/app_lock_screen.dart';
import 'package:beecount/services/security/app_lock_service.dart';
import 'package:beecount/pages/account/account_detail_page.dart';
import 'duo.dart';
import 'package:beecount_adapter/settlement.dart';
import 'port.dart';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:beecount/cloud/sync_service.dart';
import 'package:beecount/data/db.dart';
import 'package:beecount/data/repositories/local/local_repository.dart';
import 'package:beecount/l10n/app_localizations.dart';
import 'package:beecount/providers.dart';
import 'package:beecount/pages/account/accounts_page.dart';
import 'package:beecount/pages/calendar/calendar_page.dart';
import 'package:beecount/pages/main/home_page.dart';
import 'package:beecount/pages/main/analytics_page.dart';
import 'package:beecount/pages/transaction/search_page.dart';
import 'package:beecount/pages/transaction/transaction_detail_page.dart';
import 'package:beecount/pages/transaction/transaction_editor_page.dart';
import 'package:beecount_ui/beecount_ui.dart';
import 'package:beecount_adapter/beecount_adapter.dart';
import 'package:plugin_multi_currency/plugin_multi_currency.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    final fonts =
        '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
    for (final font in {
      'Roboto': 'Roboto-Regular.ttf',
      'MaterialIcons': 'MaterialIcons-Regular.otf'
    }.entries) {
      final loader = FontLoader(font.key);
      loader.addFont(File('$fonts/${font.value}')
          .readAsBytes()
          .then((b) => ByteData.sublistView(b)));
      await loader.load();
    }
  });
  late BeeDatabase db;
  late LocalRepository repo;
  late ProviderContainer scope;
  late int tx;
  duoTests(() => scope);
  setUp(() async {
    SharedPreferences.setMockInitialValues({'auto_sync': false});
    db = BeeDatabase.forTesting(NativeDatabase.memory());
    repo = LocalRepository(db);
    await db.customStatement(
        "INSERT INTO ledgers(id,name,currency) VALUES(1,'Plus','CNY')");
    for (final e in {'USD': 1000.0, 'CNY': 10000.0, 'HKD': 5000.0}.entries) {
      await repo.createAccount(
          ledgerId: 1,
          name: 'HSBC ${e.key}',
          currency: e.key,
          initialBalance: e.value,
          syncId: 'test-${e.key}');
    }
    tx = await repo.addTransaction(
        ledgerId: 1,
        type: 'expense',
        accountId: 1,
        amount: 100,
        currencyCode: 'USD',
        nativeAmount: 720,
        happenedAt: DateTime(2026, 12, 23, 12, 30));
    await repo.upsertAutoRates(
        base: 'CNY',
        rateDate: '2026-12-23',
        rates: {'USD': '7.20', 'HKD': '0.92'},
        source: 'synthetic',
        fetchedAt: DateTime.now().toUtc());
    scope = ProviderContainer(overrides: [
      currencyPickerRatesProvider('CNY')
          .overrideWith((ref) => Stream.value({'HKD': 0.92})),
      databaseProvider.overrideWithValue(db),
      repositoryProvider.overrideWithValue(repo),
      currentLedgerIdProvider.overrideWith((ref) => 1),
      syncServiceProvider.overrideWithValue(LocalOnlySyncService())
    ]);
  });
  tearDown(() async {
    scope.dispose();
    await db.close();
    features.value = const Flags();
  });
  for (var bits = 0; bits < 8; bits++) {
    test('原生余额与八种组合 $bits', () async {
      features.value = Flags.decode(bits);
      final accounts = await repo.getAllAccounts();
      expect(accounts.length, 3);
      final totals = {
        for (final a in accounts)
          a.currency:
              nativeMinor(a.currency, await repo.getAccountBalance(a.id))
      };
      expect(totals['USD'], BigInt.from(90000));
      expect(value(totals, 'CNY', {'CNY': '1', 'HKD': '0.92', 'USD': '7.20'}),
          BigInt.from(2108000));
      expect((await db.select(db.transactions).get()).single.nativeAmount, 720);
    });
  }
  testWidgets('共享授信新建卡、关联、额度管理和解绑保留原卡', (t) async {
    features.value = const Flags(sharedCredit: true, layout: true);
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    final dir = (await t
        .runAsync(() => Directory.systemTemp.createTemp('credit-ui-')))!;
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async => dir.path);
    addTearDown(() async {
      messenger.setMockMethodCallHandler(channel, null);
      await dir.delete(recursive: true);
    });
    Future<void> wait() async {
      for (int i = 0; i < 12; i++) {
        await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 12)));
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> tap(Finder f) async {
      await t.ensureVisible(f);
      await wait();
      await t.tap(f);
      await wait();
    }

    Finder key(String id) => find.byKey(ValueKey(id));
    final id = await repo.createAccount(
        ledgerId: 1,
        name: 'Alpha',
        type: 'credit_card',
        currency: 'CNY',
        initialBalance: -8000,
        creditLimit: 23000,
        syncId: 'test-alpha');
    final alpha = (await repo.getAccount(id))!;
    final store = CreditStore(File('${dir.path}/plus-credit-v1.json'));
    Future<List<CreditGroup>> read() async => (await t.runAsync(store.read))!;
    try {
      await t.pumpWidget(UncontrolledProviderScope(
          container: scope,
          child: MaterialApp(
              theme: beeTheme(brightness: Brightness.light),
              locale: const Locale('en'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Builder(
                  builder: (context) => Scaffold(
                          body: Column(children: [
                        for (final item in [
                          'create',
                          'edit',
                          'assets',
                          'detail'
                        ])
                          TextButton(
                              onPressed: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) => switch (item) {
                                            'assets' =>
                                              const AccountsPage(asTab: true),
                                            'detail' =>
                                              AccountDetailPage(account: alpha),
                                            'edit' => AccountEditPage(
                                                ledgerId: 1, account: alpha),
                                            _ =>
                                              const AccountEditPage(ledgerId: 1)
                                          })),
                              child: Text(item))
                      ]))))));
      await wait();
      await tap(find.text('create'));
      final l = AppLocalizations.of(t.element(find.byType(AccountEditPage)));
      await tap(find.text(l.accountTypeCreditCard));
      await t.enterText(key('account-name'), 'Beta');
      await t.enterText(key('account-balance-amount'), '2000');
      await tap(find.text('Shared'));
      await tap(find.byKey(const ValueKey('new')));
      await t.enterText(key('credit-name'), 'Harbor');
      await t.enterText(key('credit-limit'), '50000');
      await tap(key('bank-commit'));
      expect(key('credit-selected'), findsOneWidget);
      for (final pair in {
        'account-billing-day': '5',
        'account-payment-due-day': '25'
      }.entries) {
        await tap(key(pair.key));
        await tap(find.descendant(
            of: find.byType(BeeSheet), matching: find.text(pair.value)));
      }
      await tap(find.text(l.commonSave));
      for (var i = 0;
          i < 15 && find.byType(AccountEditPage).evaluate().isNotEmpty;
          i++) {
        await wait();
      }
      final beta =
          (await repo.getAllAccounts()).singleWhere((a) => a.name == 'Beta');
      expect((await read()).single.accountSyncIds, [beta.syncId]);
      expect(beta.billingDay, 5);
      expect(beta.paymentDueDay, 25);
      await wait();
      await tap(find.text('edit'));
      await tap(find.text('Shared'));
      await tap(find.text('Harbor'));
      await tap(find.text(l.commonSave));
      for (var i = 0;
          i < 15 && find.byType(AccountEditPage).evaluate().isNotEmpty;
          i++) {
        await wait();
      }
      expect((await read()).single.accountSyncIds,
          containsAll([alpha.syncId, beta.syncId]));
      expect((await repo.getAccount(id))!.creditLimit, 23000);
      await tap(find.text('detail'));
      expect(find.textContaining('40,000.00'), findsWidgets);
      expect(find.textContaining('This card   CNY 8,000.00'), findsOneWidget);
      expect(find.textContaining('Other cards   CNY 2,000.00'), findsOneWidget);
      Future<void> refresh() async {
        scope.read(statsRefreshProvider.notifier).state++;
        await wait();
      }

      final expense = await repo.addTransaction(
          ledgerId: 1,
          type: 'expense',
          amount: 1000,
          accountId: id,
          happenedAt: DateTime(2026, 12, 23));
      await refresh();
      expect(find.textContaining('39,000.00'), findsWidgets);
      await repo.updateTransaction(
          id: expense, type: 'expense', amount: 500, accountId: id);
      await refresh();
      expect(find.textContaining('39,500.00'), findsWidgets);
      await repo.deleteTransaction(expense);
      await refresh();
      expect(find.textContaining('40,000.00'), findsWidgets);
      final payment = await repo.addTransaction(
          ledgerId: 1,
          type: 'transfer',
          accountId: 2,
          toAccountId: beta.id,
          amount: 4000,
          happenedAt: DateTime(2026, 12, 24));
      await refresh();
      expect(await repo.getAccountBalance(beta.id), 2000);
      expect(find.textContaining('42,000.00'), findsWidgets);
      expect(find.textContaining('44,000.00'), findsNothing);
      await repo.deleteTransaction(payment);
      await refresh();
      expect(find.textContaining('40,000.00'), findsWidgets);
      await repo.setAccountHidden(beta.id, true);
      await refresh();
      expect(find.textContaining('40,000.00'), findsWidgets);
      await repo.setAccountHidden(beta.id, false);
      await refresh();
      scope.read(hideAmountsProvider.notifier).state = true;
      await wait();
      expect(find.textContaining('40,000.00'), findsNothing);
      expect(find.textContaining('50,000.00'), findsNothing);
      scope.read(hideAmountsProvider.notifier).state = false;
      await wait();
      features.value = const Flags(layout: true);
      await wait();
      expect(find.byType(CreditPanel), findsNothing);
      features.value = const Flags(layout: true, sharedCredit: true);
      await wait();
      expect(find.textContaining('40,000.00'), findsWidgets);
      await tap(find.textContaining('Shared limit · Harbor'));
      expect(find.byType(CreditManager), findsOneWidget);
      await tap(find.byType(BackButton).first);
      await tap(find.byType(BackButton).first);
      await tap(find.text('assets'));
      final list = find
          .descendant(
              of: find.byType(AccountsPage), matching: find.byType(ListView))
          .first;
      for (int i = 0;
          i < 5 && find.text('Beta').hitTestable().evaluate().isEmpty;
          i++) {
        await t.drag(list, const Offset(0, -240));
        await wait();
      }
      final sharedRows = t
          .widgetList<BeeCompactAccountRow>(find.byType(BeeCompactAccountRow))
          .where((r) => r.name == 'Alpha' || r.name == 'Beta');
      expect(sharedRows.length, 2);
      for (final row in sharedRows) {
        expect(row.creditLeft, contains('40,000.00'));
        expect(row.progress, .2);
      }
      if (const bool.fromEnvironment('CREDIT_CAPTURE'))
        await expectLater(
            find.byType(AccountsPage), matchesGoldenFile('credit-list.png'));

      await tap(find.byTooltip(l.commonSettings));
      await tap(key('shared-credit-manager'));
      expect(find.byType(CreditManager), findsOneWidget);
      await tap(find.textContaining('Harbor').first);
      expect(find.textContaining('40,000.00'), findsWidgets);
      t.view.physicalSize = const Size(951, 669);
      await wait();
      if (const bool.fromEnvironment('CREDIT_CAPTURE'))
        await expectLater(
            find.byType(CreditManager), matchesGoldenFile('credit-wide.png'));
      await tap(find.text('Edit limit and cards'));
      await t.enterText(key('credit-name'), 'Harbor updated');
      for (final width in [
        320,
        375,
        390,
        430,
        500,
        600,
        700,
        768,
        820,
        840,
        1024,
        1366,
        390
      ]) {
        t.view.physicalSize = Size(width.toDouble(), width >= 700 ? 669 : 844);
        await t.pump();
        await t.pump(const Duration(milliseconds: 200));
        expect(find.text('Harbor updated'), findsOneWidget);
        expect(t.takeException(), isNull);
      }
      await tap(find.text('Beta'));
      await tap(key('bank-commit'));
      await tap(find.descendant(
          of: find.byType(BeeDialog), matching: find.text(l.commonConfirm)));
      for (var i = 0;
          i < 10 && (await read()).single.accountSyncIds.length != 1;
          i++) {
        await wait();
      }
      expect((await read()).single.accountSyncIds, [alpha.syncId]);
      expect(await repo.getAccountBalance(id), -8000);
      await tap(find.text('Dissolve group'));
      await tap(find.descendant(
          of: find.byType(BeeDialog), matching: find.text(l.commonConfirm)));
      for (var i = 0; i < 10 && (await read()).isNotEmpty; i++) {
        await wait();
      }
      expect(await read(), isEmpty);
      expect((await repo.getAllAccounts()).length, 5);
      expect((await db.select(db.transactions).get()).length, 1);
    } finally {
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 5));
    }
  });
  final group = Group('test', 'HSBC', '🏦', 'USD', 'CNY', false,
      {'USD': 'test-USD', 'CNY': 'test-CNY', 'HKD': 'test-HKD'});
  test('C D H 真库事务中断、重复提交、手续费和历史快照', () async {
    final rates = {'USD': '7.2', 'CNY': '1', 'HKD': '0.92'};
    const key = 'c2b990dc-b5b6-4a2c-9286-0999a1561cfa';
    final post = Settlement(key, group,
        Quote('USD', 'HKD', '100', '778', 'HKD', '5', false), 'CNY', rates);
    final port = LocalPort(repo, 1);
    await db.customStatement(
        "CREATE TRIGGER fail_leg BEFORE INSERT ON transactions WHEN NEW.type='income' BEGIN SELECT RAISE(ABORT,'synthetic interruption'); END");
    await expectLater(post.post(port), throwsA(anything));
    expect((await db.select(db.transactions).get()).length, 1);
    expect(await repo.getAccountBalance(1), 900);
    await db.customStatement('DROP TRIGGER fail_leg');
    expect(await post.post(port), isTrue);
    expect(await post.post(port), isFalse);
    expect(await repo.getAccountBalance(1), 800);
    expect(await repo.getAccountBalance(2), 10000);
    expect(await repo.getAccountBalance(3), 5773);
    final entries = await db.select(db.transactions).get();
    expect(entries.length, 4);
    expect(entries.where((t) => !t.excludeFromStats).length, 2);
    rates['USD'] = '7.9';
    expect(entries.last.nativeAmount, 4.6);
    expect(entries.last.note, contains('7.780000000000'));
    await db.customStatement(
        'DELETE FROM transactions WHERE sync_id=?', [post.legs.last.id]);
    await expectLater(post.post(port), throwsStateError);
    expect((await db.select(db.transactions).get()).length, 3);
  });
  for (final name in [
    'assets-empty',
    'assets-card',
    'insights-empty',
    'recording'
  ]) {
    testWidgets('展开布局 $name', (t) async {
      features.value = const Flags(layout: true);
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(951, 669);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      await t.runAsync(() async {
        await db.delete(db.transactions).go();
        await db.delete(db.accounts).go();
        if (name == 'assets-card')
          await repo.createAccount(
              ledgerId: 1,
              name: '测试信用卡',
              type: 'credit_card',
              currency: 'CNY',
              syncId: 'test-cny-credit');
        if (name == 'recording')
          for (final label
              in '餐饮 交通 购物 娱乐 居家 家庭 通讯 水电 住房 医疗 教育 宠物 运动 美容 数码 旅行 烟酒 维修 社交 母婴 学习 汽车 打车 地铁 外卖 物业 停车'
                  .split(' ')) {
            await repo.createCategory(name: label, kind: 'expense');
          }
      });
      final theme = beeTheme(brightness: Brightness.dark);
      final page = switch (name) {
        'assets-empty' || 'assets-card' => const AccountsPage(asTab: true),
        'insights-empty' => const AnalyticsPage(),
        _ => const TransactionEditorPage(initialKind: 'expense')
      };
      final key = GlobalKey();
      try {
        await t.pumpWidget(UncontrolledProviderScope(
            container: scope,
            child: MaterialApp(
                theme: theme.copyWith(
                    textTheme: theme.textTheme.apply(fontFamily: 'Review')),
                locale: const Locale('zh'),
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: RepaintBoundary(
                    key: key,
                    child: MediaQuery(
                        data: const MediaQueryData(
                            size: Size(951, 669),
                            padding: EdgeInsets.only(top: 82, bottom: 34),
                            viewPadding: EdgeInsets.only(top: 82, bottom: 34)),
                        child: ProtectedViewport(metrics: const [
                          951,
                          669,
                          0,
                          84,
                          82,
                          867,
                          10,
                          951,
                          114,
                          -2,
                          1,
                          881,
                          125,
                          937,
                          635
                        ], child: page))))));
        for (int i = 0; i < 20; i++) {
          await t.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 10)));
          await t.pump(const Duration(milliseconds: 100));
        }
        expect(t.takeException(), isNull);
        if (name == 'assets-empty') {
          expect(
              t.getCenter(find.byKey(const ValueKey('accounts-empty-card'))).dx,
              closeTo(433.5, 2));
          expect(find.byType(MasterDetail), findsNothing);
        }
        if (name == 'assets-card') {
          final detail = find.byType(AccountDetailPage);
          expect(detail, findsOneWidget);
          expect(
              t.widget<AccountDetailPage>(detail).account.type, 'credit_card');
          expect(t.getCenter(detail).dx, greaterThan(475));
          expect(find.text('资产管理'), findsNothing);
        }
        if (name == 'insights-empty') {
          expect(find.byType(InsightColumns), findsOneWidget);
          expect(find.text('暂无数据'), findsOneWidget);
        }
        if (name == 'recording') {
          final key7 = t.getRect(find.byKey(const ValueKey('recording-key-7')));
          expect(key7.height, greaterThan(52));
          expect(
              t.getRect(find.byKey(const ValueKey('recording-equals'))).top -
                  t
                      .getRect(find.byKey(const ValueKey('recording-key-0')))
                      .bottom,
              greaterThanOrEqualTo(8));
          expect(t.getCenter(find.byKey(const ValueKey('recording-amount'))).dy,
              lessThan(125));
        }
        if (const bool.fromEnvironment('DUO_CAPTURE'))
          await expectLater(find.byKey(key), matchesGoldenFile('$name.png'));
      } finally {
        await t.pumpWidget(const SizedBox.shrink());
        await t.pump(const Duration(seconds: 4));
      }
    });
  }
  for (final scenario in ['expense', 'income', 'unlinked']) {
    testWidgets('母账户跨币种选择并入账 $scenario', (t) async {
      final kind = scenario == 'income' ? 'income' : 'expense';
      features.value = const Flags(currency: true, layout: true);
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      final dir = (await t
          .runAsync(() => Directory.systemTemp.createTemp('wallet-picker-')))!;
      const channel = MethodChannel('plugins.flutter.io/path_provider');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async => dir.path);
      addTearDown(() async {
        messenger.setMockMethodCallHandler(channel, null);
        await dir.delete(recursive: true);
      });
      final store = GroupStore(File('${dir.path}/beecount-plus-v1.json'));
      await t.runAsync(() => store.write([], [
            Group('sample', 'Harbor Bank', '🏦', 'CNY', 'CNY', false,
                {'CNY': 'test-CNY', 'HKD': 'test-HKD', 'USD': 'test-USD'})
          ]));
      final category =
          await t.runAsync(() => repo.createCategory(name: 'Test', kind: kind));
      Future<void> wait() async {
        for (var i = 0; i < 12; i++) {
          await t.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 15)));
          await t.pump(const Duration(milliseconds: 100));
        }
      }

      try {
        await t.pumpWidget(UncontrolledProviderScope(
            container: scope,
            child: MaterialApp(
                theme: beeTheme(brightness: Brightness.dark).copyWith(
                    textTheme:
                        ThemeData.dark().textTheme.apply(fontFamily: 'Roboto')),
                locale: const Locale('en'),
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: Builder(
                    builder: (c) => TextButton(
                        onPressed: () => Navigator.push(
                            c,
                            MaterialPageRoute(
                                builder: (_) => TransactionEditorPage(
                                    initialKind: kind,
                                    initialCategoryId: category,
                                    initialCurrencyCode: 'CNY',
                                    initialAmount: 100,
                                    initialNote: 'lunch'))),
                        child: const Text('open'))))));
        await t.tap(find.text('open'));
        await wait();
        final picker = find.byKey(const Key('recording-account'));
        await t.tap(picker);
        await wait();
        expect(find.text('Harbor Bank'), findsOneWidget);
        expect(find.text('HSBC CNY'), findsNothing);
        await t.tap(find.text('Harbor Bank'));
        await wait();
        for (final code in ['CNY', 'HKD', 'USD']) {
          expect(find.text('HSBC $code'), findsOneWidget);
        }
        await t.tap(find.byKey(const Key('wallet-back')));
        await wait();
        expect(find.text('Harbor Bank'), findsOneWidget);
        expect((await db.select(db.transactions).get()).length, 1);
        await t.tap(find.text('Harbor Bank'));
        await wait();
        scope.read(hideAmountsProvider.notifier).state = true;
        await wait();
        expect(find.textContaining('5000.00'), findsNothing);
        expect(find.textContaining('••••'), findsWidgets);
        t.view.physicalSize = const Size(951, 669);
        await wait();
        final code = kind == 'expense' ? 'HKD' : 'CNY';
        await t.tap(find.text('HSBC $code'));
        await wait();
        expect(find.textContaining('HSBC $code'), findsWidgets);
        scope.read(hideAmountsProvider.notifier).state = false;
        await wait();
        final save = find.byKey(const Key('recording-save'));
        await t.ensureVisible(save);
        if (scenario == 'unlinked') {
          await t.runAsync(() async => store.write(await store.read(), []));
        }
        await t.tap(save);
        await wait();
        final entries =
            (await t.runAsync(() => db.select(db.transactions).get()))!;
        if (scenario == 'unlinked') {
          expect(entries.length, 1);
          expect(await repo.getAccountBalance(3), 5000);
          expect(find.byKey(const Key('recording-save')), findsOneWidget);
          return;
        }
        expect(entries.length, 2);
        final row = entries.singleWhere((e) => e.id != tx);
        expect(row.accountId, kind == 'expense' ? 3 : 2);
        expect(row.currencyCode, code);
        expect(row.type, kind);
        expect(row.amount, 100);
        expect(row.nativeAmount, kind == 'expense' ? 92 : 100);
        expect(row.note, 'lunch');
        expect(await repo.getAccountBalance(1), 900);
        expect(
            await repo.getAccountBalance(2), kind == 'expense' ? 10000 : 10100);
        expect(
            await repo.getAccountBalance(3), kind == 'expense' ? 4900 : 5000);
        expect(t.takeException(), isNull);
      } finally {
        await t.pumpWidget(const SizedBox.shrink());
        await t.pump(const Duration(seconds: 5));
      }
    });
  }
  for (final kind in ['expense', 'income']) {
    testWidgets('HKD 选择 CNY 银行卡 $kind', (t) async {
      features.value = const Flags(currency: true, layout: true);
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(951, 669);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      final id = (await t.runAsync(() => repo.createAccount(
          ledgerId: 1,
          name: 'CNY Card',
          type: kind == 'expense' ? 'credit_card' : 'bank_card',
          currency: 'CNY',
          initialBalance: 1000,
          syncId: 'settlement-card')))!;
      final category =
          await t.runAsync(() => repo.createCategory(name: 'Test', kind: kind));
      Future<void> wait() async {
        for (var i = 0; i < 12; i++) {
          await t.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 15)));
          await t.pump(const Duration(milliseconds: 100));
        }
      }

      try {
        await t.pumpWidget(UncontrolledProviderScope(
            container: scope,
            child: MaterialApp(
                theme: beeTheme(brightness: Brightness.dark).copyWith(
                    textTheme:
                        ThemeData.dark().textTheme.apply(fontFamily: 'Roboto')),
                locale: const Locale('en'),
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: Builder(
                    builder: (c) => TextButton(
                        onPressed: () => Navigator.push(
                            c,
                            MaterialPageRoute(
                                builder: (_) => TransactionEditorPage(
                                    initialKind: kind,
                                    initialCategoryId: category,
                                    initialCurrencyCode:
                                        kind == 'expense' ? 'CNY' : 'HKD',
                                    initialAmount: 100,
                                    initialNote: 'lunch'))),
                        child: const Text('open'))))));
        await t.tap(find.text('open'));
        await wait();
        if (kind == 'expense') {
          await t.tap(find.text('CNY').first);
          await wait();
          final option = find.textContaining('(HKD)').first;
          await t.ensureVisible(option);
          await t.tap(option);
          await wait();
        }
        scope.read(hideAmountsProvider.notifier).state = true;
        await t.tap(find.byKey(const Key('recording-account')));
        await wait();
        expect(find.text('HSBC HKD'), findsOneWidget);
        expect(find.textContaining('5000.00'), findsNothing);
        expect(find.textContaining('1000.00'), findsNothing);
        expect(find.textContaining('••••'), findsWidgets);
        expect(find.text('HSBC CNY'), findsNothing);
        final choice = find.textContaining('CNY Card · CNY');
        expect(choice, findsOneWidget);
        await t.ensureVisible(choice);
        await t.tap(choice);
        await wait();
        expect(find.textContaining('HKD'), findsWidgets);
        final save = find.byKey(const Key('recording-save'));
        await t.ensureVisible(save);
        expect(find.textContaining('CNY 92.00'), findsNothing);
        await t.tap(save);
        await wait();
        expect(find.byKey(const Key('card-actual')), findsNothing);
        expect(await t.runAsync(() => repo.getAccountBalance(id)), 1000);
        scope.read(hideAmountsProvider.notifier).state = false;
        await wait();
        expect(find.textContaining('CNY 92.00'), findsOneWidget);
        await t.tap(save);
        await wait();
        final amount = find.byKey(const Key('card-actual'));
        expect(amount, findsOneWidget);
        expect(find.text('92.00'), findsOneWidget);
        if (kind == 'expense' && const bool.fromEnvironment('CARD_CAPTURE'))
          await expectLater(
              find.byType(AlertDialog), matchesGoldenFile('confirm.png'));
        await t.tap(find
            .descendant(
                of: find.byType(AlertDialog), matching: find.byType(TextButton))
            .first);
        await wait();
        expect((await t.runAsync(() => repo.getAccountBalance(id))), 1000);
        await t.tap(save);
        await wait();
        await t.enterText(amount, '91.75');
        for (final size in [const Size(390, 844), const Size(951, 669)]) {
          t.view.physicalSize = size;
          await wait();
          expect(find.text('91.75'), findsOneWidget);
          expect(find.text('HKD 100.00'), findsOneWidget);
        }
        final submit = t
            .widget<FilledButton>(find.byKey(const Key('card-confirm')))
            .onPressed!;
        submit();
        submit();
        await wait();
        final entries =
            (await t.runAsync(() => db.select(db.transactions).get()))!;
        expect(entries.length, 2);
        final row = entries.singleWhere((e) => e.accountId == id);
        expect(row.currencyCode, 'CNY');
        expect(row.amount, 91.75);
        expect(row.nativeAmount, 91.75);
        expect(row.type, kind);
        expect(row.note, contains('lunch'));
        expect(row.note, contains('HKD 100.00 → CNY 91.75'));
        expect(await t.runAsync(() => repo.getAccountBalance(id)),
            kind == 'expense' ? 908.25 : 1091.75);
        expect(await t.runAsync(() => repo.getAccountBalance(3)), 5000);
        expect(t.takeException(), isNull);
      } finally {
        await t.pumpWidget(const SizedBox.shrink());
        await t.pump(const Duration(seconds: 5));
      }
    });
  }
  testWidgets('真实锁屏模拟 Face ID 失败、折叠不重复请求、PIN 恢复未提交草稿', (t) async {
    const channel = MethodChannel('plugins.flutter.io/local_auth');
    var calls = 0;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'getAvailableBiometrics') return ['face'];
      if (call.method == 'isDeviceSupported') return true;
      if (call.method == 'authenticate') {
        calls++;
        return false;
      }
      return false;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await AppLockService.setPin('7416');
    await AppLockService.setBiometricEnabled(true);
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    await t.pumpWidget(UncontrolledProviderScope(
        container: scope,
        child: MaterialApp(
            theme: beeTheme(brightness: Brightness.light),
            locale: const Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => Consumer(
                builder: (_, ref, __) => PrivacyLayer(
                    locked: ref.watch(isAppLockedProvider),
                    obscured: ref.watch(showPrivacyScreenProvider),
                    lockScreen: const AppLockScreen(),
                    child: child!)),
            home: const Scaffold(body: TextField()))));
    await t.enterText(find.byType(TextField), '未提交');
    scope.read(isAppLockedProvider.notifier).state = true;
    await t.pumpAndSettle();
    for (final size in [const Size(951, 669), const Size(390, 844)]) {
      t.view.physicalSize = size;
      await t.pumpAndSettle();
      expect(find.text('未提交'), findsNothing);
      expect(find.byType(AppLockScreen), findsOneWidget);
      expect(calls, 1);
    }
    for (final digit in '7416'.split('')) {
      await t.tap(find.text(digit).first);
      await t.pump();
    }
    await t.pumpAndSettle();
    expect(find.text('未提交'), findsOneWidget);
    expect(scope.read(isAppLockedProvider), isFalse);
    expect(calls, 1);
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 4));
  });
  testWidgets('隐藏金额时交易详情不展示结算备注，恢复后原文未改', (t) async {
    const memo = 'lunch [HKD 100.00 → CNY 91.75 · 1 HKD = 0.917500000000 CNY]';
    await t.runAsync(() => db.customStatement(
        'UPDATE transactions SET note=? WHERE id=?', [memo, tx]));
    scope.read(hideAmountsProvider.notifier).state = true;
    await t.pumpWidget(UncontrolledProviderScope(
        container: scope,
        child: MaterialApp(
            theme: beeTheme(brightness: Brightness.light),
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: TransactionDetailPage(transactionId: tx, ledgerId: 1))));
    for (int i = 0; i < 12; i++) {
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 15)));
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.textContaining('lunch [••••]'), findsWidgets);
    expect(find.textContaining('91.75'), findsNothing);
    scope.read(hideAmountsProvider.notifier).state = false;
    await t.pump();
    expect(find.textContaining(memo), findsWidgets);
    expect((await t.runAsync(() => repo.getTransactionById(tx)))!.note, memo);
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(seconds: 4));
  });
  for (final view in ['entry', 'assets', 'search', 'settings']) {
    testWidgets('真实页面连续折叠 $view', (t) async {
      features.value = const Flags(layout: true, currency: true);
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(951, 669);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final metrics = ValueNotifier<List<double>>([]);
      addTearDown(metrics.dispose);
      final page = switch (view) {
        'entry' => const TransactionEditorPage(
            initialKind: 'expense',
            initialAmount: 128.5,
            initialNote: 'draft note',
            initialAccountId: 1,
            initialCurrencyCode: 'USD'),
        'assets' => const AccountsPage(),
        'search' => const SearchPage(),
        _ => const PlusSettings()
      };
      Future<void> frames() async {
        for (int i = 0; i < 8; i++) {
          await t.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 12)));
          await t.pump(const Duration(milliseconds: 100));
        }
      }

      try {
        await t.pumpWidget(UncontrolledProviderScope(
            container: scope,
            child: MaterialApp(
                theme: beeTheme(brightness: Brightness.dark),
                locale: const Locale('zh'),
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                builder: (c, child) => ValueListenableBuilder<List<double>>(
                    valueListenable: metrics,
                    builder: (c, data, _) =>
                        ProtectedViewport(metrics: data, child: child!)),
                home: page)));
        await frames();
        if (view == 'assets') {
          await t.ensureVisible(find.text('HSBC CNY').first);
          await frames();
          await t.tap(find.text('HSBC CNY').first);
          await frames();
        }
        if (view == 'search') {
          await t.enterText(find.byType(EditableText).first, 'HSBC');
          await frames();
        }
        for (final data in <List<double>>[
          [951, 669, 0, 80, 82, -2, 1, 881, 155, 937, 635],
          [951, 669, 0, 0, 0, -3, 470, 0, 480, 669],
          [951, 669, 0, 0, 0, -3, 0, 328, 951, 340],
          [951, 669, 0, 0, 0, -3, 460, 0, 460, 669],
          []
        ]) {
          metrics.value = data;
          await frames();
          expect(t.takeException(), isNull, reason: '$view $data');
          if (view == 'assets')
            expect(
                t
                    .widget<AccountDetailPage>(find.byType(AccountDetailPage))
                    .account
                    .id,
                2);
          if (view == 'entry')
            expect(
                t.widget<Text>(find.byKey(const Key('recording-amount'))).data,
                contains('128'));
          if (view == 'search') expect(find.text('HSBC'), findsOneWidget);
        }
        expect(
            (await t.runAsync(() => db.select(db.transactions).get()))!.length,
            1);
      } finally {
        await t.pumpWidget(const SizedBox.shrink());
        await t.pump(const Duration(seconds: 4));
      }
    });
  }
  testWidgets('双栏分类删除取消、确认和列表刷新', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(951, 1400);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final id = await repo.createCategory(name: '临时分类', kind: 'expense');
    Future<void> wait() async {
      for (var i = 0; i < 12; i++) {
        await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)));
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    await t.pumpWidget(UncontrolledProviderScope(
        container: scope,
        child: MaterialApp(
            theme: beeTheme(brightness: Brightness.light),
            locale: const Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const SettingsPane(CategoryManagePage()))));
    await wait();
    await t.tap(find.text('临时分类').first);
    await wait();
    final l = AppLocalizations.of(t.element(find.byType(CategoryEditPage)));
    for (final yes in [false, true]) {
      final remove = find.text(l.categoryDeleteTitle);
      await t.ensureVisible(remove);
      await wait();
      await t.tap(remove);
      await wait();
      await t.tap(find.text(yes ? l.commonDelete : l.commonCancel).last);
      await wait();
      expect(find.byType(BeeDialog), findsNothing);
      expect(
          find.byType(CategoryEditPage), yes ? findsNothing : findsOneWidget);
      expect(await repo.getCategoryById(id), yes ? isNull : isNotNull);
    }
    expect(find.text('临时分类'), findsNothing);
    expect(find.byType(CategoryManagePage), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await wait();
  });
  testWidgets('资产页整组创建与原生事务回滚、币种切换、开关恢复', (t) async {
    features.value = const Flags(currency: true, layout: true);
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(951, 669);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final dir = (await t
        .runAsync(() => Directory.systemTemp.createTemp('plus-bank-')))!;
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => dir.path);
    final key = GlobalKey();
    Future<void> wait() async {
      for (int i = 0; i < 14; i++) {
        await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 12)));
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    try {
      await t.pumpWidget(UncontrolledProviderScope(
          container: scope,
          child: MaterialApp(
              builder: (context, child) {
                final size = MediaQuery.sizeOf(context);
                return ProtectedViewport(
                    metrics: size.width == 457
                        ? const [
                            457,
                            678,
                            0,
                            80,
                            0,
                            377,
                            12,
                            457,
                            161,
                            -2,
                            1,
                            387,
                            190,
                            443,
                            650
                          ]
                        : const [],
                    child: child!);
              },
              theme: beeTheme(brightness: Brightness.dark).copyWith(
                  textTheme:
                      ThemeData.dark().textTheme.apply(fontFamily: 'Review')),
              locale: const Locale('zh'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: RepaintBoundary(
                  key: key, child: const AccountsPage(asTab: true)))));
      await wait();
      final l = AppLocalizations.of(t.element(find.byType(AccountsPage)));
      await t.tap(find.byTooltip(l.accountAddTooltip));
      await wait();
      await t.tap(find.byKey(const Key('link')));
      await wait();
      final nameField = find.byKey(const Key('group-name'));
      await t.enterText(nameField, 'a' * 101);
      await t.pump();
      expect(find.text('最多 100 个字符'), findsOneWidget);
      await t.enterText(nameField, '测试分组');
      await wait();
      await t.tap(find.byKey(const Key('link-test-USD')));
      await wait();
      FocusManager.instance.primaryFocus?.unfocus();
      await wait();
      for (final width in [390.0, 951.0]) {
        t.view.physicalSize = Size(width, width == 390 ? 844 : 669);
        await wait();
        expect(find.text('测试分组'), findsOneWidget);
        if (const bool.fromEnvironment('FORM_CAPTURE'))
          await expectLater(find.byType(GroupEditor),
              matchesGoldenFile('group-${width.toInt()}.png'));
      }
      await t.tap(find.byType(BackButton));
      await wait();
      expect(find.byType(GroupsPage), findsNothing);
      expect(find.text('测试分组'), findsNothing);
      await t.tap(find.byTooltip(l.accountAddTooltip));
      await wait();
      await t.tap(find.byKey(const Key('bank')));
      await wait();
      final groupPage =
          t.widget<GroupsPage>(find.byType(GroupsPage, skipOffstage: false));
      expect(groupPage.batch, isNotNull);
      final plan =
          BankPlan('rollback', {'CNY': '10', 'HKD': '20'}, 'CNY', 'HKD');
      await db.customStatement(
          "CREATE TRIGGER reject_hkd BEFORE INSERT ON accounts WHEN NEW.currency='HKD' BEGIN SELECT RAISE(ABORT,'injected'); END");
      await expectLater(groupPage.batch!(plan.rows), throwsA(anything));
      expect((await repo.getAllAccounts()).length, 3);
      await db.customStatement('DROP TRIGGER reject_hkd');
      expect(find.byType(BankWizard), findsOneWidget);
      for (final field in {
        'bank-name': '海湾银行',
        'opening-CNY': '10000',
        'opening-HKD': '5000'
      }.entries) {
        final f = find.byKey(ValueKey(field.key));
        await t.enterText(f, field.value);
        await t.pump();
      }
      expect(find.byType(BankWizard), findsOneWidget);
      expect(find.byType(BeeField), findsNWidgets(3));
      final save = find.byKey(const Key('bank-commit'));
      expect(t.widget<BeeButton>(save).label, l.commonSave);
      await t.tap(find.byKey(const Key('bank-add-code')));
      await wait();
      await t.tap(find.textContaining('(USD)').first);
      await wait();
      expect(find.byKey(const Key('opening-USD')), findsOneWidget);
      await t.tap(save);
      await wait();
      expect(find.byType(BeeDialog), findsNothing);
      await t.tap(find
          .descendant(
              of: find.byKey(const Key('opening-USD')),
              matching: find.byType(IconButton))
          .first);
      await wait();
      FocusManager.instance.primaryFocus?.unfocus();
      await wait();
      for (final width in [390.0, 951.0]) {
        t.view.physicalSize = Size(width, width == 390 ? 844 : 669);
        await wait();
        expect(find.text('10000'), findsOneWidget);
        expect(find.text('5000'), findsOneWidget);
        expect(save.hitTestable(), findsOneWidget);
        if (const bool.fromEnvironment('FORM_CAPTURE'))
          await expectLater(find.byType(BankWizard),
              matchesGoldenFile('form-${width.toInt()}.png'));
      }
      await t.tap(save);
      await wait();
      await t.tap(find.descendant(
          of: find.byType(BeeDialog), matching: find.text(l.commonCancel)));
      await wait();
      expect(find.text('海湾银行'), findsOneWidget);
      expect(find.text('10000'), findsOneWidget);
      expect((await repo.getAllAccounts()).length, 3);
      await t.tap(save);
      await wait();
      await t.tap(find.descendant(
          of: find.byType(BeeDialog), matching: find.byType(BeeButton)));
      await wait();
      for (int i = 0;
          i < 10 &&
              (File('${dir.path}/beecount-plus-v1.json.pending').existsSync() ||
                  !File('${dir.path}/beecount-plus-v1.json').existsSync());
          i++) {
        await wait();
      }
      expect(File('${dir.path}/beecount-plus-v1.json.pending').existsSync(),
          isFalse);
      final after = await repo.getAllAccounts();
      expect(after.length, 5);
      expect(after.where((a) => a.name.startsWith('海湾银行')).length, 2);
      await wait();
      expect(find.byType(GroupsPage), findsNothing);
      final bankRow = find.ancestor(
          of: find.text('海湾银行'), matching: find.byType(BeeCompactAccountRow));
      final bankGroup =
          find.ancestor(of: bankRow, matching: find.byType(BeeAssetTypeGroup));
      final hkd = find.descendant(
          of: find.byKey(const Key('bank-currencies')),
          matching: find.text('HKD'));
      Future<void> revealBank() async {
        final list = find
            .descendant(
                of: find.byType(AccountsPage), matching: find.byType(ListView))
            .first;
        for (var i = 0;
            i < 6 && bankRow.hitTestable().evaluate().isEmpty;
            i++) {
          await t.drag(list, const Offset(0, -210));
          await wait();
        }
        expect(bankRow, findsOneWidget);
      }

      await revealBank();
      expect(t.widget<BeeAssetTypeGroup>(bankGroup).count, 1);
      expect(t.widget<BeeCompactAccountRow>(bankRow).subtitle, 'CNY · HKD');
      expect(t.widget<BeeCompactAccountRow>(bankRow).amount, equals('¥14,600'));
      expect(find.textContaining('14,600'), findsWidgets);
      final totals = await repo.getNetWorthBreakdownByCurrency();
      expect(totals['CNY']!.netWorth, 20000);
      expect(totals['HKD']!.netWorth, 10000);
      expect(totals['USD']!.netWorth, 900);
      expect(hkd, findsOneWidget);
      await t.tap(hkd);
      await wait();
      expect(
          t
              .widget<AccountDetailPage>(find.byType(AccountDetailPage))
              .account
              .currency,
          'HKD');
      expect(
          t
              .widget<AccountDetailPage>(find.byType(AccountDetailPage))
              .account
              .name,
          '海湾银行 · HKD');
      t.view.physicalSize = const Size(390, 844);
      await wait();
      t.view.physicalSize = const Size(951, 669);
      await wait();
      expect(
          t
              .widget<AccountDetailPage>(find.byType(AccountDetailPage))
              .account
              .currency,
          'HKD');
      await repo.createAccount(
          ledgerId: 1,
          name: '日常储蓄卡',
          type: 'bank_card',
          currency: 'CNY',
          initialBalance: 0,
          syncId: 'test-single-card');
      await wait();
      t.view.physicalSize = const Size(457, 678);
      await wait();
      await revealBank();
      expect(t.widget<BeeAssetTypeGroup>(bankGroup).count, 2);
      expect(
          find.descendant(
              of: bankGroup, matching: find.byType(BeeCompactAccountRow)),
          findsNWidgets(2));
      final groupLabel = find.textContaining('银行卡  2');
      await t.ensureVisible(groupLabel);
      await wait();
      await t.tap(groupLabel);
      await wait();
      expect(bankRow, findsNothing);
      await t.tap(groupLabel);
      await wait();
      await t.ensureVisible(find.text('日常储蓄卡'));
      await wait();
      expect(
          t.getRect(bankRow).width,
          t
              .getRect(find.ancestor(
                  of: find.text('日常储蓄卡'),
                  matching: find.byType(BeeCompactAccountRow)))
              .width);
      if (const bool.fromEnvironment('BANK_CAPTURE'))
        await expectLater(find.byKey(key), matchesGoldenFile('fold-list.png'));
      await t.tap(bankRow);
      await wait();
      for (final size in [
        const Size(457, 678),
        const Size(320, 660),
        const Size(951, 669),
        const Size(457, 678)
      ]) {
        t.view.physicalSize = size;
        await wait();
        expect(find.byType(BackButton), findsOneWidget);
        expect(find.text('海湾银行'), findsOneWidget);
        expect(
            t
                .widget<AccountDetailPage>(find.byType(AccountDetailPage))
                .account
                .currency,
            'HKD');
        final list = t.getRect(find.byKey(const Key('account-detail-content')));
        expect(list.width, size.width == 457 ? 377 : size.width);
        expect(t.takeException(), isNull);
      }
      if (const bool.fromEnvironment('BANK_CAPTURE'))
        await expectLater(find.byType(AccountDetailPage),
            matchesGoldenFile('fold-detail.png'));
      await t.tap(find.byType(BackButton));
      await wait();
      expect(bankRow, findsOneWidget);
      t.view.physicalSize = const Size(951, 669);
      await wait();
      if (const bool.fromEnvironment('BANK_CAPTURE'))
        await expectLater(find.byKey(key), matchesGoldenFile('bank.png'));
      scope.read(hideAmountsProvider.notifier).state = true;
      await wait();
      expect(find.textContaining('14,600'), findsNothing);
      features.value = const Flags(layout: true);
      await wait();
      expect(hkd, findsNothing);
      features.value = const Flags(currency: true, layout: true);
      await wait();
      expect(hkd, findsOneWidget);
      expect((await t.runAsync(() => repo.getAllAccounts()))!.length, 6);
      expect((await t.runAsync(() => db.select(db.transactions).get()))!.length,
          1);
      await t.tap(find.byTooltip(l.accountAddTooltip));
      await wait();
      await t.tap(find.byKey(const Key('link')));
      await wait();
      await t.enterText(nameField, '关联测试');
      await wait();
      await t.tap(find.byKey(const Key('link-test-USD')));
      await wait();
      await t.tap(save);
      await wait();
      for (var i = 0; i < 10 && find.text('关联测试').evaluate().isEmpty; i++) {
        await wait();
      }
      final saved =
          unpack(File('${dir.path}/beecount-plus-v1.json').readAsStringSync());
      expect(saved.last.name, '关联测试');
      expect(saved.last.links, {'USD': 'test-USD'});
      expect(find.byType(GroupsPage), findsNothing);
      expect(find.text('关联测试'), findsWidgets);
      await t.tap(find.byTooltip('BeeCount Plus'));
      await wait();
      await t.tap(find.text('关联测试'));
      await wait();
      await t.tap(find.text('编辑分组'));
      await wait();
      await t.enterText(nameField, '改名测试');
      await wait();
      await t.tap(save);
      await wait();
      for (var i = 0; i < 10 && find.text('改名测试').evaluate().isEmpty; i++) {
        await wait();
      }
      final updated =
          unpack(File('${dir.path}/beecount-plus-v1.json').readAsStringSync());
      expect(updated.last.name, '改名测试');
      expect(updated.last.id, saved.last.id);
      expect(find.text('改名测试'), findsOneWidget);
      expect((await repo.getAllAccounts()).length, 6);
      expect((await db.select(db.transactions).get()).length, 1);
    } finally {
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump(const Duration(seconds: 4));
      await t.runAsync(() => dir.delete(recursive: true));
    }
  });
  final pages = <String, Widget Function()>{
    'home': () => const HomePage(),
    'search': () => const SearchPage(),
    'details': () => TransactionDetailPage(transactionId: tx, ledgerId: 1),
    'entry': () => TransactionEditorPage(
        initialKind: 'expense', initialDate: DateTime(2026, 12, 23, 12, 30)),
    'accounts': () => const AccountsPage(),
    'statistics': () => const AnalyticsPage(),
    'transfer': () => TransactionEditorPage(
        initialKind: 'transfer', initialDate: DateTime(2026, 12, 23, 12, 30)),
    'settings': () => const PlusSettings(),
    'calendar': () => const CalendarPage(),
    'exchange': () =>
        Exchange(group, {'USD': '7.2', 'HKD': '0.92', 'CNY': '1'}),
    'groups': () => const AccountsPage()
  };
  for (final e in pages.entries) {
    testWidgets(e.key, (t) async {
      features.value = const Flags(currency: true, layout: true);
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1024, 850);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final key = GlobalKey();
      final dir =
          await t.runAsync(() => Directory.systemTemp.createTemp('plus-test-'));
      if (e.key == 'groups') {
        const channel = MethodChannel('plugins.flutter.io/path_provider');
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async => dir!.path);
        await t.runAsync(() async =>
            GroupStore(File('${dir!.path}/beecount-plus-v1.json'))
                .write([], [group]));
      }
      try {
        await t.pumpWidget(UncontrolledProviderScope(
            container: scope,
            child: MaterialApp(
                theme: beeTheme(brightness: Brightness.light).copyWith(
                    textTheme: ThemeData.light()
                        .textTheme
                        .apply(fontFamily: 'Roboto')),
                locale: const Locale('en'),
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: RepaintBoundary(key: key, child: e.value()))));
        Future<void> wait() async {
          for (var i = 0; i < 15; i++) {
            await t.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 10)));
            await t.pump(const Duration(milliseconds: 100));
          }
        }

        await wait();
        if (e.key == 'groups') {
          await t.tap(find.byTooltip('BeeCount Plus'));
          await wait();
          await t.tap(find.textContaining('HSBC').first);
          await wait();
          expect(find.textContaining('21080.00'), findsWidgets);
        }
        expect(t.takeException(), isNull);
        if (const bool.fromEnvironment('PLUS_CAPTURE'))
          await expectLater(
              e.key == 'groups' ? find.byType(GroupsPage) : find.byKey(key),
              matchesGoldenFile('goldens/${e.key}.png'));
        if (e.key == 'accounts') {
          final detail = find.byType(AccountDetailPage);
          expect(detail, findsOneWidget);
          expect(t.widget<AccountDetailPage>(detail).account.id, 1);
          expect(t.getCenter(detail).dx, greaterThan(512));
          final next = find.text('HSBC CNY').first;
          await t.ensureVisible(next);
          await t.tap(next);
          await wait();
          expect(t.widget<AccountDetailPage>(detail).account.id, 2);
          await t.tap(find
              .descendant(of: detail, matching: find.byType(BackButton))
              .first);
          await wait();
          expect(t.widget<AccountDetailPage>(detail).account.id, 1);
        }
        if (e.key == 'exchange')
          await t.enterText(find.byType(TextFormField).first, '128.50');
        final isEditor = e.key == 'entry' || e.key == 'transfer';
        final amount = find.byKey(const ValueKey('recording-amount'));
        final note = find.byKey(const ValueKey('recording-note'));
        if (isEditor) {
          for (final digit in ['1', '2', '8']) {
            final button = find.byKey(ValueKey('recording-key-$digit'));
            await t.ensureVisible(button);
            await t.tap(button);
            await t.pump();
          }
          await t.ensureVisible(note);
          await t.enterText(note, 'draft note');
          FocusManager.instance.primaryFocus?.unfocus();
          await t.pumpAndSettle();
        }
        for (final size in [
          for (final w in [
            320,
            375,
            390,
            430,
            500,
            600,
            700,
            768,
            820,
            840,
            1024,
            1366,
            390
          ])
            Size(w.toDouble(), 850),
          const Size(844, 390),
          const Size(390, 844)
        ]) {
          t.view.physicalSize = size;
          await t.pump();
          await t.pump(const Duration(milliseconds: 300));
          expect(t.takeException(), isNull);
          if (isEditor) {
            expect(t.widget<Text>(amount).data, contains('128'));
            if (note.evaluate().isNotEmpty)
              expect(t.widget<TextField>(note).controller!.text, 'draft note');
          }
          if (e.key == 'exchange') expect(find.text('128.50'), findsOneWidget);
        }
        if (e.key == 'groups') {
          await t.ensureVisible(find.text('Record expense'));
          await t.tap(find.text('Record expense'));
          await wait();
          expect(find.byType(TransactionEditorPage), findsOneWidget);
          final editor = t.widget<TransactionEditorPage>(
              find.byType(TransactionEditorPage));
          expect(editor.initialAccountId, 1);
          expect(editor.initialCurrencyCode, 'USD');
        }
        if (isEditor) {
          expect(t.widget<Text>(amount).data, contains('128'));
          expect(t.widget<TextField>(note).controller!.text, 'draft note');
          expect(
              (await t.runAsync(() => db.select(db.transactions).get()))!
                  .length,
              1);
        }
      } finally {
        await t.pumpWidget(const SizedBox.shrink());
        await t.pump(const Duration(seconds: 5));
        if (dir != null) await t.runAsync(() => dir.delete(recursive: true));
      }
    });
  }
}
