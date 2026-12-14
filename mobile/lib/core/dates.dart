import 'package:intl/intl.dart';

String todayIso() => isoDate(DateTime.now());

String isoDate(DateTime date) => DateFormat('yyyy-MM-dd').format(date);

DateTime parseIsoDate(String iso) => DateTime.tryParse(iso) ?? DateTime.now();

String prettyDate(String iso) =>
    DateFormat('d MMMM yyyy', 'ru_RU').format(parseIsoDate(iso));

String shortDate(String iso) =>
    DateFormat('d MMM', 'ru_RU').format(parseIsoDate(iso));

String weekdayShort(String iso) {
  final date = parseIsoDate(iso);
  const names = ['пн', 'вт', 'ср', 'чт', 'пт', 'сб', 'вс'];
  return names[date.weekday - 1];
}

String greetingFor(DateTime now) {
  final hour = now.hour;
  if (hour >= 23 || hour < 5) return 'Доброй ночи';
  if (hour < 12) return 'Доброе утро';
  if (hour < 18) return 'Добрый день';
  return 'Добрый вечер';
}

String number0(num value) => NumberFormat('#,##0', 'ru_RU').format(value);

String number1(num value) => NumberFormat('#,##0.#', 'ru_RU').format(value);

String unitRu(String unit) => unit == 'Milliliter' ? 'мл' : 'г';
