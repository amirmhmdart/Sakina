import 'package:flutter_test/flutter_test.dart';
import 'package:sakina/data/numbers.dart';

void main() {
  test('reads Western, Arabic-Indic and Persian digits', () {
    expect(parseInt('37'), 37);
    expect(parseInt('٣٧'), 37);
    expect(parseInt('۳۷'), 37);
    expect(parseInt(' ٤٩ '), 49);
  });

  test('reads Arabic decimal and thousands separators', () {
    expect(parseNum('١٢٬٥٠٠٫٧٥'), 12500.75);
    expect(parseNum('12,500.75'), 12500.75);
    expect(parseNum('٣٠٫٠٤٤٤'), 30.0444);
    expect(parseNum('-٣١٫٢'), -31.2);
  });

  test('still rejects what is not a number', () {
    expect(parseNum(''), isNull);
    expect(parseNum('abc'), isNull);
    expect(parseInt('٣٫٥'), isNull);
  });
}
