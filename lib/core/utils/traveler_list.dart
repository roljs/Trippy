/// Someone the coordinator adds, with or without an email
typedef Person = ({String name, String? email});

final _email = RegExp(r'[^\s@,;<>()"]+@[^\s@,;<>()"]+\.[^\s@,;<>()".]{2,}');
final _between = RegExp(r'[;,\t]|\s&\s|\s\+\s|\sand\s', caseSensitive: false);

bool isEmail(String text) => _email.stringMatch(text) == text;

/// The people in one line, such as `Kim, kim@example.com; Jo` or `Kim & Jo`.
/// Null if there is an email that belongs to nobody, or no name.
List<Person>? peopleIn(String line) {
  final people = <Person>[];
  final names = <String>[];
  final emails = <String>[];

  /// Gives the emails to the names before them
  bool match() {
    if (emails.length > names.length) return false;
    final of = <int, String>{};
    final left = [...emails];
    // `Kim & Jo, jo@example.com`: the address says whose it is
    for (final (i, name) in names.indexed) {
      final first = name.toLowerCase().split(' ').first;
      final own =
          left.where((e) => e.toLowerCase().startsWith(first)).firstOrNull;
      if (own != null) {
        of[i] = own;
        left.remove(own);
      }
    }
    final free = [
      for (var i = 0; i < names.length; i++)
        if (!of.containsKey(i)) i,
    ];
    for (final (i, email) in left.indexed) {
      of[free[free.length - left.length + i]] = email;
    }
    people.addAll([
      for (final (i, name) in names.indexed) (name: name, email: of[i]),
    ]);
    names.clear();
    emails.clear();
    return true;
  }

  for (final part in line.split(_between)) {
    final email = _email.stringMatch(part);
    final name = part
        .replaceAll(_email, ' ')
        .replaceAll(RegExp(r'[<>()"]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (name.contains('@') || name.length > 60) return null;
    if (name.isNotEmpty) {
      if (emails.isNotEmpty && !match()) return null;
      names.add(name);
    }
    if (email != null) emails.add(email);
  }
  if (!match() || people.isEmpty) return null;
  return people;
}

/// One trip for each line of a pasted list, and the lines that say nothing
/// clear.
({List<List<Person>> trips, List<String> unread}) readTravelerList(
    String text) {
  final trips = <List<Person>>[];
  final unread = <String>[];
  for (final raw in text.split(RegExp(r'\r?\n'))) {
    final line = raw.replaceFirst(RegExp(r'^\s*([-*•]|\d+[.)])\s+'), '').trim();
    if (line.isEmpty) continue;
    // The titles of a spreadsheet's columns
    if (RegExp(r'^(full )?names?\s*[,;\t]\s*e-?mails?( address)?$',
            caseSensitive: false)
        .hasMatch(line)) {
      continue;
    }
    final people = peopleIn(line);
    if (people == null || people.length > 20) {
      unread.add(line);
    } else {
      trips.add(people);
    }
  }
  return (trips: trips, unread: unread);
}
