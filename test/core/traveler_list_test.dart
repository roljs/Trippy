import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/core/utils/traveler_list.dart';

void main() {
  String show(List<Person>? people) => people == null
      ? '?'
      : people.map((p) => '${p.name}<${p.email ?? ''}>').join(' ');

  test('people in one line', () {
    for (final (line, expected) in [
      ('Leo', 'Leo<>'),
      ('Kim, kim@example.com; Jo, jo@example.com',
          'Kim<kim@example.com> Jo<jo@example.com>'),
      ('Kim & Jo', 'Kim<> Jo<>'),
      ('Kim & Jo, kim@example.com, jo@example.com',
          'Kim<kim@example.com> Jo<jo@example.com>'),
      ('Kim & Jo, jo@example.com', 'Kim<> Jo<jo@example.com>'),
      ('Kim & Jo, kim@example.com', 'Kim<kim@example.com> Jo<>'),
      ('Ana Ruiz <a.ruiz@example.com>', 'Ana Ruiz<a.ruiz@example.com>'),
      ('Maya\tmaya@example.com', 'Maya<maya@example.com>'),
      ('Maya maya@example.com', 'Maya<maya@example.com>'),
      ('The Garcias', 'The Garcias<>'),
      ('Andy Sandoval', 'Andy Sandoval<>'),
      ('leo@example.com', '?'),
      ('Leo, leo@example', '?'),
      ('Leo, a@example.com, b@example.com', '?'),
      (', ,', '?'),
    ]) {
      expect(show(peopleIn(line)), expected, reason: line);
    }
  });

  test('a pasted list: one trip per line, unclear lines apart', () {
    final read = readTravelerList('Name,Email\r\n'
        'Kim, kim@example.com; Jo, jo@example.com\r\n\r\n'
        '- Maya, maya@example.com\n2. Leo\n leo@example.com\n');
    expect(read.trips.map(show), [
      'Kim<kim@example.com> Jo<jo@example.com>',
      'Maya<maya@example.com>',
      'Leo<>',
    ]);
    expect(read.unread, ['leo@example.com']);
  });
}
