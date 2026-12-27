import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/core/logistics/document_checks.dart';
import 'package:trippy/core/logistics/trip_countries.dart';
import 'package:trippy/models/models.dart';

void main() {
  final vietnam = CountryVisit('VN',
      [(from: DateTime(2027, 11, 14), until: DateTime(2027, 11, 20))]);
  final thailand = CountryVisit(
      'TH', [(from: DateTime(2027, 11, 6), until: DateTime(2027, 11, 9))]);
  var ids = 0;

  TravelDocument doc(
    TravelDocumentKind kind, {
    String title = '',
    List<String> countries = const [],
    bool everywhere = false,
    String? nationality,
    DateTime? until,
    bool file = true,
    String traveler = 'maya',
  }) =>
      TravelDocument(
        id: 'd${ids++}',
        tripId: 't1',
        kind: kind,
        title: title,
        travelerId: traveler,
        countries: countries,
        isForWholeTrip: everywhere,
        nationality: nationality,
        validUntil: until,
        fileType: file ? 'application/pdf' : null,
        updatedAt: DateTime(2027),
      );
  TravelDocument us({DateTime? until, bool file = true, List<String>? of}) =>
      doc(TravelDocumentKind.passport,
          nationality: 'US',
          until: until ?? DateTime(2033, 8, 14),
          everywhere: of == null,
          countries: of ?? const [],
          file: file);
  TravelDocument visa({DateTime? until, bool file = true}) =>
      doc(TravelDocumentKind.visa,
          countries: ['VN'], until: until, file: file);

  Map<String, DocumentStatus> check(List<TravelDocument> documents,
          {EntryRule? rule, CountryVisit? visit}) =>
      {
        for (final c
            in checkCountry(visit ?? vietnam, 'maya', documents, rule).checks)
          c.title: c.status,
      };
  EntryRule rule({
    Map<String, bool> visa = const {'US': true},
    Map<String, bool> person = const {},
    int? months,
    List<String>? others,
  }) =>
      EntryRule(
          country: 'VN',
          visa: visa,
          visaOfTraveler: person,
          validMonths: months,
          otherDocuments: others);

  test('without anything, the passport is missing and the visa is not set', () {
    expect(check([]), {
      'Passport': DocumentStatus.missing,
      'Visa': DocumentStatus.notSet,
    });
    expect(checkCountry(vietnam, 'maya', const [], null).open, 2);
  });

  test('a visa follows the nationality of the passport used there', () {
    expect(check([us()], rule: rule())['Visa'], DocumentStatus.missing);
    expect(check([us()], rule: rule(visa: {'US': false}))['Visa'],
        DocumentStatus.notNeeded);
    expect(check([us()], rule: rule(visa: {'CA': true}))['Visa'],
        DocumentStatus.notSet);
    expect(
        check([us()], rule: rule(person: {'maya': false}))['Visa'],
        DocumentStatus.notNeeded,
        reason: 'one person goes first');
  });

  test('two passports are used in their own countries', () {
    final pt = doc(TravelDocumentKind.passport,
        nationality: 'PT', until: DateTime(2031), countries: ['TH']);
    final documents = [us(), pt];
    expect(passportFor('TH', 'maya', documents), pt);
    expect(passportFor('VN', 'maya', documents)!.nationality, 'US');
    expect(passportFor('VN', 'leo', documents), isNull);
  });

  test('the country of the passport asks for no visa', () {
    final home = CountryVisit(
        'US', [(from: DateTime(2027, 11), until: DateTime(2027, 11, 3))]);
    expect(check([us()], visit: home)['Visa'], DocumentStatus.notNeeded);
  });

  test('a passport must be valid some months after leaving', () {
    final ends = us(until: DateTime(2028, 3, 2));
    expect(check([ends])['US passport'], DocumentStatus.there);
    final found =
        checkCountry(vietnam, 'maya', [ends], rule(months: 6)).checks.first;
    expect(found.status, DocumentStatus.endsTooSoon);
    expect(found.neededUntil, DateTime(2028, 5, 20));
    expect(found.detail, 'Needs to be valid until May 20, 2028');
    expect(
        check([us(until: DateTime(2028, 5, 20))], rule: rule(months: 6))
            .values
            .first,
        DocumentStatus.there,
        reason: 'the last day is enough');
  });

  test('without a file or an end date, it is not complete', () {
    expect(check([us(file: false)]).values.first, DocumentStatus.noFile);
    final noDate = doc(TravelDocumentKind.passport,
        nationality: 'US', everywhere: true);
    expect(check([noDate]).values.first, DocumentStatus.noDate);
    expect(check([us(), visa(file: false)], rule: rule())['Visa'],
        DocumentStatus.noFile);
  });

  test('of several visas the best counts', () {
    final old = visa(until: DateTime(2027, 11, 15));
    expect(check([us(), old], rule: rule())['Visa'],
        DocumentStatus.endsTooSoon);
    expect(check([us(), old, visa()], rule: rule())['Visa'],
        DocumentStatus.there);
    final all = checkCountry(vietnam, 'maya', [us(), old, visa()], rule());
    expect(all.extra, isEmpty);
  });

  test('a visa that is there although not needed still shows', () {
    final found =
        checkCountry(vietnam, 'maya', [us(), visa()], rule(visa: {'US': false}));
    expect(found.open, 0);
    expect(found.extra, hasLength(1));
  });

  test('other documents by name; an ETA does for an entry form', () {
    final needs = rule(visa: {'US': false}, others: ['Entry form', 'Insurance']);
    expect(check([us()], rule: needs), {
      'US passport': DocumentStatus.there,
      'Visa': DocumentStatus.notNeeded,
      'Entry form': DocumentStatus.missing,
      'Insurance': DocumentStatus.missing,
    });
    final documents = [
      us(),
      doc(TravelDocumentKind.entryForm, title: 'ETA', countries: ['VN']),
      doc(TravelDocumentKind.insurance, everywhere: true),
    ];
    expect(checkCountry(vietnam, 'maya', documents, needs).open, 0);
    expect(
        check([
          us(),
          doc(TravelDocumentKind.entryForm,
              title: 'Entry form', countries: ['VN']),
        ], rule: rule(others: ['ETA']))['ETA'],
        DocumentStatus.missing,
        reason: 'an ETA was asked for by name');
  });

  test('only documents of that traveler and country count', () {
    final found = checkCountries(
        [thailand, vietnam],
        'maya',
        [
          us(of: ['VN']),
          visa(),
          doc(TravelDocumentKind.visa, countries: ['TH'], traveler: 'leo'),
        ],
        {'VN': rule(), 'TH': rule()});
    expect(found[0].passport, isNull);
    expect(found[1].open, 0);
  });

  test('a trip\'s rule goes before that of its group', () {
    final merged = mergeRules(
      {'VN': rule(visa: {'US': false}, person: {'leo': true})},
      {
        'VN': rule(visa: {'US': true, 'CA': true}, months: 6, others: ['ETA']),
        'TH': rule(),
      },
    );
    expect(merged['VN']!.visa, {'US': false, 'CA': true});
    expect(merged['VN']!.validMonths, 6);
    expect(merged['VN']!.otherDocuments, ['ETA']);
    expect(merged['VN']!.visaOfTraveler, {'leo': true});
    expect(merged.keys, containsAll(['VN', 'TH']));
  });

  test('months are counted to the last day of a shorter month', () {
    expect(addMonths(DateTime(2027, 8, 31), 6), DateTime(2028, 2, 29));
    expect(addMonths(DateTime(2027, 11, 20), 0), DateTime(2027, 11, 20));
  });
}
