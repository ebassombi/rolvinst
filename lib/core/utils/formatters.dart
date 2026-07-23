import 'package:intl/intl.dart';

class Fmt {
  static String m(num v) {
    try {
      return NumberFormat.currency(
        locale: 'fr_FR',
        symbol: 'FCFA',
        decimalDigits: 0,
      ).format(v);
    } catch (_) {
      return '${_formatInteger(v)} FCFA';
    }
  }

  static String d(DateTime v) {
    final year = v.year.toString().padLeft(4, '0');
    return '${_twoDigits(v.day)}/${_twoDigits(v.month)}/$year';
  }

  static String dt(DateTime v) =>
      '${d(v)} ${_twoDigits(v.hour)}:${_twoDigits(v.minute)}';

  static String _twoDigits(int value) => value.toString().padLeft(2, '0');

  static String _formatInteger(num value) {
    final negative = value < 0;
    final digits = value.abs().round().toString();
    final groups = <String>[];

    for (var end = digits.length; end > 0; end -= 3) {
      final start = end - 3 > 0 ? end - 3 : 0;
      groups.insert(0, digits.substring(start, end));
    }

    return '${negative ? '-' : ''}${groups.join(' ')}';
  }
}
