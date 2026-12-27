import '../../models/models.dart';
import '../utils/date_formatters.dart';
import 'trip_countries.dart';

/// What travel documents are there and what is missing. The app and the MCP
/// server use it, so nothing here may need Flutter.

enum DocumentStatus {
  there,
  notNeeded,
  missing,

  /// Its details are there, but not the picture or PDF
  noFile,

  /// A passport without its end date
  noDate,
  endsTooSoon,

  /// Nobody said whether it is needed
  notSet;

  bool get isOpen => this != there && this != notNeeded;
}

class DocumentCheck {
  final TravelDocumentKind kind;

  /// `Visa`, or the name of another document that is needed
  final String title;
  final DocumentStatus status;
  final TravelDocument? document;

  /// When it ends too soon: the first day that would be enough
  final DateTime? neededUntil;

  const DocumentCheck(this.kind, this.title, this.status,
      {this.document, this.neededUntil});

  bool get isOpen => status.isOpen;

  /// Without the title, such as `Ends Mar 2, 2028`
  String get detail {
    final ends = document?.validUntil;
    final endsText = ends == null ? '' : 'Ends ${DateFormatters.dateAndYear.format(ends)}';
    return switch (status) {
      DocumentStatus.there => endsText,
      DocumentStatus.notNeeded => 'Not needed',
      DocumentStatus.missing => 'Needed',
      DocumentStatus.noFile => 'Add its picture or PDF',
      DocumentStatus.noDate => 'Add until when it is valid',
      DocumentStatus.endsTooSoon =>
        'Needs to be valid until ${DateFormatters.dateAndYear.format(neededUntil!)}',
      DocumentStatus.notSet => 'Is it needed?',
    };
  }
}

/// The documents of one traveler in one country
class CountryDocuments {
  final CountryVisit visit;
  final List<DocumentCheck> checks;

  /// Documents that nobody asked for
  final List<TravelDocument> extra;
  const CountryDocuments(this.visit, this.checks, this.extra);

  int get open => checks.where((c) => c.isOpen).length;
  TravelDocument? get passport => checks.first.document;
}

/// The passport that [travelerId] uses in [country]
TravelDocument? passportFor(
    String country, String travelerId, Iterable<TravelDocument> documents) {
  final own =
      documents.where((d) => d.isPassport && d.travelerId == travelerId);
  return own.where((d) => d.countries.contains(country)).firstOrNull ??
      own.where((d) => d.isForWholeTrip).firstOrNull;
}

bool sameTitle(String a, String b) =>
    a.trim().toLowerCase() == b.trim().toLowerCase();

/// A date some months later. The last day of a shorter month stays in it.
DateTime addMonths(DateTime date, int months) {
  final lastDay = DateTime(date.year, date.month + months + 1, 0).day;
  return DateTime(date.year, date.month + months,
      date.day < lastDay ? date.day : lastDay);
}

/// What [travelerId] has and needs in the country of [visit]. [rule] is what
/// people set for it, with the group's rule where the trip has none.
CountryDocuments checkCountry(
  CountryVisit visit,
  String travelerId,
  Iterable<TravelDocument> documents,
  EntryRule? rule,
) {
  final here = documents.where((d) =>
      d.travelerId == travelerId &&
      (d.isForWholeTrip || d.countries.contains(visit.code)));
  final used = <String>{};

  DocumentStatus statusOf(TravelDocument d, DateTime until) => !d.hasFile
      ? DocumentStatus.noFile
      : d.validUntil?.isBefore(until) ?? false
          ? DocumentStatus.endsTooSoon
          : DocumentStatus.there;

  /// The best of several
  DocumentCheck bestOf(TravelDocumentKind kind, String title,
      Iterable<TravelDocument> found, DocumentStatus without) {
    DocumentCheck? best;
    for (final d in found) {
      used.add(d.id);
      final status = statusOf(d, visit.lastDay);
      if (best == null || best.isOpen && !status.isOpen) {
        best = DocumentCheck(kind, title, status,
            document: d, neededUntil: visit.lastDay);
      }
    }
    return best ?? DocumentCheck(kind, title, without);
  }

  final checks = <DocumentCheck>[];
  final passport = passportFor(visit.code, travelerId, documents);
  if (passport == null) {
    checks.add(const DocumentCheck(
        TravelDocumentKind.passport, 'Passport', DocumentStatus.missing));
  } else {
    final until = addMonths(visit.lastDay, rule?.validMonths ?? 0);
    checks.add(DocumentCheck(
      TravelDocumentKind.passport,
      passport.name,
      passport.validUntil == null
          ? DocumentStatus.noDate
          : passport.validUntil!.isBefore(until)
              ? DocumentStatus.endsTooSoon
              : statusOf(passport, until),
      document: passport,
      neededUntil: until,
    ));
  }

  final visas = here.where((d) => d.kind == TravelDocumentKind.visa);
  final nationality = passport?.nationality;
  final visaNeeded = rule?.visaOfTraveler[travelerId] ??
      (nationality == visit.code ? false : rule?.visa[nationality]);
  if (visaNeeded == false) {
    // One that is there anyway shows below
    checks.add(const DocumentCheck(
        TravelDocumentKind.visa, 'Visa', DocumentStatus.notNeeded));
  } else {
    checks.add(bestOf(TravelDocumentKind.visa, 'Visa', visas,
        visaNeeded == null ? DocumentStatus.notSet : DocumentStatus.missing));
  }

  for (final title in rule?.otherDocuments ?? const <String>[]) {
    final isEntry = entryFormTitles.any((t) => sameTitle(t, title));
    checks.add(bestOf(
      isEntry
          ? TravelDocumentKind.entryForm
          : sameTitle(title, TravelDocumentKind.insurance.label)
              ? TravelDocumentKind.insurance
              : TravelDocumentKind.other,
      title,
      here.where((d) =>
          !d.isPassport &&
          d.kind != TravelDocumentKind.visa &&
          // An ETA or entry letter also does for `Entry form`
          (sameTitle(d.name, title) ||
              d.kind == TravelDocumentKind.entryForm &&
                  sameTitle(title, TravelDocumentKind.entryForm.label))),
      DocumentStatus.missing,
    ));
  }

  return CountryDocuments(visit, checks, [
    for (final d in here)
      if (!d.isPassport && !d.isForWholeTrip && !used.contains(d.id)) d,
  ]);
}

/// All countries of [visits] for one traveler
List<CountryDocuments> checkCountries(
  List<CountryVisit> visits,
  String travelerId,
  Iterable<TravelDocument> documents,
  Map<String, EntryRule> rules,
) =>
    [
      for (final visit in visits)
        checkCountry(visit, travelerId, documents, rules[visit.code]),
    ];
