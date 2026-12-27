import 'package:flutter_test/flutter_test.dart';
import 'package:school_result_manager/core/l10n/app_strings.dart';

void main() {
  test('converts English and Bengali digits accurately', () {
    expect(BengaliUtils.toBengaliDigits('0123456789'), '০১২৩৪৫৬৭৮৯');
    expect(BengaliUtils.toEnglishDigits('০১২৩৪৫৬৭৮৯'), '0123456789');
  });

  test('parses flexible numeric input in both scripts', () {
    expect(BengaliUtils.parseFlexibleDouble('৭৫.৫'), 75.5);
    expect(BengaliUtils.parseFlexibleDouble(' 18 '), 18.0);
    expect(BengaliUtils.parseFlexibleInt('১২'), 12);
    expect(BengaliUtils.parseFlexibleDouble(''), isNull);
  });

  test('formats ordinals in Bengali and English', () {
    expect(BengaliUtils.formatOrdinal(1, true), '১ম');
    expect(BengaliUtils.formatOrdinal(2, true), '২য়');
    expect(BengaliUtils.formatOrdinal(3, true), '৩য়');
    expect(BengaliUtils.formatOrdinal(1, false), '1st');
    expect(BengaliUtils.formatOrdinal(2, false), '2nd');
    expect(BengaliUtils.formatOrdinal(3, false), '3rd');
    expect(BengaliUtils.formatOrdinal(11, false), '11th');
  });
}
