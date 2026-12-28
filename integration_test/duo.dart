import 'package:beecount/pages/settings/smart_billing_page.dart';
import 'package:beecount/pages/settings/shortcuts_guide_page.dart';
import 'package:beecount/pages/settings/automation_page.dart';
import 'package:beecount/pages/settings/data_management_page.dart';
import 'dart:io';
import 'package:beecount/pages/main/mine_page.dart';
import 'package:beecount/pages/shared/navigation/ledger_tab_bar.dart';
import 'package:beecount/providers/github_star_provider.dart';
import 'package:beecount/pages/main/mine/bindings/mine_cloud.dart';
import 'package:beecount/providers.dart';
import 'package:beecount/l10n/app_localizations.dart';
import 'package:beecount_adapter/beecount_adapter.dart';
import 'package:beecount_ui/beecount_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void duoTests(ProviderContainer Function() getScope) {
  testWidgets('我的页面避开侧边状态栏和浮动导航，横竖切换后仍可滚到末项', (t) async {
    final scope = getScope();
    features.value = const Flags(layout: true);
    final file = File('/System/Library/Fonts/Supplemental/Arial Unicode.ttf');
    if (file.existsSync()) {
      final loader = FontLoader('Review');
      loader
          .addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
      await loader.load();
    }
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    final theme = beeTheme(brightness: Brightness.dark);
    int? tapped;
    var adds = 0;
    var holds = 0;
    final child = ProviderScope(
        parent: scope,
        overrides: [
          githubStarCountProvider.overrideWith((ref) async => 2500),
          mineCloudUserProvider.overrideWith((ref) async => null),
          beecountCloudServerVersionProvider.overrideWith((ref) async => null)
        ],
        child: Builder(
            builder: (c) => TabShell(
                adaptive: features.value.layout,
                body: const MinePage(),
                navigation: (vertical) => LedgerTabBar(
                    vertical: vertical,
                    onTabTap: (v) => tapped = v,
                    onCenterTap: () => adds++,
                    onCenterLongPressStart: (_) => holds++,
                    currentIndex: 3,
                    primaryColor: Colors.amber,
                    isDark: true,
                    bottomPadding: 34,
                    l10n: AppLocalizations.of(c)))));
    try {
      for (final width in [457, 951, 457, 390]) {
        final side = width != 390;
        final size = Size(width.toDouble(), width == 457 ? 678 : 669);
        t.view.physicalSize = size;
        final reserved = side
            ? Rect.fromLTRB(size.width - 76, 20, size.width, 175)
            : Rect.zero;
        await t.pumpWidget(UncontrolledProviderScope(
            container: scope,
            child: MaterialApp(
                theme: theme.copyWith(
                    textTheme: theme.textTheme.apply(fontFamily: 'Review')),
                locale: const Locale('zh'),
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: RepaintBoundary(
                    key: const Key('duo'),
                    child: ProtectedViewport(metrics: [
                      size.width,
                      size.height,
                      0,
                      0,
                      width == 951 ? 82 : 0,
                      reserved.left,
                      reserved.top,
                      reserved.right,
                      reserved.bottom,
                      if (side) ...[
                        -2,
                        1,
                        size.width - 70,
                        180,
                        size.width - 14,
                        size.height - 34
                      ]
                    ], child: child)))));
        await t.pumpAndSettle();
        final nav = t.getRect(find.byType(LedgerTabBar));
        final list = find
            .descendant(
                of: find.byType(MinePage), matching: find.byType(ListView))
            .first;
        expect(t.getRect(list).overlaps(nav), isFalse);
        expect(
            t.widget<LedgerTabBar>(find.byType(LedgerTabBar)).vertical, side);
        if (side) {
          expect(nav.left, greaterThanOrEqualTo(t.getRect(list).right));
          expect(nav.top, greaterThan(reserved.bottom));
          expect(nav.width, 56);
        }
        expect(t.getRect(list).overlaps(reserved), isFalse);
        final l = AppLocalizations.of(t.element(find.byType(MinePage)));
        final settings = find.byTooltip(l.commonSettings).first;
        expect(t.getRect(settings).overlaps(reserved), isFalse);
        expect(settings.hitTestable(), findsOneWidget);
        expect(find.byType(PlusSettings),
            width == 951 ? findsOneWidget : findsNothing);
        if (width == 951) expect(t.getCenter(settings).dy, lessThan(65));
        final labels = [
          l.tabHome,
          l.tabInsights,
          l.tabRecord,
          l.tabAssets,
          l.tabMine
        ];
        for (final i in [0, 1, 3, 4]) {
          final button = find.descendant(
              of: find.byType(LedgerTabBar), matching: find.text(labels[i]));
          await t.tap(button);
          expect(tapped, i < 2 ? i : i - 1);
        }
        final add = find.descendant(
            of: find.byType(LedgerTabBar), matching: find.text(l.tabRecord));
        final previous = adds;
        await t.tap(add);
        await t.longPress(add);
        await t.pumpAndSettle();
        expect(adds, previous + 1);
        expect(holds, adds);
        if (const bool.fromEnvironment('DUO_CAPTURE'))
          await expectLater(find.byKey(const Key('duo')),
              matchesGoldenFile('duo-$width.png'));
        if (width == 951) {
          for (final (title, kind) in [
            (l.smartBilling, SmartBillingPage),
            (l.dataManagement, DataManagementPage),
            (l.automation, AutomationPage)
          ]) {
            await t.tap(find.text(title));
            await t.pumpAndSettle();
            expect(t.getTopLeft(find.byType(kind)).dx,
                greaterThan(t.getCenter(list).dx));
            expect(find.descendant(of:list,matching:find.text(l.smartBilling)).hitTestable(), findsOneWidget);
            if (kind == SmartBillingPage) {
              if (const bool.fromEnvironment('DUO_CAPTURE'))
                await expectLater(find.byKey(const Key('duo')),
                    matchesGoldenFile('smart.png'));
              await t.tap(find.text(l.shortcutsGuide).first);
              await t.pumpAndSettle();
              expect(t.getTopLeft(find.byType(ShortcutsGuidePage)).dx,
                  greaterThan(t.getCenter(list).dx));
              await t.tap(find.byType(BackButton).last);
              await t.pumpAndSettle();
              expect(find.byType(SmartBillingPage), findsOneWidget);
            }
            await t.tap(find.byType(BackButton).last);
            await t.pumpAndSettle();
            expect(find.byType(PlusSettings), findsOneWidget);
          }
        }
        await t.drag(list, const Offset(0, -1500));
        await t.pumpAndSettle();
        expect(find.text(l.mineShareApp).hitTestable(), findsOneWidget);
        expect(t.getRect(find.text(l.mineShareApp)).overlaps(nav), isFalse);
        await t.drag(list, const Offset(0, 1500));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      }
    } finally {
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump(const Duration(seconds: 4));
    }
  });
}
