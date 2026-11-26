import 'package:intl/intl.dart';

class AppFormatters {
  static final NumberFormat _rupiahFormat = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  static final NumberFormat _numberFormat =
      NumberFormat.decimalPattern('id_ID');

  static String rupiah(num amount) => _rupiahFormat.format(amount);

  static String number(num value) => _numberFormat.format(value);
}
