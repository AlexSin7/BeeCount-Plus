import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_core/plugin_core.dart';

void main() {
  for (var i = 0; i < 4; i++) {
    test('配置 $i', () {
      final flags = Flags.decode(i);
      expect(flags.currency, i.isOdd);
      expect(flags.layout, i >= 2);
      expect(flags.bits, i);
    });
  }
}
