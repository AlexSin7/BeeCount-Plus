import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_adaptive_layout/plugin_adaptive_layout.dart';

void main() {
  testWidgets('窗口变化保持输入和路由', (t) async {
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: AdaptivePair(
                enabled: true,
                primary: const TextField(),
                secondary: const Text('detail')))));
    await t.enterText(find.byType(TextField), '128.50');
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
      390,
      840,
      375
    ]) {
      for (final h in [390.0, 850.0]) {
        await t.binding.setSurfaceSize(Size(width.toDouble(), h));
        await t.pump();
        expect(find.text('128.50'), findsOneWidget);
        expect(t.takeException(), isNull);
        expect(
            t.getTopLeft(find.text('detail')).dx > 0, width >= 600 && h >= 360);
      }
    }
  });
}
