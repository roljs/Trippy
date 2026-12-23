import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../state/onboarding_providers.dart';

/// How an assistant learns about Trippy
enum ConnectWay {
  /// A link that has everything filled in
  link,

  /// The address, pasted into its settings
  paste,

  /// A message, pasted into a conversation
  message,

  /// A link or command of a coding tool
  tool
}

/// How people use an assistant, which is how the list is grouped. Personal
/// agents come first: they do the most with Trippy.
enum AssistantKind {
  agent('Personal agents', 'They plan and act for you'),
  chat('Chat apps'),
  other('Others');

  final String title;

  /// Below the title, for the group that stands out
  final String? note;
  const AssistantKind(this.title, [this.note]);
}

/// One entry of assets/assistants.json
class AssistantInfo {
  final Map<String, dynamic> _map;
  const AssistantInfo(this._map);

  String get id => _map['id'] as String;
  String get name => _map['name'] as String;

  AssistantKind get kind =>
      AssistantKind.values.asNameMap()[_text('kind')] ?? AssistantKind.other;

  /// Apps that use the same connection, such as Claude Duet that of Claude
  List<String> get also => _list(_map['also']);

  /// Connects through the assistant with this id, so a connection of either
  /// one counts for both
  String? get listedAs => _text('listedAs');

  /// In a sentence, such as "Switch to your assistant"
  String get called => _text('called') ?? name;
  String get by => _text('by') ?? '';
  String? get package => _text('package');
  ConnectWay get way => ConnectWay.values.byName(_map['way'] as String);

  /// Below the name in the list
  String? get detail => _text('detail');

  /// The name and website it signs in with, when they are another app's
  (String, String)? get signsInAs => _pair(_map['signsInAs']);
  String? get intro => _text('intro');
  String? get note => _text('note');
  List<String> get steps => _list(_map['steps']);
  (String, String)? get tip => _pair(_map['tip']);

  /// What to do if it does not work with this one
  (String, String)? get otherwise => _pair(_map['otherwise']);

  /// The app that [open] leads to, if it has another name
  String get opens => _text('opens') ?? name;
  Uri? get open => _uri(_text('open'));

  /// Whether [open] has to stay in the browser, because the assistant's own
  /// app takes over its links but cannot do this
  bool get inBrowser => _map['inBrowser'] == true;
  Uri? get app => _uri(_text('app'));

  /// For an assistant that asks the user for a Client ID instead of
  /// registering itself: the address of its description on Trippy's website
  String? get clientId => _text('clientId');

  // For those who have none yet
  String? get suggestion => _text('suggestion');
  List<String> get needs => _list(_map['needs']);
  bool get isFree => _map['free'] == true;
  String get installed => _text('installed') ?? '';
  Uri? get play => _uri(_text('play'));
  Uri? get appStore => _uri(_text('appStore'));

  Uri? get store => defaultTargetPlatform == TargetPlatform.iOS
      ? appStore
      : play ??
          (package == null
              ? null
              : Uri.https('play.google.com', '/store/apps/details',
                  {'id': package}));

  List<(String, Uri)> get links => [
        for (final entry in _map['links'] as List? ?? const [])
          (entry[0] as String, _uri(entry[1] as String)!),
      ];
  List<(String, String)> get commands => [
        for (final entry in _map['commands'] as List? ?? const [])
          (entry[0] as String, _fill(entry[1] as String)),
      ];

  bool isOfferedIn(String? country) {
    final only = _list(_map['onlyIn']);
    return only.isEmpty
        ? !_list(_map['notIn']).contains(country)
        : only.contains(country);
  }

  String? _text(String field) => _map[field] as String?;
  static List<String> _list(Object? value) =>
      [for (final item in value as List? ?? const []) item as String];
  static (String, String)? _pair(Object? value) =>
      value is List ? (value[0] as String, value[1] as String) : null;
  static Uri? _uri(String? text) =>
      text == null ? null : Uri.parse(_fill(text));

  static String _fill(String text) {
    const address = McpTokenService.address;
    String encoded(Object value) => Uri.encodeComponent(jsonEncode(value));
    return text
        .replaceAll('{address}', address)
        .replaceAll('{encodedAddress}', Uri.encodeComponent(address))
        .replaceAll(
            '{cursorConfig}',
            Uri.encodeComponent(base64Encode(
                utf8.encode(jsonEncode({'url': address})))))
        .replaceAll('{codeConfig}',
            encoded({'name': 'trippy', 'type': 'http', 'url': address}));
  }

  /// Throws if anything in [text] is not as expected.
  static List<AssistantInfo> parse(String text) {
    final list = [
      for (final entry in (jsonDecode(text) as Map)['assistants'] as List)
        AssistantInfo(Map<String, dynamic>.from(entry as Map)),
    ];
    for (final one in list) {
      one
        ..called
        ..way
        ..detail
        ..tip
        ..otherwise
        ..needs
        ..links
        ..commands
        ..kind
        ..also
        ..signsInAs;
      if (one.listedAs case final other?
          when !list.any((that) => that.id == other)) {
        throw FormatException('${one.id} is listed as unknown $other');
      }
      const safe = {'https', 'cursor', 'vscode'};
      for (final uri in [
        one.open,
        one.app,
        one.play,
        one.appStore,
        for (final (_, uri) in one.links) uri,
        _uri(one.clientId),
      ]) {
        if (uri != null && !safe.contains(uri.scheme)) {
          throw FormatException('Not a web address: $uri');
        }
      }
    }
    if (list.isEmpty) throw const FormatException('No assistants');
    return list;
  }
}

/// The steps from the website if they arrive soon, because they change often,
/// otherwise the copy in the app.
final assistantsProvider = FutureProvider<List<AssistantInfo>>((ref) async {
  const file = 'assets/assistants.json';
  try {
    final answer = await http
        .get(Uri.parse('$appWebOrigin/assets/$file'))
        .timeout(const Duration(seconds: 2));
    if (answer.statusCode == 200) {
      return AssistantInfo.parse(utf8.decode(answer.bodyBytes));
    }
  } catch (_) {
    // Offline, or a file that this version cannot read
  }
  return AssistantInfo.parse(await rootBundle.loadString(file));
});

/// The apps on this phone. What is found is neither stored nor sent.
class AssistantApps {
  static const _channel = MethodChannel('trippy/assistant_apps');
  static bool get _canLook =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Whether Trippy can tell which assistants are on this phone
  bool get canLook => _canLook;

  Future<Set<String>> installed(List<AssistantInfo> assistants) async {
    if (!_canLook) return const {};
    try {
      final found = await _channel.invokeListMethod<String>('installed',
          [for (final one in assistants) ?one.package]);
      return {...?found};
    } catch (_) {
      return const {};
    }
  }

  /// Opens the app itself, or its website. False if neither works.
  Future<bool> open(AssistantInfo assistant) async {
    if (_canLook && assistant.package != null) {
      try {
        if (await _channel.invokeMethod<bool>('open', assistant.package) ??
            false) {
          return true;
        }
      } catch (_) {
        // Its website remains
      }
    }
    final app = assistant.app;
    return app != null && await openPage(app);
  }

  /// With [inBrowser], no app gets to open [page] instead. On iPhones only
  /// the address itself can ask for that.
  Future<bool> openPage(Uri page, {bool inBrowser = false}) async {
    if (inBrowser && _canLook) {
      try {
        if (await _channel.invokeMethod<bool>('browse', '$page') ?? false) {
          return true;
        }
      } catch (_) {
        // The usual way remains
      }
    }
    try {
      return await launchUrl(page, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}

final assistantAppsProvider = Provider((ref) => AssistantApps());

final installedAssistantsProvider =
    FutureProvider.autoDispose<Set<String>>((ref) async => ref
        .watch(assistantAppsProvider)
        .installed(await ref.watch(assistantsProvider.future)));

/// Where the user is, to suggest only what is offered there
final countryProvider = Provider<String?>(
    (ref) => PlatformDispatcher.instance.locale.countryCode);

/// At most two, one of them free to start
List<AssistantInfo> suggestedAssistants(
    List<AssistantInfo> all, String? country) {
  final offered = {
    for (final one in all)
      if (one.suggestion != null && one.isOfferedIn(country)) one.id: one,
  };
  final picks = [?offered['muse'], ?offered['duet']];
  if (!picks.any((one) => one.isFree)) {
    // Duet alone would leave out those who do not pay for Claude
    if (offered['claude'] case final claude?) picks.insert(0, claude);
  }
  return picks;
}

const connectAddress = '$appWebOrigin/connect';

/// The app that signs in with this [name] and [website] of another, such as
/// Grok Bot that signs in as Cursor
AssistantInfo? signingInAs(
        String name, String? website, List<AssistantInfo>? all) =>
    all
        ?.where((one) => one.signsInAs == (name, website ?? ''))
        .firstOrNull;

/// Connections with the names people know, such as Grok Bot for the one that
/// signed in as Cursor
List<ConnectedAssistant> knownAs(
        List<ConnectedAssistant> list, List<AssistantInfo>? all) =>
    [
      for (final one in list)
        if (signingInAs(one.name, one.website, all) case final app?)
          one.knownAs(app.name)
        else
          one,
    ];

/// Others that use the connection of the assistant called [name], such as
/// "Claude Duet can use it too"
String? sharedUse(String name, List<AssistantInfo>? all) {
  final also = all?.where((one) => one.name == name).firstOrNull?.also ??
      const <String>[];
  if (also.isEmpty) return null;
  return '${also.join(' and ')} can use it too';
}

String connectMessage([AssistantInfo? who]) =>
    'Connect yourself to Trippy, my travel planner. It is a custom remote MCP '
    'server at ${McpTokenService.address} (Streamable HTTP, OAuth sign-in). '
    '${switch (who?.clientId) {
      final id? => 'Make a new connection, even if an older one to Trippy '
          'exists. When your connect screen asks me for a Client ID, I paste '
          '$id, which is public. ',
      null => '',
    }}'
    'Open its sign-in page for me and wait until I choose Allow. Never ask me '
    'for a password or key in this chat. If you need help, read '
    '$appWebOrigin/agents.md. When you are connected, list my trips to check '
    'it.';

enum TestTrip {
  city('City weekend', 'Barcelona test'),
  kids('With kids', 'Copenhagen test'),
  road('Road trip', 'Andalusia test');

  final String label;
  final String title;
  const TestTrip(this.label, this.title);

  /// A name not used before, as an assistant may remember a deleted trip of
  /// the same name and refuse to make it again. [asked] counts the test trips
  /// asked for on this device.
  String nameFor(int asked, Iterable<String> taken) {
    final used = {...taken};
    var number = asked + 1;
    String name() => number == 1 ? title : '$title $number';
    while (used.contains(name())) {
      number++;
    }
    return name();
  }

  /// Whether [name] is one of these trips
  static bool isTestName(String name) =>
      values.any((one) => name == one.title || name.startsWith('${one.title} '));

  String request(DateTime today, {String? name}) {
    // A weekend far enough away to not get in the way of real plans
    final soon = DateTime(today.year, today.month, today.day + 21);
    final friday =
        soon.add(Duration(days: (DateTime.friday - soon.weekday) % 7));
    final days = this == road ? 4 : 2;
    final end = DateTime(friday.year, friday.month, friday.day + days);
    final from = DateFormat.MMMMd('en_US').format(friday);
    final to = DateFormat.yMMMMd('en_US').format(end);
    final what = switch (this) {
      city => 'a test weekend in Barcelona for two',
      kids => 'a test weekend in Copenhagen for two adults and two children',
      road => 'a test road trip through Andalusia for two',
    };
    final where = this == road ? 'a place to stay each night' : 'one place to '
        'stay';
    return 'Use Trippy to plan $what, $from to $to. Create a new trip, even '
        'if you remember one with a similar name, then add three or four '
        'activities for each day with times and places, and $where. Name it '
        '“${name ?? title}”.';
  }
}

/// Changes to ask for in the test trip
List<(String, String, String Function(String trip))> get testChanges => [
      (
        'Make a day slower',
        'Start later, less walking',
        (trip) => 'In my Trippy trip “$trip”, make the second day slower: '
            'start at 10 and swap one activity for a walk.'
      ),
      (
        'Plan for rain',
        'Swap outdoor plans on the last day',
        (trip) => 'In my Trippy trip “$trip”, swap the outdoor plans on the '
            'last day for something indoors.'
      ),
      (
        'Add a nice dinner',
        'First evening, near the hotel',
        (trip) => 'In my Trippy trip “$trip”, add a nice dinner on the first '
            'evening, near the hotel.'
      ),
    ];

const thingsToAsk = [
  ('Find my bookings', 'Add my flights and hotels from Gmail to Trippy.'),
  ('Check my trip', 'What is missing on my next trip in Trippy?'),
  ('Fill a free day',
      'Suggest plans for the free days of my next trip in Trippy, then add '
          'the ones I pick.'),
  ('Plan a dinner',
      'Find a good place for dinner near my hotel in Trippy and add it.'),
  ('Move plans',
      'My flight in Trippy is two hours later now. Move what no longer fits.'),
];
