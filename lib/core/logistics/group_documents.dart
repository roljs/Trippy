import '../../models/models.dart';
import '../utils/plan_text.dart';
import 'document_checks.dart';
import 'group_logistics.dart';
import 'trip_countries.dart';

/// Travel documents and bookings of everybody in a group. The app and the MCP
/// server use it, so nothing here may need Flutter.

/// One traveler with the countries of their own trip
class TravelerDocuments {
  final PartyPlans party;
  final DocumentTraveler traveler;
  final List<CountryDocuments> countries;
  final List<TravelDocument> documents;
  const TravelerDocuments(
      {required this.party,
      required this.traveler,
      required this.countries,
      required this.documents});

  /// `Kim`, also in a trip whose traveler has no name of their own
  String get name => party.name.isNotEmpty && traveler.name.startsWith('Traveler ')
      ? party.name
      : traveler.name;

  /// Null if their trip does not go there
  CountryDocuments? inCountry(String code) =>
      countries.where((c) => c.visit.code == code).firstOrNull;

  /// What is missing, such as `Visa for Vietnam`
  List<({String country, DocumentCheck check})> get open => [
        for (final c in countries)
          for (final check in c.checks)
            if (check.isOpen) (country: c.visit.code, check: check),
      ];
}

/// The countries of all [travelers] by first day, each with the days that
/// anybody is there
List<CountryVisit> visitsOfAll(Iterable<TravelerDocuments> travelers) {
  final days = <String, Set<DateTime>>{};
  for (final t in travelers) {
    for (final c in t.countries) {
      for (final p in c.visit.periods) {
        for (var d = p.from;
            !d.isAfter(p.until);
            d = DateTime(d.year, d.month, d.day + 1)) {
          (days[c.visit.code] ??= {}).add(d);
        }
      }
    }
  }
  final visits = [
    for (final MapEntry(:key, :value) in days.entries)
      ...visitsOf([
        for (final day in value.toList()..sort())
          DayCountries(day, [key], const [], isChosen: false),
      ]),
  ];
  return visits
    ..sort((a, b) {
      final byStart = a.firstDay.compareTo(b.firstDay);
      return byStart != 0 ? byStart : a.lastDay.compareTo(b.lastDay);
    });
}

/// The rows of Documents
enum DocumentRow {
  passports('Passports', 'Valid long enough'),
  visas('Visas', 'Where one is needed'),
  entryForms('Entry forms', 'And letters, ETAs'),
  insurance('Insurance', 'Policy'),
  other('Others', 'What countries ask for'),
  flights('Flights', 'Ticket'),
  stays('Stays', 'Confirmation'),
  activities('Activities', 'Ticketed ones');

  final String title;
  final String detail;
  const DocumentRow(this.title, this.detail);

  bool get isBooking => index >= flights.index;
  static final toTravel = values.where((r) => !r.isBooking).toList();
  static final bookings = values.where((r) => r.isBooking).toList();
}

/// What one traveler has of one kind
class DocumentCount {
  /// What is missing: the plan, or the country and what it asks for
  final List<({String name, String detail, String? country, Object? plan})>
      missing;

  /// Something is needed or there. Without that, there is nothing to add.
  final bool isUsed;
  const DocumentCount(this.missing, {required this.isUsed});
}

DocumentCount countDocuments(DocumentRow row, TravelerDocuments of,
    {required DateTime today}) {
  DocumentCount ofKind(TravelDocumentKind kind, bool Function(DocumentCheck) isIt) {
    final checks = [
      for (final c in of.countries)
        for (final check in c.checks)
          if (check.kind == kind && isIt(check)) (c.visit, check),
    ];
    final seen = <String>{};
    return DocumentCount(
      [
        for (final (visit, check) in checks)
          if (check.isOpen &&
              // One passport for several countries is one thing to do
              seen.add(check.document?.id ??
                  (check.kind == TravelDocumentKind.passport
                      ? check.title
                      : '${check.title} ${visit.code}')))
            (
              name: '${check.title}, ${visit.name}',
              detail: check.detail,
              country: visit.code,
              plan: null,
            ),
      ],
      isUsed: checks.any((c) => c.$2.status != DocumentStatus.notNeeded) ||
          of.documents.any((d) => d.kind == kind),
    );
  }

  final now = dayOf(today);

  /// The file of a shared plan may be in what each party keeps for itself
  DocumentCount ofPlans<T extends Object>(
      Iterable<T> plans,
      ({String name, DateTime until, bool isShared, List<String> files})
              Function(T)
          read) {
    final missing =
        <({String name, String detail, String? country, Object? plan})>[];
    var isUsed = false;
    for (final plan in plans) {
      final p = read(plan);
      if (p.files.isNotEmpty) {
        isUsed = true;
      } else if (!p.isShared && !dayOf(p.until).isBefore(now)) {
        isUsed = true;
        missing.add(
            (name: p.name, detail: 'No file attached', country: null, plan: plan));
      }
    }
    return DocumentCount(missing, isUsed: isUsed);
  }

  final party = of.party;
  return switch (row) {
    DocumentRow.passports => ofKind(TravelDocumentKind.passport, (_) => true),
    DocumentRow.visas => ofKind(TravelDocumentKind.visa, (_) => true),
    DocumentRow.entryForms => ofKind(TravelDocumentKind.entryForm, (_) => true),
    DocumentRow.insurance => ofKind(TravelDocumentKind.insurance, (_) => true),
    DocumentRow.other => ofKind(TravelDocumentKind.other, (_) => true),
    DocumentRow.flights => ofPlans(
        party.flights,
        (f) => (
              name: flightName(f),
              until: f.departureTime,
              isShared: f.isGroupItem,
              files: f.attachments,
            )),
    DocumentRow.stays => ofPlans(
        party.beds,
        (s) => (
              name: s.name,
              until: s.checkInDate,
              isShared: s.isGroupItem,
              files: s.attachments,
            )),
    DocumentRow.activities => ofPlans(
        party.activities
            .where((a) => a.bookingStatus == BookingStatus.ticketed),
        (a) => (
              name: a.title,
              until: a.date,
              isShared: a.isGroupItem,
              files: a.attachments,
            )),
  };
}

/// What Overview says about travel documents. Nothing as long as a group does
/// not use them, so that a weekend in one's own country needs no passport.
LogisticsGap? documentsGap(List<TravelerDocuments> ofTrip) {
  final open = <({String id, String name})>[];
  for (final t in ofTrip) {
    // The same for several countries is one thing to do
    final same = <String, List<({String country, DocumentCheck check})>>{};
    for (final o in t.open) {
      (same[o.check.document?.id ?? '${o.check.title} ${o.check.status}'] ??= [])
          .add(o);
    }
    for (final all in same.values) {
      final check = all.first.check;
      final countries = [
        for (final o in all) CountryVisit(o.country, const []).name,
      ];
      final why = switch (check.status) {
        DocumentStatus.noFile => ' without its picture',
        DocumentStatus.noDate => ' without its end date',
        DocumentStatus.endsTooSoon => ' ends too soon',
        DocumentStatus.notSet => ', if needed',
        _ => '',
      };
      open.add((
        id: '${t.traveler.id} ${all.first.country}',
        name: '${ofTrip.length > 1 ? '${t.name}: ' : ''}${check.title}'
            '${check.document == null ? ' for ${countries.join(' and ')}' : ''}'
            '$why',
      ));
    }
  }
  return open.isEmpty ? null : LogisticsGap(GapKind.documents, items: open);
}
