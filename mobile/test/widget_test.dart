import 'package:flutter_test/flutter_test.dart';

import 'package:norma_mobile/core/dates.dart';
import 'package:norma_mobile/core/models.dart';

void main() {
  test('приёмы пищи подписаны по-русски', () {
    expect(mealTitle('Breakfast'), 'Завтрак');
    expect(mealTitle('MorningSnack'), 'Утренний перекус');
    expect(mealTitle('EveningSnack'), 'Вечерний перекус');
  });

  test('единицы и проценты форматируются', () {
    expect(unitRu('Milliliter'), 'мл');
    expect(unitRu('Gram'), 'г');
    expect(number0(1234).replaceAll('\u00A0', ' '), '1 234');
  });
}
