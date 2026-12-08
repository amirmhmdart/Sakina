import 'package:flutter_test/flutter_test.dart';
import 'package:sakina/screens/tajweed_reader.dart';

void main() {
  test('Quran Foundation nested rule text inherits its enclosing color', () {
    final spans = tajweedRuns(
      '<rule class=ham_wasl>ٱ</rule><rule class=laam_shamsiyah>ل</rule>صِّر'
      '<rule class=madda_normal><rule class=custom-alef-maksora>ٰ</rule></rule>طَ',
    );
    expect(spans.map((span) => span.$1).join(), 'ٱلصِّرٰطَ');
    expect(spans, contains(('ٰ', 'madda_normal')));
  });

  test('verse number is separate and unknown markup fails closed', () {
    expect(
      tajweedRuns(
        '<tajweed class=ghunnah>إِنَّ</tajweed><span class=end>١</span>',
      ),
      [('إِنَّ', 'ghunnah')],
    );
    expect(() => tajweedRuns('<script>text</script>'), throwsFormatException);
  });
}
