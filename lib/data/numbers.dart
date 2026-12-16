/// Numbers typed by the owner. Many Arabic keyboards type ٠١٢٣٤٥٦٧٨٩ (and Persian ones ۰۱۲۳۴۵۶۷۸۹) even in
/// number fields, with ٫ as the decimal point and ٬ between thousands. Dart's parsers only read 0–9,
/// so these turn the text into plain digits first.
String westernDigits(String s) {
  final b = StringBuffer();
  for (final r in s.runes) {
    if (r >= 0x0660 && r <= 0x0669) {
      b.writeCharCode(0x30 + r - 0x0660); // Arabic-Indic
    } else if (r >= 0x06F0 && r <= 0x06F9) {
      b.writeCharCode(0x30 + r - 0x06F0); // Persian
    } else if (r == 0x066B) {
      b.write('.'); // ٫ Arabic decimal separator
    } else if (r == 0x066C || r == 0x060C || r == 0x2C) {
      // ٬ thousands separator, ، Arabic comma and , are dropped
    } else {
      b.writeCharCode(r);
    }
  }
  return b.toString().trim();
}

/// A typed amount or coordinate, or null when it isn't a number.
double? parseNum(String s) => double.tryParse(westernDigits(s));

/// A typed whole number, or null when it isn't one.
int? parseInt(String s) => int.tryParse(westernDigits(s));
