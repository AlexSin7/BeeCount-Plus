import 'dart:io';
import 'package:beecount_adapter/beecount_adapter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_multi_currency/plugin_multi_currency.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('备份迁移后按稳定标识重连，拒绝错币、冲突及旧写入', () async {
    final dir = await Directory.systemTemp.createTemp('plus-fixture-');
    addTearDown(() => dir.delete(recursive: true));
    final a = GroupStore(File('${dir.path}/a')),
        b = GroupStore(File('${dir.path}/b'));
    final group =
        Group('g', 'HSBC', '🏦', 'USD', 'USD', false, {'USD': 'id-1'});
    await a.write([], [group]);
    await b.write([], unpack(pack(await a.read())));
    expect(pack(await b.read()), pack([group]));
    await expectLater(b.write([], []), throwsStateError);
    final item =
        (id: 'id-1', code: 'USD', label: 'new name', balance: BigInt.zero);
    expect(resolve([item], 'id-1', 'USD'), item);
    expect(() => resolve([item, item], 'id-1', 'USD'), throwsStateError);
    expect(() => resolve([item], 'id-1', 'JPY'), throwsStateError);
    expect(() => resolve([], 'id-1', 'USD'), throwsStateError);
    await b.write([group], []);
    expect((await b.read()), isEmpty);
    expect(
        unpack(await File('${b.file.path}.previous').readAsString())
            .single
            .name,
        'HSBC');
  });
  test('损坏副本恢复前核验身份，保留原文件', () async {
    final dir = await Directory.systemTemp.createTemp('plus-recover-');
    addTearDown(() => dir.delete(recursive: true));
    final store = GroupStore(File('${dir.path}/data'));
    final group = Group('g', 'HSBC', '', 'USD', 'USD', false, {'USD': 'a'});
    await store.write([], [group]);
    await store.write([group], []);
    await store.file.writeAsString('corrupt');
    await expectLater(store.recover([]), throwsStateError);
    expect(await store.file.readAsString(), 'corrupt');
    final result = await store
        .recover([(id: 'a', code: 'USD', label: 'HSBC', balance: BigInt.zero)]);
    expect(result.single.name, 'HSBC');
    expect(dir.listSync().where((f) => f.path.endsWith('.corrupt')).length, 1);
  });
  testWidgets('开关独立持久化，宽屏主从与收折返回', (t) async {
    SharedPreferences.setMockInitialValues({});
    await initializePlus();
    await t.pumpWidget(const MaterialApp(home: PlusSettings()));
    for (final i in [0, 1, 0, 1, 2, 0, 1, 0, 1, 2]) {
      await t.tap(find.byType(SwitchListTile).at(i));
      await t.pumpAndSettle();
      expect((await SharedPreferences.getInstance()).getInt('plus.flags'),
          features.value.bits);
    }
    expect(features.value.bits, 0);
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.binding.setSurfaceSize(const Size(1024, 800));
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: MasterDetail(
                enabled: true,
                empty: const Text('empty'),
                child: Builder(
                    builder: (c) => TextButton(
                        onPressed: () =>
                            DetailScope.of(c)!(42, const TextField()),
                        child: const Text('choose')))))));
    await t.tap(find.text('choose'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'draft');
    for (final w in [390, 900, 375, 850]) {
      await t.binding.setSurfaceSize(Size(w.toDouble(), 800));
      await t.pump();
      expect(find.text('draft'), findsOneWidget);
      expect(t.takeException(), isNull);
    }
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('empty'), findsOneWidget);
  });
}
