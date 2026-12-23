part of 'assistant_flow.dart';

/// Step 1: which assistant, and connecting it
extension on _AssistantFlowState {
  /// Remembers what is connected already, so that a new one stands out.
  Future<void> _start(AssistantInfo who) async {
    if (_starting) return;
    _starting = true;
    try {
      final connected = await ref
          .read(connectedAssistantsProvider.future)
          .timeout(const Duration(seconds: 8));
      final all = {
        for (final one in connected) one.id,
        for (final one in ref.read(connectionsProvider) ?? connected) one.id,
      };
      await _flow.go(AssistantStage.connect, assistant: who.id, known: all);
      if (mounted) _show(null);
    } catch (e) {
      debugPrint('Could not look for connections: $e');
      if (mounted) {
        showMessage(context, 'You need to be online to connect an assistant.');
      }
    } finally {
      _starting = false;
    }
  }

  Widget _pick(List<AssistantInfo> all) {
    final here = ref.watch(installedAssistantsProvider).value ?? const {};
    final connected = {
      for (final one in knownAs(
          ref.watch(connectionsProvider) ?? const <ConnectedAssistant>[], all))
        one.name,
    };
    final canLook = ref.watch(assistantAppsProvider).canLook;
    final listed = all;
    final installed = [
      for (final one in listed)
        if (here.contains(one.package)) one,
    ];
    // An app that Trippy could find on this phone, but did not
    bool missing(AssistantInfo one) =>
        canLook &&
        one.package != null &&
        one.store != null &&
        !installed.contains(one);
    // Claude Duet is connected when Claude is, and the other way round
    String? through(AssistantInfo one) =>
        all.where((that) => that.id == one.listedAs).firstOrNull?.name;
    bool isConnected(AssistantInfo one) =>
        connected.contains(one.name) ||
        connected.contains(through(one)) ||
        one.also.any(connected.contains);
    Widget entry(AssistantInfo one) => RowEntry(
          key: ValueKey('assistant_${one.id}'),
          icon: switch (one.way) {
            ConnectWay.tool => Icons.code_rounded,
            _ when one.id == 'other' => Icons.more_horiz_rounded,
            _ => Icons.smart_toy_outlined,
          },
          title: one.name,
          // Connected, or else whether its app is on this phone
          titleTag: isConnected(one)
              ? const StatusBadge('Connected',
                  key: ValueKey('badge_connected'),
                  icon: Icons.check_circle_rounded,
                  tone: BadgeTone.ok)
              : installed.contains(one)
                  ? const StatusBadge('On this phone',
                      key: ValueKey('badge_on_phone'),
                      icon: Icons.smartphone_rounded,
                      tone: BadgeTone.brand)
                  : missing(one)
                      ? const StatusBadge('Not on this phone',
                          key: ValueKey('badge_not_on_phone'),
                          icon: Icons.download_rounded,
                          tone: BadgeTone.warn)
                      : null,
          subtitle: isConnected(one)
              ? [
                  if (through(one) case final other?)
                    'Through $other'
                  else if (one.also.isNotEmpty)
                    'Also ${one.also.join(' and ')}',
                  if (missing(one)) 'Not on this phone',
                  if (one.signsInAs case (final other, _)) 'Signs in as $other',
                ].join(' · ')
              : one.detail,
          onTap: isConnected(one)
              ? () {
                  _show(null);
                  _flow.go(AssistantStage.connected, assistant: one.id);
                }
              : missing(one)
                  // Its app first, or connect without it
                  ? () {
                      _show(null);
                      _flow.go(AssistantStage.install, assistant: one.id);
                    }
                  : () => _start(one),
        );
    final none = RowBlock(children: [
      RowEntry(
        key: const ValueKey('assistant_none'),
        icon: Icons.add_rounded,
        title: 'I don\'t have one yet',
        subtitle: 'See which ones suit you',
        onTap: () => _show(_Aside.none),
      ),
    ]);
    return _frame(
      1,
      title: 'Which assistant do you use?',
      [
        _muted('Take the one you use most.'),
        if (installed.isEmpty) none,
        for (final kind in AssistantKind.values)
          if (listed.any((one) => one.kind == kind)) ...[
            GroupTitle(kind.title),
            if (kind.note case final note?)
              Row(children: [
                Icon(Icons.auto_awesome_rounded,
                    size: 18, color: context.tide.primary),
                const SizedBox(width: TideSpace.s2),
                Expanded(
                  child: Text(note,
                      style: TideText.detail
                          .copyWith(color: context.tide.inkMuted)),
                ),
              ]),
            RowBlock(children: [
              // Those on this phone first
              for (final first in [true, false])
                for (final one in listed)
                  if (one.kind == kind && installed.contains(one) == first)
                    entry(one),
            ]),
          ],
        if (installed.isNotEmpty) none,
      ],
    );
  }

  Widget _noAssistant(List<AssistantInfo> all) {
    final picks = suggestedAssistants(all, ref.watch(countryProvider));
    return _frame(
      1,
      title: 'Get an assistant',
      [
        _muted(picks.length == 1
            ? 'This one is available where you are. It can plan your trips in '
                'Trippy and help with much more.'
            : 'Both can plan your trips in Trippy and help with much more.'),
        for (final one in picks)
          TintPanel(
            icon: Icons.smart_toy_outlined,
            title: one.name,
            end: 'by ${one.by}',
            children: [
              Text(one.suggestion!),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final need in one.needs)
                  StatusBadge(need,
                      tone: need.startsWith('Free')
                          ? BadgeTone.ok
                          : BadgeTone.plain),
              ]),
              if (!isPhone && one.play != null)
                Wrap(
                  spacing: TideSpace.s4,
                  runSpacing: TideSpace.s2,
                  children: [
                    _storeCode('Android', one.play!),
                    if (one.appStore != null)
                      _storeCode('iPhone', one.appStore!),
                  ],
                ),
              FilledButton.icon(
                key: ValueKey('get_${one.id}'),
                onPressed: () {
                  _show(null);
                  _flow.go(AssistantStage.install, assistant: one.id);
                  if (one.store case final store?) _openPage(store, one.name);
                },
                icon: const Icon(Icons.open_in_new_rounded, size: 20),
                label: Text('Get ${one.name}'),
              ),
            ],
          ),
        TextButton(
          onPressed: () => _show(_Aside.pick),
          child: const Text('I have one after all'),
        ),
      ],
    );
  }

  Widget _storeCode(String phone, Uri page) => Column(
        spacing: TideSpace.s1,
        children: [
          QrPicture('$page', size: 132),
          Text(phone, style: TideText.label),
        ],
      );

  Widget _install(AssistantInfo who) {
    final here = ref.watch(installedAssistantsProvider).value ?? const {};
    if (ref.watch(assistantAppsProvider).canLook &&
        who.package != null &&
        !here.contains(who.package)) {
      return _getApp(who);
    }
    return _ready(who);
  }

  /// Its app is not on this phone yet
  Widget _getApp(AssistantInfo who) => _frame(
        1,
        title: 'Get ${who.name}',
        footer: [
          if (who.store case final store?)
            FilledButton.icon(
              key: const ValueKey('assistant_get_app'),
              onPressed: () => _openPage(store, 'The store'),
              icon: const Icon(Icons.download_rounded, size: 20),
              label: const Text('Get it from Google Play'),
            ),
          TextButton(
            key: const ValueKey('assistant_without_app'),
            onPressed: () => _start(who),
            child: const Text('Connect without the app'),
          ),
        ],
        [
          _muted('${who.name} is not on this phone yet. Install it, open it '
              'once to sign in, then come back here. Trippy notices it by '
              'itself.'),
          TextButton(
            onPressed: () => _show(_Aside.pick),
            child: const Text('Use another assistant'),
          ),
        ],
      );

  Widget _ready(AssistantInfo who) => _frame(
        1,
        title: '${who.name} is ready to connect',
        footer: [
          FilledButton(
            key: const ValueKey('assistant_connect'),
            onPressed: () => _start(who),
            child: Text('Connect ${who.name}'),
          ),
          if (who.store case final store?)
            TextButton(
              onPressed: () => _openPage(store, 'The store'),
              child: const Text('Open the store again'),
            ),
        ],
        [
          _muted(who.installed),
          const NoteBanner(
            icon: Icons.person_outline_rounded,
            title: 'Open it once first',
            text: 'Sign in or create your account there, then come back here.',
          ),
          TextButton(
            onPressed: () => _show(_Aside.pick),
            child: const Text('Use another assistant'),
          ),
        ],
      );

  Widget _connect(AssistantInfo who, AssistantProgress progress) {
    if (_isLate && progress.sent) return _stillWaiting(who);
    final message = who.way == ConnectWay.message;
    final waiting = WaitingLine(
        'Waiting for ${who.called}. This page moves on by itself.');
    final computer = [
      if (isPhone)
        TextButton(
          key: const ValueKey('assistant_on_computer'),
          onPressed: () => _show(_Aside.computer),
          child: const Text('Continue on a computer'),
        ),
    ];
    if (message && progress.sent) {
      final copied =
          _copied(who, 'the message', 'after you chose Allow', who.called);
      return _frame(
        1,
        title: 'Copied. Now switch to ${who.called}',
        footer: [
          ..._copiedFooter(who, connectMessage(who)),
          if (who.clientId case final id?)
            OutlinedButton.icon(
              key: const ValueKey('assistant_copy_client_id'),
              onPressed: () => copyText(context, id,
                  message: 'Client ID copied. Paste it in ${who.called}.'),
              icon: const Icon(Icons.copy_rounded, size: 20),
              label: const Text('Copy the Client ID'),
            ),
        ],
        [
          // What to do there comes before the line that says what is awaited
          ...copied.take(copied.length - 1),
          if (who.steps.isNotEmpty)
            TintPanel(
              key: const ValueKey('assistant_then'),
              icon: Icons.link_rounded,
              title: 'Then, in ${who.called}',
              children: [
                NumberedSteps(who.steps),
                if (who.clientId case final id?) RequestText(id),
              ],
            ),
          copied.last,
        ],
      );
    }
    return switch (who.way) {
      ConnectWay.message => _frame(
          1,
          title: 'Ask ${who.called} to connect itself',
          footer: [
            FilledButton.icon(
              key: const ValueKey('assistant_copy'),
              onPressed: () async {
                await _copy(connectMessage(who));
                await _flow.sent();
              },
              icon: const Icon(Icons.copy_rounded, size: 20),
              label: const Text('Copy the message'),
            ),
            ...computer,
          ],
          [
            _muted('Trippy wrote the message. You paste it in ${who.called}.'),
            _carry(who, 'the message', 'after you chose Allow'),
            RequestText(connectMessage(who)),
          ],
        ),
      ConnectWay.tool => _tool(who, waiting),
      _ => _frame(
          1,
          title: 'Connect ${who.name}',
          footer: [
            FilledButton.icon(
              key: const ValueKey('assistant_open_settings'),
              onPressed: () async {
                if (who.way == ConnectWay.paste) {
                  await _copy(McpTokenService.address);
                }
                await _flow.sent();
                if (who.open case final page?) {
                  await _openPage(page, who.opens, inBrowser: who.inBrowser);
                }
              },
              icon: Icon(
                  who.way == ConnectWay.paste
                      ? Icons.copy_rounded
                      : Icons.open_in_new_rounded,
                  size: 20),
              label: Text(who.way == ConnectWay.paste
                  ? 'Copy link and open ${who.opens}'
                      '${who.inBrowser && isPhone ? ' in browser' : ''}'
                  : 'Open ${who.opens}'),
            ),
            ...computer,
          ],
          [
            if (who.intro != null) RichLine(who.intro!),
            NumberedSteps(who.steps),
            if (who.way == ConnectWay.paste)
              const RequestText(McpTokenService.address),
            waiting,
            if (who.tip case (final title, final text)?)
              NoteBanner(
                  icon: Icons.smart_toy_outlined, title: title, text: text),
            if (who.note != null)
              Text(who.note!,
                  style: TideText.detail
                      .copyWith(color: context.tide.inkMuted)),
            if (who.otherwise case (final title, final text)?)
              TintPanel(
                icon: Icons.lightbulb_outline_rounded,
                title: title,
                children: [
                  Text(text),
                  OutlinedButton(
                    onPressed: () => _show(_Aside.pick),
                    child: const Text('Pick another one'),
                  ),
                ],
              ),
          ],
        ),
    };
  }

  Widget _tool(AssistantInfo who, Widget waiting) {
    void copied(String text) {
      _copy(text);
      _flow.sent();
      showMessage(context, 'Copied. Now paste it in your tool.');
    }

    final copy =
        Icon(Icons.copy_rounded, size: 20, color: context.tide.inkMuted);
    return _frame(
      1,
      title: 'Connect your coding tool',
      [
        RowBlock(children: [
          for (final (name, link) in who.links)
            RowEntry(
              icon: Icons.open_in_new_rounded,
              title: name,
              subtitle: 'Opens $name with Trippy filled in',
              onTap: () {
                _flow.sent();
                _openPage(link, name);
              },
            ),
        ]),
        const GroupTitle('In a terminal'),
        RowBlock(children: [
          for (final (name, command) in who.commands)
            RowEntry(
              icon: Icons.terminal_rounded,
              title: name,
              subtitle: command,
              end: copy,
              onTap: () => copied(command),
            ),
          RowEntry(
            icon: Icons.chat_bubble_outline_rounded,
            title: 'Others',
            subtitle: 'Copy a message for the agent',
            end: copy,
            onTap: () => copied(connectMessage()),
          ),
        ]),
        waiting,
        TextButton(
          key: const ValueKey('assistant_needs_key'),
          onPressed: () => AccessKeysScreen.open(context),
          child: const Text('My tool can\'t sign in'),
        ),
      ],
    );
  }

  Widget _stillWaiting(AssistantInfo who) {
    final email = ref.watch(authServiceProvider).currentUser?.email;
    return _frame(
      1,
      title: 'Still waiting for ${who.called}',
      [
        _muted('That\'s fine, it often takes a second try.'),
        RowBlock(children: [
          RowEntry(
            key: const ValueKey('assistant_try_again'),
            icon: Icons.refresh_rounded,
            title: 'Go through the steps again',
            subtitle: who.way == ConnectWay.message
                ? 'Copy the message and send it once more'
                : 'Trippy may be listed in ${who.opens} already, with Connect '
                    'beside it',
            onTap: () => _start(who),
          ),
          RowEntry(
            icon: Icons.person_outline_rounded,
            title: 'Did you allow another account?',
            subtitle: email == null || email.isEmpty
                ? null
                : 'You use Trippy as $email',
            end: const SizedBox.shrink(),
          ),
          if (isPhone)
            RowEntry(
              icon: Icons.computer_rounded,
              title: 'Do it on a computer',
              subtitle: 'Some assistants only offer this in a browser',
              onTap: () => _show(_Aside.computer),
            ),
          RowEntry(
            icon: Icons.smart_toy_outlined,
            title: 'Try another assistant',
            onTap: () => _show(_Aside.pick),
          ),
        ]),
        WaitingLine(
            'Waiting for ${who.called}. This page moves on by itself.'),
      ],
    );
  }

  Widget _computer(AssistantInfo who) => _frame(
        1,
        title: 'Open this on your computer',
        footer: [
          TextButton(
            onPressed: () => _show(null),
            child: const Text('Continue on this phone'),
          ),
        ],
        [
          RequestText(connectAddress.replaceFirst('https://', '')),
          _muted('Sign in with the same account there and pick '
              '${who.name}. This phone moves on by itself.'),
          const Center(child: QrPicture(connectAddress)),
          Center(
            child: OutlinedButton.icon(
              onPressed: () =>
                  copyText(context, connectAddress, message: 'Address copied'),
              icon: const Icon(Icons.copy_rounded, size: 20),
              label: const Text('Copy address'),
            ),
          ),
          WaitingLine(
              'Waiting for ${who.called}. This page moves on by itself.'),
        ],
      );

  Widget _connected(AssistantInfo who) => _frame(
        1,
        subtitle: 'Step 1 of 3 done',
        footer: [
          FilledButton(
            key: const ValueKey('assistant_test_trip'),
            onPressed: () => _flow.go(AssistantStage.trip),
            child: const Text('Plan a test trip'),
          ),
        ],
        [
          DoneMark(
              who.id == 'other' || who.id == 'coding'
                  ? 'Your assistant is connected'
                  : '${who.name} is connected',
              [
                ?sharedUse(who.name, ref.watch(assistantsProvider).value),
                'Now the fun part: let it plan a test trip while you watch.',
              ].join('. ')),
        ],
      );
}
