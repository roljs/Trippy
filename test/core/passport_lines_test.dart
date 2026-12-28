import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/core/utils/countries.dart';
import 'package:trippy/core/utils/passport_lines.dart';

// The specimen of ICAO 9303, part 4, whose country does not exist
const _first = 'P<UTOERIKSSON<<ANNA<MARIA<<<<<<<<<<<<<<<<<<<';
const _second = 'L898902C36UTO7408122F1204159ZE184226B<<<<<10';

/// The same, for a country that exists: it has no check digit
String _of(String country, String line, int at) =>
    line.replaceRange(at, at + 3, country);
final _usFirst = _of('USA', _first, 2);
final _usSecond = _of('USA', _second, 10);

void main() {
  final now = DateTime(2027, 3, 1);
  PassportLines? read(List<String> lines) => readPassportLines(lines, now: now);

  test('the specimen of the standard', () {
    final found = read(['UTOPIA', 'PASSPORT', _first, _second])!;
    expect(found.fullName, 'Anna Maria Eriksson');
    expect(found.number, 'L898902C3');
    expect(found.birthDate, DateTime(1974, 8, 12));
    expect(found.validUntil, DateTime(2012, 4, 15));
    expect(found.nationality, isNull);
    expect(found.issuingCountry, isNull);
  });

  test('countries, also those with codes of their own', () {
    final found = read([_usFirst, _usSecond])!;
    expect((found.nationality, found.issuingCountry), ('US', 'US'));
    expect(read([_of('D<<', _first, 2), _of('GBN', _second, 10)])!.issuingCountry,
        'DE');
    expect(read([_first, _of('GBN', _second, 10)])!.nationality, 'GB');
    expect(read([_first, _of('RKS', _second, 10)])!.nationality, 'XK');
  });

  test('as recognition returns them: spaces, signs, wrong order and counts',
      () {
    for (final lines in [
      [_usSecond, _usFirst],
      ['P<USAERIKSSON<<ANNA<MARIA<<< <<<<< <<<<<<', _usSecond],
      ['P<USAERIKSSON\u00ABANNA<MARIA\u00AB\u00AB\u00AB\u00AB\u00AB', _usSecond],
      [_usFirst, _usSecond.replaceAll('<<<<<', '<<<')],
      [_usFirst, _usSecond.replaceAll('<<<<<', '<<<<<<<')],
      // Letters for digits
      [_usFirst, _usSecond.replaceRange(13, 19, '74O8I2')],
      [_usFirst.toLowerCase(), _usSecond.toLowerCase()],
    ]) {
      final found = read(lines);
      expect(found?.number, 'L898902C3', reason: '$lines');
      expect(found?.fullName, 'Anna Maria Eriksson', reason: '$lines');
      expect(found?.birthDate, DateTime(1974, 8, 12));
    }
  });

  test('nothing if any character with a check digit is wrong', () {
    for (var i = 0; i < 44; i++) {
      // Nationality and sex have none
      if (i >= 10 && i < 13 || i == 20) continue;
      final wrong = _usSecond.replaceRange(i, i + 1, _usSecond[i] == '7' ? '3' : '7');
      expect(read([_usFirst, wrong]), isNull, reason: 'at $i: $wrong');
    }
    expect(read([_usFirst]), isNull);
    expect(read([_usSecond]), isNull);
    expect(read([]), isNull);
    expect(read(['A letter from the embassy', '1234567890' * 4]), isNull);
  });

  test('without a personal number, and born in this century', () {
    // From ICAO's rules: check digits 7, 3, 1
    String check(String text) {
      var sum = 0;
      for (var i = 0; i < text.length; i++) {
        final c = text.codeUnitAt(i);
        sum += (c < 58 && c > 47 ? c - 48 : c > 64 ? c - 55 : 0) * [7, 3, 1][i % 3];
      }
      return '${sum % 10}';
    }

    const number = 'AB12345<<', birth = '150228', until = '300131';
    final fields = '$number${check(number)}$birth${check(birth)}$until${check(until)}';
    final personal = '<' * 14;
    final line = '$number${check(number)}FRA$birth${check(birth)}M$until${check(until)}'
        '$personal<${check('$fields$personal<')}';
    expect(line.length, 44);
    final found = read(['P<FRAMARTIN<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<', line])!;
    expect(found.fullName, 'Martin');
    expect(found.number, 'AB12345');
    expect(found.birthDate, DateTime(2015, 2, 28));
    expect(found.nationality, 'FR');
  });

  test('every country can be read', () {
    final missing = [
      for (final c in Country.all)
        if (!_codesRead.contains(c.code)) c.code,
    ];
    expect(missing, isEmpty);
  });
}

/// Every three letters, as a passport would have them
final Set<String> _codesRead = () {
  final found = <String>{};
  const letters = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
  for (final a in letters.split('')) {
    for (final b in letters.split('')) {
      for (final c in letters.split('')) {
        final code = countryOfPassport('$a$b$c');
        if (code != null) found.add(code);
      }
    }
  }
  return found;
}();
