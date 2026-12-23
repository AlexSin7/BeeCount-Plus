import 'package:flutter_test/flutter_test.dart';
import 'package:beecount_adapter/beecount_adapter.dart';

void main() {
  test('官方浮点边界', () {
    expect(nativeMinor('USD', 0.1 + 0.2), BigInt.from(30));
    expect(nativeMinor('JPY', -1.5), BigInt.from(-2));
    expect(() => nativeMinor('USD', double.nan), throwsFormatException);
  });
}
