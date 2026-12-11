/// Default ISO currency code used when recording expenses.
const String defaultCurrencyCode = 'THB';

/// Formats [amountMinor] (satang) as Thai Baht (`฿`) with thousands separators.
///
/// Omits `.00` for whole-baht amounts (`45000` -> `'฿450'`,
/// `125050` -> `'฿1,250.50'`). Set [showCode] to append `' THB'`.
String formatThb(int amountMinor, {bool showCode = false}) {
  final isNegative = amountMinor < 0;
  final absMinor = amountMinor.abs();
  final whole = absMinor ~/ 100;
  final cents = absMinor % 100;

  final wholeStr = _withCommas(whole);
  final formatted = cents == 0
      ? wholeStr
      : '$wholeStr.${cents.toString().padLeft(2, '0')}';

  final prefix = isNegative ? '-฿' : '฿';
  return showCode ? '$prefix$formatted THB' : '$prefix$formatted';
}

String _withCommas(int value) {
  final str = value.toString();
  if (str.length <= 3) return str;
  final buf = StringBuffer();
  for (var i = 0; i < str.length; i++) {
    final remaining = str.length - i;
    if (i > 0 && remaining % 3 == 0) {
      buf.write(',');
    }
    buf.write(str[i]);
  }
  return buf.toString();
}
