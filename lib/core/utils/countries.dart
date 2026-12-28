import 'dart:math';

import 'world_cities.dart';

/// A country of ISO 3166-1, or Kosovo, which has none of its own there. The
/// app and the MCP server use it, so nothing here may need Flutter.
class Country {
  /// Two letters, such as VN
  final String code;
  final String name;

  /// Other names people type
  final List<String> aliases;

  const Country(this.code, this.name, this.aliases);

  /// By name
  static final List<Country> all = [
    for (final line in _countries.trim().split('\n'))
      if (line.split('|') case [final code, final name, final aliases])
        Country(code, name, aliases.isEmpty ? const [] : aliases.split('/')),
  ]..sort((a, b) => plainText(a.name).compareTo(plainText(b.name)));

  static final Map<String, Country> _byCode = {
    for (final country in all) country.code: country,
  };
  static final Map<String, Country> _byName = {
    for (final country in all)
      for (final name in [...country.aliases, country.name])
        plainText(name): country,
  };

  static Country? byCode(String? code) => _byCode[code?.trim().toUpperCase()];

  static String nameOf(String code) => byCode(code)?.name ?? code;

  /// Exactly this name or another one of the country, in any case
  static Country? byName(String name) => _byName[plainText(name)];

  /// What [query] may mean, the best first
  static List<Country> search(String query) {
    final wanted = plainText(query);
    if (wanted.isEmpty) return all;
    int? rank(Country country) {
      final name = plainText(country.name);
      final others = country.aliases.map(plainText);
      if (name == wanted || others.contains(wanted)) return 0;
      if (name.startsWith(wanted)) return 1;
      if (country.code.toLowerCase() == wanted) return 2;
      if (others.any((a) => a.startsWith(wanted))) return 3;
      if (name.contains(' $wanted')) return 4;
      if (wanted.length > 1 && name.contains(wanted)) return 5;
      return null;
    }

    final found = [
      for (final country in all)
        if (rank(country) case final rank?) (rank, country),
    ];
    return [
      for (var r = 0; r <= 5; r++)
        for (final (rank, country) in found)
          if (rank == r) country,
    ];
  }

  /// Countries whose name is almost [name], for a typing mistake
  static List<Country> similarTo(String name) {
    final found = search(name);
    if (found.isNotEmpty) return found.take(5).toList();
    final wanted = plainText(name);
    // Two letters that changed places are two mistakes
    final most = wanted.length < 5 ? 1 : max(2, wanted.length ~/ 3);
    int least(Country c) => [c.name, ...c.aliases]
        .map((n) => _distance(wanted, plainText(n)))
        .reduce((a, b) => a < b ? a : b);
    final near = [
      for (final country in all)
        if (least(country) case final d when d <= most)
          (d, country),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final (_, country) in near.take(5)) country];
  }

  /// The country that [text] is in: an address, an airport, a town or the name
  /// of the country itself. Null if it does not say.
  static Country? inText(String? text) {
    if (text == null || text.trim().isEmpty) return null;
    final code = RegExp(r'\(([A-Z]{3})\)').firstMatch(text)?.group(1) ??
        RegExp(r'^\s*([A-Z]{3})\s*(?:$|[-–,(])').firstMatch(text)?.group(1);
    if (code != null) {
      if (WorldCity.byAirport(code) case final city?) {
        return byCode(city.country);
      }
    }

    final parts = [
      for (final part in text.split(RegExp(r'[,;()\n]')).toList().reversed)
        if (part.trim().isNotEmpty) part.trim(),
    ];
    final town = [
      for (final part in parts) ?WorldCity.named(part),
    ].firstOrNull;
    for (final part in parts) {
      final plain = plainText(part);
      if (plain == 'georgia') return byCode(town?.country == 'US' ? 'US' : 'GE');
      if (_byName[plain] case final country?) return country;
      if (_usStates.contains(plain)) return byCode('US');
      if (_provinces.contains(plain)) return byCode('CA');
      // Such as WA 98101
      final state = RegExp(r'^([A-Z]{2})(\s+\d{5}(-\d{4})?)?$').firstMatch(part);
      if (state != null && parts.length > 1) {
        final letters = state.group(1)!;
        if (town?.country == letters) return byCode(letters);
        if (_stateCodes.contains(letters)) return byCode('US');
        if (byCode(letters) case final country?) return country;
      }
    }
    if (town != null) return byCode(town.country);

    // Inside a longer text, such as 10000 Hanoi Vietnam. The longest name wins,
    // so that Papua New Guinea is not Guinea.
    final words = ' ${plainText(text)} ';
    Country? found;
    var length = 0;
    for (final MapEntry(key: name, value: country) in _byName.entries) {
      if (name.length <= length ||
          name.length < 4 ||
          _ordinaryWords.contains(name)) {
        continue;
      }
      if (words.contains(' $name ') && !words.contains(' new $name ')) {
        found = country;
        length = name.length;
      }
    }
    return found;
  }

  @override
  String toString() => name;
}

/// Names of countries that also are names of people and places
const _ordinaryWords = {
  'chad', 'jordan', 'jersey', 'georgia', 'dominica', 'guinea', 'niger', //
  'holland', 'america', 'martinique', 'granada',
};

/// Lower case, without accents and with single spaces for everything that is
/// not a letter or digit
String plainText(String text) {
  const from =
      'àáâãäåāăąçćčďđèéêëēėęěğģìíîïīįıķłľļñńňņòóôõöøōőŕřśšşșťţțùúûüūůűųýÿžźżảạấầẩẫậắằẳẵặẻẽẹếềểễệỉĩịỏọốồổỗộơớờởỡợủũụưứừửữựỳỷỹỵ';
  const to =
      'aaaaaaaaacccddeeeeeeeeggiiiiiiiklllnnnnoooooooorrsssstttuuuuuuuuyyzzzaaaaaaaaaaaaeeeeeeeeiiiooooooooooooouuuuuuuuuyyyy';
  final buffer = StringBuffer();
  for (final char in text.toLowerCase().split('')) {
    final i = from.indexOf(char);
    buffer.write(i >= 0
        ? to[i]
        : char == '&'
            ? ' and '
            : char == "'" || char == '’' || char == '.'
                ? ''
                : char);
  }
  return buffer
      .toString()
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
      .trim();
}

int _distance(String a, String b) {
  var row = [for (var j = 0; j <= b.length; j++) j];
  for (var i = 1; i <= a.length; i++) {
    final next = [i];
    for (var j = 1; j <= b.length; j++) {
      final change = row[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1);
      final least = row[j] < next[j - 1] ? row[j] + 1 : next[j - 1] + 1;
      next.add(change < least ? change : least);
    }
    row = next;
  }
  return row.last;
}

const _usStates = {
  'alabama', 'alaska', 'arizona', 'arkansas', 'california', 'colorado', //
  'connecticut', 'delaware', 'florida', 'hawaii', 'idaho', 'illinois',
  'indiana', 'iowa', 'kansas', 'kentucky', 'louisiana', 'maine', 'maryland',
  'massachusetts', 'michigan', 'minnesota', 'mississippi', 'missouri',
  'montana', 'nebraska', 'nevada', 'new hampshire', 'new jersey',
  'new mexico', 'new york', 'north carolina', 'north dakota', 'ohio',
  'oklahoma', 'oregon', 'pennsylvania', 'rhode island', 'south carolina',
  'south dakota', 'tennessee', 'texas', 'utah', 'vermont', 'virginia',
  'washington', 'west virginia', 'wisconsin', 'wyoming',
};
const _stateCodes = {
  'AL', 'AK', 'AZ', 'AR', 'CA', 'CO', 'CT', 'DE', 'FL', 'GA', 'HI', 'ID', //
  'IL', 'IN', 'IA', 'KS', 'KY', 'LA', 'ME', 'MD', 'MA', 'MI', 'MN', 'MS',
  'MO', 'MT', 'NE', 'NV', 'NH', 'NJ', 'NM', 'NY', 'NC', 'ND', 'OH', 'OK',
  'OR', 'PA', 'RI', 'SC', 'SD', 'TN', 'TX', 'UT', 'VT', 'VA', 'WA', 'WV',
  'WI', 'WY', 'DC',
};
const _provinces = {
  'alberta', 'british columbia', 'manitoba', 'new brunswick', //
  'newfoundland and labrador', 'nova scotia', 'ontario',
  'prince edward island', 'quebec', 'saskatchewan', 'yukon',
};

// code|name|other names
const _countries = '''
AF|Afghanistan|Afganistán
AX|Åland Islands|
AL|Albania|
DZ|Algeria|Argelia
AS|American Samoa|
AD|Andorra|
AO|Angola|
AI|Anguilla|
AQ|Antarctica|Antártida
AG|Antigua and Barbuda|Antigua y Barbuda/Barbuda
AR|Argentina|
AM|Armenia|
AW|Aruba|
AU|Australia|
AT|Austria|Österreich
AZ|Azerbaijan|Azerbaiyán
BS|Bahamas|The Bahamas/Las Bahamas
BH|Bahrain|Baréin
BD|Bangladesh|
BB|Barbados|
BY|Belarus|Bielorrusia
BE|Belgium|Bélgica/België/Belgique
BZ|Belize|Belice
BJ|Benin|Benín
BM|Bermuda|Bermudas
BT|Bhutan|Bután
BO|Bolivia|
BQ|Bonaire, Sint Eustatius and Saba|Bonaire/Caribbean Netherlands/Saba/Sint Eustatius
BA|Bosnia and Herzegovina|Bosnia/Bosnia y Herzegovina
BW|Botswana|Botsuana
BV|Bouvet Island|
BR|Brazil|Brasil
IO|British Indian Ocean Territory|
BN|Brunei|Brunei Darussalam/Brunéi
BG|Bulgaria|
BF|Burkina Faso|
BI|Burundi|
KH|Cambodia|Camboya/Kampuchea
CM|Cameroon|Camerún
CA|Canada|Canadá
CV|Cape Verde|Cabo Verde
KY|Cayman Islands|Islas Caimán
CF|Central African Republic|República Centroafricana
TD|Chad|
CL|Chile|
CN|China|People's Republic of China/Mainland China
CX|Christmas Island|
CC|Cocos (Keeling) Islands|Cocos Islands
CO|Colombia|
KM|Comoros|Comoras
CG|Congo|Republic of the Congo/Congo-Brazzaville
CD|Democratic Republic of the Congo|DR Congo/DRC/Congo-Kinshasa/Congo DR
CK|Cook Islands|Islas Cook
CR|Costa Rica|
CI|Côte d'Ivoire|Ivory Coast/Costa de Marfil
HR|Croatia|Croacia/Hrvatska
CU|Cuba|
CW|Curaçao|
CY|Cyprus|Chipre
CZ|Czechia|Czech Republic/Chequia/República Checa
DK|Denmark|Dinamarca/Danmark
DJ|Djibouti|Yibuti
DM|Dominica|
DO|Dominican Republic|República Dominicana
EC|Ecuador|
EG|Egypt|Egipto
SV|El Salvador|
GQ|Equatorial Guinea|Guinea Ecuatorial
ER|Eritrea|
EE|Estonia|
SZ|Eswatini|Swaziland/Esuatini
ET|Ethiopia|Etiopía
FK|Falkland Islands|Islas Malvinas/Malvinas
FO|Faroe Islands|Islas Feroe
FJ|Fiji|Fiyi
FI|Finland|Finlandia/Suomi
FR|France|Francia
GF|French Guiana|Guayana Francesa
PF|French Polynesia|Polinesia Francesa
TF|French Southern Territories|
GA|Gabon|Gabón
GM|Gambia|The Gambia
GE|Georgia|
DE|Germany|Alemania/Deutschland
GH|Ghana|
GI|Gibraltar|
GR|Greece|Grecia/Hellas
GL|Greenland|Groenlandia
GD|Grenada|Isla de Granada
GP|Guadeloupe|Guadalupe
GU|Guam|
GT|Guatemala|
GG|Guernsey|
GN|Guinea|
GW|Guinea-Bissau|Guinea-Bisáu
GY|Guyana|
HT|Haiti|Haití
HM|Heard Island and McDonald Islands|
VA|Vatican City|Holy See/Vaticano/Vatican
HN|Honduras|
HK|Hong Kong|Hong Kong SAR
HU|Hungary|Hungría/Magyarország
IS|Iceland|Islandia/Ísland
IN|India|
ID|Indonesia|
IR|Iran|Irán
IQ|Iraq|Irak
IE|Ireland|Irlanda/Republic of Ireland/Éire
IM|Isle of Man|
IL|Israel|
IT|Italy|Italia
JM|Jamaica|
JP|Japan|Japón/Nippon
JE|Jersey|
JO|Jordan|Jordania
KZ|Kazakhstan|Kazajistán
KE|Kenya|Kenia
KI|Kiribati|
XK|Kosovo|
KW|Kuwait|
KG|Kyrgyzstan|Kirguistán
LA|Laos|Lao PDR/Lao
LV|Latvia|Letonia
LB|Lebanon|Líbano
LS|Lesotho|Lesoto
LR|Liberia|
LY|Libya|Libia
LI|Liechtenstein|
LT|Lithuania|Lituania
LU|Luxembourg|Luxemburgo
MO|Macau|Macao/Macao SAR
MG|Madagascar|
MW|Malawi|Malaui
MY|Malaysia|Malasia
MV|Maldives|Maldivas/The Maldives
ML|Mali|Malí
MT|Malta|
MH|Marshall Islands|Islas Marshall
MQ|Martinique|Martinica
MR|Mauritania|
MU|Mauritius|Mauricio
YT|Mayotte|
MX|Mexico|México
FM|Micronesia|
MD|Moldova|Moldavia
MC|Monaco|Mónaco
MN|Mongolia|
ME|Montenegro|
MS|Montserrat|
MA|Morocco|Marruecos/Maroc
MZ|Mozambique|
MM|Myanmar|Burma/Birmania
NA|Namibia|
NR|Nauru|
NP|Nepal|
NL|Netherlands|The Netherlands/Holland/Países Bajos/Holanda/Nederland
NC|New Caledonia|Nueva Caledonia
NZ|New Zealand|Nueva Zelanda/Nueva Zelandia/Aotearoa
NI|Nicaragua|
NE|Niger|Níger
NG|Nigeria|
NU|Niue|
NF|Norfolk Island|
KP|North Korea|Corea del Norte/DPRK
MK|North Macedonia|Macedonia/Macedonia del Norte
MP|Northern Mariana Islands|Saipan
NO|Norway|Noruega/Norge
OM|Oman|Omán
PK|Pakistan|Pakistán
PW|Palau|Palaos
PS|Palestine|Palestina/Palestinian Territories/State of Palestine
PA|Panama|Panamá
PG|Papua New Guinea|Papúa Nueva Guinea
PY|Paraguay|
PE|Peru|Perú
PH|Philippines|The Philippines/Filipinas/Pilipinas
PN|Pitcairn|Pitcairn Islands
PL|Poland|Polonia/Polska
PT|Portugal|
PR|Puerto Rico|
QA|Qatar|Catar
RE|Réunion|Reunion Island/La Réunion
RO|Romania|Rumanía/Rumania/România
RU|Russia|Russian Federation/Rusia
RW|Rwanda|Ruanda
BL|Saint Barthélemy|St. Barthélemy/St. Barts/Saint Barts
SH|Saint Helena, Ascension and Tristan da Cunha|Saint Helena/St. Helena
KN|Saint Kitts and Nevis|St. Kitts and Nevis/St. Kitts
LC|Saint Lucia|St. Lucia/Santa Lucía
MF|Saint Martin (French part)|Saint Martin/St. Martin
PM|Saint Pierre and Miquelon|St. Pierre and Miquelon
VC|Saint Vincent and the Grenadines|St. Vincent/Saint Vincent
WS|Samoa|
SM|San Marino|
ST|São Tomé and Príncipe|Sao Tome
SA|Saudi Arabia|Arabia Saudita/Arabia Saudí/KSA
SN|Senegal|
RS|Serbia|
SC|Seychelles|
SL|Sierra Leone|Sierra Leona
SG|Singapore|Singapur
SX|Sint Maarten (Dutch part)|Sint Maarten/St. Maarten
SK|Slovakia|Eslovaquia/Slovensko
SI|Slovenia|Eslovenia/Slovenija
SB|Solomon Islands|Islas Salomón
SO|Somalia|
ZA|South Africa|Sudáfrica/RSA
GS|South Georgia and the South Sandwich Islands|South Georgia
KR|South Korea|Korea/Republic of Korea/Corea del Sur/Corea
SS|South Sudan|Sudán del Sur
ES|Spain|España
LK|Sri Lanka|Ceylon
SD|Sudan|Sudán
SR|Suriname|Surinam
SJ|Svalbard and Jan Mayen|Svalbard
SE|Sweden|Suecia/Sverige
CH|Switzerland|Suiza/Schweiz/Suisse/Svizzera
SY|Syria|Siria
TW|Taiwan|Taiwán
TJ|Tajikistan|Tayikistán
TZ|Tanzania|Tanzanía
TH|Thailand|Tailandia/Siam
TL|Timor-Leste|East Timor/Timor Oriental
TG|Togo|
TK|Tokelau|
TO|Tonga|
TT|Trinidad and Tobago|Trinidad/Tobago/Trinidad y Tobago
TN|Tunisia|Túnez/Tunisie
TR|Turkey|Türkiye/Turquía
TM|Turkmenistan|Turkmenistán
TC|Turks and Caicos Islands|Turks and Caicos
TV|Tuvalu|
UG|Uganda|
UA|Ukraine|Ucrania
AE|United Arab Emirates|UAE/Emirates/Emiratos Árabes Unidos
GB|United Kingdom|UK/U.K./Great Britain/Britain/England/Scotland/Wales/Northern Ireland/Reino Unido/Inglaterra/Escocia
US|United States|USA/U.S.A./U.S./United States of America/America/Estados Unidos/EE. UU./EEUU
UM|United States Minor Outlying Islands|
UY|Uruguay|
UZ|Uzbekistan|Uzbekistán
VU|Vanuatu|
VE|Venezuela|
VN|Vietnam|Viet Nam
VG|British Virgin Islands|BVI/Virgin Islands, British
VI|U.S. Virgin Islands|USVI/Virgin Islands, U.S./US Virgin Islands
WF|Wallis and Futuna|
EH|Western Sahara|Sahara Occidental
YE|Yemen|
ZM|Zambia|
ZW|Zimbabwe|Zimbabue
''';
