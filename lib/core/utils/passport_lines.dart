import 'countries.dart';

/// What the two lines at the bottom of a passport say
typedef PassportLines = ({
  String fullName,

  /// Codes of countries that Trippy knows, or null for others, such as the
  /// United Nations
  String? nationality,
  String? issuingCountry,
  String number,
  DateTime birthDate,
  DateTime validUntil,
});

/// Finds the machine-readable lines of a passport (ICAO 9303, part 4) in
/// recognized [lines] of text. Null unless every check digit fits, as a wrong
/// number is worse than none. Name and countries have no check digit, so
/// somebody has to look at them.
PassportLines? readPassportLines(Iterable<String> lines, {DateTime? now}) {
  final clean = [
    for (final line in lines)
      line
          .toUpperCase()
          .replaceAll('\u00AB', '<<')
          .replaceAll('\u2039', '<')
          .replaceAll(RegExp(r'\s'), ''),
  ];
  for (final (i, line) in clean.indexed) {
    final second = _second(line, now ?? DateTime.now());
    if (second == null) continue;
    // Usually the line right before it
    final others = [...clean.take(i).toList().reversed, ...clean.skip(i + 1)];
    for (final other in others) {
      final first = _first(other);
      if (first == null) continue;
      return (
        fullName: first.name,
        issuingCountry: first.country,
        nationality: second.nationality,
        number: second.number,
        birthDate: second.birthDate,
        validUntil: second.validUntil,
      );
    }
  }
  return null;
}

({String? country, String name})? _first(String line) {
  // P and a second character, the country, and both parts of the name
  final match = RegExp(r'^P[A-Z<]([A-Z<]{3})([A-Z<]+)$').firstMatch(line);
  if (match == null || line.length < 30) return null;
  final parts = match[2]!.split('<<').where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return null;
  final given = match[2]!.contains('<<') && parts.length > 1 ? parts[1] : '';
  final name = [
    for (final word in '$given<${parts.first}'.split('<'))
      if (word.isNotEmpty) word[0] + word.substring(1).toLowerCase(),
  ].join(' ');
  return (country: countryOfPassport(match[1]!), name: name);
}

typedef _Second = ({
  String? nationality,
  String number,
  DateTime birthDate,
  DateTime validUntil,
});

_Second? _second(String line, DateTime now) {
  // The number of < at the end is often read wrong
  if (line.length < 36 || line.length > 50) return null;
  if (!RegExp(r'^[A-Z0-9<]+$').hasMatch(line)) return null;
  final number = line.substring(0, 9);
  final numberCheck = _digits(line[9]);
  final birth = _digits(line.substring(13, 19));
  final birthCheck = _digits(line[19]);
  final until = _digits(line.substring(21, 27));
  final untilCheck = _digits(line[27]);
  final personal = line
      .substring(28, line.length - 2)
      .replaceAll(RegExp(r'<+$'), '')
      .padRight(14, '<');
  final personalCheck = line[line.length - 2];
  final allCheck = _digits(line[line.length - 1]);
  if (personal.length != 14) return null;

  bool fits(String text, String check) => '${_checkDigit(text)}' == check;
  final isEmpty = personal.replaceAll('<', '').isEmpty;
  final personalDigit = _digits(personalCheck);
  if (!fits(number, numberCheck) ||
      !fits(birth, birthCheck) ||
      !fits(until, untilCheck) ||
      !(isEmpty && personalCheck == '<') && !fits(personal, personalDigit)) {
    return null;
  }
  // The last one is over all of them
  final all = '$number$numberCheck$birth$birthCheck$until$untilCheck$personal';
  if (!fits('$all$personalCheck', allCheck) &&
      !fits('$all$personalDigit', allCheck)) {
    return null;
  }
  final birthDate = _date(birth, (year) => year > now.year % 100 ? 1900 : 2000);
  final validUntil = _date(until, (_) => 2000);
  final readNumber = number.replaceAll('<', '');
  if (birthDate == null || validUntil == null || readNumber.isEmpty) return null;
  return (
    nationality: countryOfPassport(line.substring(10, 13)),
    number: readNumber,
    birthDate: birthDate,
    validUntil: validUntil,
  );
}

/// Letters that look like the digits that must be there. A wrong guess does
/// not fit the check digit.
String _digits(String text) => [
      for (final c in text.split(''))
        const {
              'O': '0', 'Q': '0', 'D': '0', 'I': '1', 'L': '1', //
              'Z': '2', 'S': '5', 'G': '6', 'B': '8',
            }[c] ??
            c,
    ].join();

int _checkDigit(String text) {
  const weights = [7, 3, 1];
  var sum = 0;
  for (final (i, c) in text.codeUnits.indexed) {
    final value = c >= 0x30 && c <= 0x39
        ? c - 0x30
        : c >= 0x41 && c <= 0x5A
            ? c - 0x41 + 10
            : 0;
    sum += value * weights[i % 3];
  }
  return sum % 10;
}

DateTime? _date(String text, int Function(int year) century) {
  final number = int.tryParse(text);
  if (number == null) return null;
  final year = number ~/ 10000, month = number ~/ 100 % 100, day = number % 100;
  final date = DateTime(century(year) + year, month, day);
  return date.month == month && date.day == day ? date : null;
}

/// The country that three characters of a passport stand for
String? countryOfPassport(String text) {
  final code = text.replaceAll('<', '').replaceAll('0', 'O');
  final short = _others[code] ?? _codes[code];
  return Country.byCode(short)?.code;
}

/// Codes that only passports have
const _others = {
  'D': 'DE', 'GBD': 'GB', 'GBN': 'GB', 'GBO': 'GB', 'GBP': 'GB', //
  'GBS': 'GB', 'RKS': 'XK', 'XKX': 'XK',
};

/// ISO 3166-1, three letters to two
final _codes = {
  for (final pair in _pairs.trim().split(' '))
    pair.substring(0, 3): pair.substring(3),
};
const _pairs =
    'ABWAW AFGAF AGOAO AIAAI ALAAX ALBAL ANDAD AREAE ARGAR ARMAM ASMAS '
    'ATAAQ ATFTF ATGAG AUSAU AUTAT AZEAZ BDIBI BELBE BENBJ BESBQ BFABF '
    'BGDBD BGRBG BHRBH BHSBS BIHBA BLMBL BLRBY BLZBZ BMUBM BOLBO BRABR '
    'BRBBB BRNBN BTNBT BVTBV BWABW CAFCF CANCA CCKCC CHECH CHLCL CHNCN '
    'CIVCI CMRCM CODCD COGCG COKCK COLCO COMKM CPVCV CRICR CUBCU CUWCW '
    'CXRCX CYMKY CYPCY CZECZ DEUDE DJIDJ DMADM DNKDK DOMDO DZADZ ECUEC '
    'EGYEG ERIER ESHEH ESPES ESTEE ETHET FINFI FJIFJ FLKFK FRAFR FROFO '
    'FSMFM GABGA GBRGB GEOGE GGYGG GHAGH GIBGI GINGN GLPGP GMBGM GNBGW '
    'GNQGQ GRCGR GRDGD GRLGL GTMGT GUFGF GUMGU GUYGY HKGHK HMDHM HNDHN '
    'HRVHR HTIHT HUNHU IDNID IMNIM INDIN IOTIO IRLIE IRNIR IRQIQ ISLIS '
    'ISRIL ITAIT JAMJM JEYJE JORJO JPNJP KAZKZ KENKE KGZKG KHMKH KIRKI '
    'KNAKN KORKR KWTKW LAOLA LBNLB LBRLR LBYLY LCALC LIELI LKALK LSOLS '
    'LTULT LUXLU LVALV MACMO MAFMF MARMA MCOMC MDAMD MDGMG MDVMV MEXMX '
    'MHLMH MKDMK MLIML MLTMT MMRMM MNEME MNGMN MNPMP MOZMZ MRTMR MSRMS '
    'MTQMQ MUSMU MWIMW MYSMY MYTYT NAMNA NCLNC NERNE NFKNF NGANG NICNI '
    'NIUNU NLDNL NORNO NPLNP NRUNR NZLNZ OMNOM PAKPK PANPA PCNPN PERPE '
    'PHLPH PLWPW PNGPG POLPL PRIPR PRKKP PRTPT PRYPY PSEPS PYFPF QATQA '
    'REURE ROURO RUSRU RWARW SAUSA SDNSD SENSN SGPSG SGSGS SHNSH SJMSJ '
    'SLBSB SLESL SLVSV SMRSM SOMSO SPMPM SRBRS SSDSS STPST SURSR SVKSK '
    'SVNSI SWESE SWZSZ SXMSX SYCSC SYRSY TCATC TCDTD TGOTG THATH TJKTJ '
    'TKLTK TKMTM TLSTL TONTO TTOTT TUNTN TURTR TUVTV TWNTW TZATZ UGAUG '
    'UKRUA UMIUM URYUY USAUS UZBUZ VATVA VCTVC VENVE VGBVG VIRVI VNMVN '
    'VUTVU WLFWF WSMWS YEMYE ZAFZA ZMBZM ZWEZW ';
