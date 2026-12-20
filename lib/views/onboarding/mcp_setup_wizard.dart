import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_colors.dart';
import '../../state/onboarding_providers.dart';
import '../../state/trip_providers.dart';

const _server = McpTokenService.serverUrl;

/// An assistant the wizard has instructions for.
enum AiAssistant {
  chatGpt(
    'ChatGPT',
    steps: [
      'Open ChatGPT on the web, then Settings, then Apps & Connectors.',
      'Under Advanced settings, turn on Developer mode. Some plans do not '
          'have it.',
      'Choose Create, name it Trippy, paste your link as the server URL and '
          'pick No authentication.',
    ],
    gmail: 'In Apps & Connectors, also connect Gmail.',
  ),
  gemini(
    'Gemini',
    steps: [
      'Trippy connects to Gemini CLI. The Gemini website and phone app do not '
          'take other connections yet.',
      'Paste the command below into your terminal.',
      'Start gemini and type /mcp to see Trippy in the list.',
    ],
    gmail: 'Add the Google Workspace extension to Gemini CLI so it can read '
        'your Gmail.',
  ),
  claude(
    'Claude',
    steps: [
      'Open Claude on the web or desktop, then Settings, then Connectors.',
      'Choose Add custom connector and name it Trippy.',
      'Paste your link as the server URL and choose Add. It then works in the '
          'phone app too.',
    ],
    gmail: 'On the same Connectors page, also connect Gmail.',
  ),
  grok(
    'Grok',
    steps: [
      'Open Grok on the web, then Settings, then Connectors.',
      'Add a custom connector and name it Trippy.',
      'Paste your link as the server URL and save.',
    ],
    gmail: 'If your Grok plan offers a Gmail connector, connect it on the same '
        'page.',
  ),
  editor(
    'Antigravity / Cursor',
    steps: [
      'Open the MCP settings of your editor and edit its JSON file: '
          'mcp_config.json in Antigravity, mcp.json in Cursor.',
      'Paste the settings below. If the file already lists servers, add only '
          'the "trippy" part.',
      'Save the file and refresh the server list.',
    ],
    gmail: 'You can add a Gmail MCP server to the same file.',
  ),
  other(
    'Another assistant',
    steps: [
      'Find where your assistant adds an MCP server, sometimes called a '
          'connector or a tool.',
      'Paste your link as the server URL, with Streamable HTTP as the type.',
      'If it only supports SSE, replace /mcp with /sse in the link.',
    ],
    gmail: 'If your assistant can connect to Gmail, turn that on too.',
  );

  const AiAssistant(this.label, {required this.steps, required this.gmail});

  final String label;
  final List<String> steps;
  final String gmail;

  /// What the user copies, with their token in it.
  String setupText(String token) {
    final url = '$_server/mcp?key=$token';
    return switch (this) {
      gemini => 'gemini mcp add --transport http trippy "$url"',
      // Antigravity reads serverUrl and Cursor url; each ignores the other.
      editor => '{\n  "mcpServers": {\n    "trippy": {\n'
          '      "url": "$url",\n      "serverUrl": "$url"\n    }\n  }\n}',
      _ => url,
    };
  }

  String get copyLabel => switch (this) {
        gemini => 'Copy command',
        editor => 'Copy settings',
        _ => 'Copy link',
      };
}

/// Connects an AI assistant to Trippy step by step, and notices by itself when
/// it works.
class McpSetupWizard extends ConsumerStatefulWidget {
  const McpSetupWizard({super.key});

  static Future<void> show(BuildContext context) => showDialog<void>(
        context: context,
        // A stray tap would lose the link, which cannot be shown again.
        barrierDismissible: false,
        builder: (_) => const McpSetupWizard(),
      );

  static const testPrompt = 'Check my Trippy connection by listing my trips.';
  static const gmailPrompt =
      'Search my Gmail for upcoming flight and hotel confirmations and add '
      'them to my Trippy trip.';

  @override
  ConsumerState<McpSetupWizard> createState() => _McpSetupWizardState();
}

class _McpSetupWizardState extends ConsumerState<McpSetupWizard> {
  int _step = 0;
  AiAssistant? _assistant;
  McpAccessToken? _token;
  bool _creating = false;
  String? _error;
  bool _verified = false;
  bool _lostConnection = false;
  StreamSubscription<bool>? _usage;

  @override
  void dispose() {
    _usage?.cancel();
    super.dispose();
  }

  Future<void> _create() async {
    final assistant = _assistant!;
    setState(() {
      _creating = true;
      _error = null;
    });
    try {
      final month = DateFormat('MMM yyyy').format(DateTime.now());
      final token = await ref.read(mcpTokenServiceProvider).create(
            userId: ref.read(currentUserIdProvider),
            userEmail: ref.read(authStateChangesProvider).value?.email,
            name: '${assistant.label} Setup ($month)',
          );
      if (!mounted) return;
      setState(() {
        _token = token;
        _creating = false;
      });
      _listen();
    } catch (e) {
      debugPrint('Could not create a token: $e');
      if (!mounted) return;
      setState(() {
        _creating = false;
        _error = 'Your link could not be created. Check that you are online, '
            'then try again.';
      });
    }
  }

  void _listen() {
    _usage?.cancel();
    setState(() => _lostConnection = false);
    _usage =
        ref.read(mcpTokenServiceProvider).watchUsed(_token!.hash).listen(
      (used) {
        if (!used || !mounted || _verified) return;
        setState(() {
          _verified = true;
          _step = 2;
        });
      },
      onError: (_) {
        if (mounted) setState(() => _lostConnection = true);
      },
    );
  }

  void _copy(String text, String confirmation) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(confirmation)));
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.sizeOf(context).width < 600;
    return Dialog(
      key: const ValueKey('mcp_setup_wizard'),
      insetPadding:
          EdgeInsets.symmetric(horizontal: isMobile ? 12 : 40, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: isMobile ? double.infinity : 560),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 10, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Connect your AI assistant',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Step ${_step + 1} of 3',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('mcp_wizard_close'),
                    tooltip: 'Close',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            LinearProgressIndicator(value: (_step + 1) / 3, minHeight: 3),
            Flexible(
              child: SingleChildScrollView(
                key: ValueKey('mcp_wizard_step_$_step'),
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: switch (_step) {
                    0 => _chooseAssistant(),
                    1 => _connect(),
                    _ => _test(),
                  },
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  if (_step > 0 && !_verified)
                    TextButton(
                      onPressed:
                          _creating ? null : () => setState(() => _step--),
                      child: const Text('Back'),
                    ),
                  const Spacer(),
                  if (_step < 2)
                    FilledButton(
                      key: const ValueKey('mcp_wizard_next'),
                      onPressed:
                          (_step == 0 ? _assistant != null : _token != null)
                              ? () => setState(() => _step++)
                              : null,
                      child: const Text('Next'),
                    )
                  else
                    FilledButton(
                      key: const ValueKey('mcp_wizard_done'),
                      onPressed: () => Navigator.pop(context),
                      child: Text(_verified ? 'Done' : 'Finish later'),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _chooseAssistant() => [
        const Text('Which assistant do you use?',
            style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        for (final assistant in AiAssistant.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              key: ValueKey('assistant_${assistant.name}'),
              dense: true,
              selected: _assistant == assistant,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: _assistant == assistant
                      ? AppColors.primary
                      : Colors.grey.shade300,
                  width: _assistant == assistant ? 1.5 : 1,
                ),
              ),
              title: Text(assistant.label,
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w600)),
              trailing: _assistant == assistant
                  ? const Icon(Icons.check_circle_rounded,
                      color: AppColors.primary)
                  : null,
              onTap: () => setState(() => _assistant = assistant),
            ),
          ),
      ];

  List<Widget> _connect() {
    final assistant = _assistant!;
    final token = _token;
    if (token == null) {
      return [
        Text(
          'First, create a private link that lets ${assistant.label} see and '
          'change your trips.',
        ),
        const SizedBox(height: 16),
        if (_error != null) ...[
          Text(_error!, style: TextStyle(color: Colors.red.shade700)),
          const SizedBox(height: 12),
        ],
        FilledButton.icon(
          key: const ValueKey('mcp_wizard_create'),
          onPressed: _creating ? null : _create,
          icon: _creating
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.link_rounded, size: 18),
          label: const Text('Create my link'),
        ),
      ];
    }
    final text = assistant.setupText(token.token);
    return [
      for (final (i, step) in assistant.steps.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 11,
                backgroundColor: AppColors.primaryContainer,
                child: Text(
                  '${i + 1}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(step, style: const TextStyle(fontSize: 14))),
            ],
          ),
        ),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.grey.shade100,
          borderRadius: BorderRadius.circular(10),
        ),
        child: SelectableText(
          text,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
        ),
      ),
      const SizedBox(height: 8),
      FilledButton.icon(
        key: const ValueKey('mcp_wizard_copy'),
        onPressed: () => _copy(text, 'Copied'),
        icon: const Icon(Icons.copy_rounded, size: 18),
        label: Text(assistant.copyLabel),
      ),
      const SizedBox(height: 8),
      const Text(
        'Keep this private: anybody who has it can see and change your trips. '
        'You can remove it in Settings at any time.',
        style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
      ),
      const SizedBox(height: 14),
      _tip(
        'Recommended: connect Gmail as well',
        '${assistant.gmail} It can then find your flight and hotel '
            'confirmations and add them to your trip.',
      ),
    ];
  }

  Widget _tip(String title, String text) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.primaryContainer.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.mail_outline_rounded,
                size: 20, color: AppColors.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(text, style: const TextStyle(fontSize: 13)),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _prompt(String key, String text) => Container(
        padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
        decoration: BoxDecoration(
          color: Colors.grey.shade100,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Expanded(child: Text(text, style: const TextStyle(fontSize: 14))),
            IconButton(
              key: ValueKey(key),
              tooltip: 'Copy',
              icon: const Icon(Icons.copy_rounded, size: 18),
              onPressed: () => _copy(text, 'Copied'),
            ),
          ],
        ),
      );

  List<Widget> _test() {
    final name = _assistant!.label;
    if (_verified) {
      return [
        const Icon(Icons.check_circle_rounded,
            key: ValueKey('mcp_wizard_verified'),
            size: 56,
            color: Color(0xFF16A34A)),
        const SizedBox(height: 10),
        const Text(
          'Connection Verified!',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text('$name can now help with your trips.',
            textAlign: TextAlign.center),
        const SizedBox(height: 20),
        const Text('If you connected Gmail, try this next:',
            style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        _prompt('mcp_wizard_copy_gmail', McpSetupWizard.gmailPrompt),
      ];
    }
    return [
      Text('Send this to $name:',
          style: const TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      _prompt('mcp_wizard_copy_prompt', McpSetupWizard.testPrompt),
      const SizedBox(height: 20),
      if (_lostConnection) ...[
        const Text('Trippy lost its connection and cannot check right now.'),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: _listen,
          child: const Text('Check again'),
        ),
      ] else
        const Row(
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Waiting for your assistant. This changes by itself once it '
                'reaches Trippy.',
                style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
              ),
            ),
          ],
        ),
    ];
  }
}
