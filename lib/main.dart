import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/theme/app_theme.dart';
import 'firebase_options.dart';
import 'services/auth/apple_page.dart';
import 'services/auth/auth_service.dart';
import 'state/display_providers.dart';
import 'state/guided_tour_providers.dart';
import 'state/onboarding_providers.dart';
import 'views/auth/auth_gate.dart';
import 'views/onboarding/guided_tour.dart';

void main() async {
  // Before anything reads the address: it shows the page again that the user
  // left to sign in with Apple
  final apple = kIsWeb ? const ApplePage().takeAnswer() : null;
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Enable offline persistence across mobile and web platforms
  try {
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
    );
  } catch (_) {}
  if (apple != null) await AuthService().finishApple(apple);
  runApp(
    const ProviderScope(
      child: TrippyApp(),
    ),
  );
}

class TrippyApp extends ConsumerStatefulWidget {
  const TrippyApp({super.key});

  @override
  ConsumerState<TrippyApp> createState() => _TrippyAppState();
}

class _TrippyAppState extends ConsumerState<TrippyApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  static Route<void> _home() =>
      MaterialPageRoute<void>(builder: (_) => const AuthGate());

  /// An invite link was tapped while the app was already running.
  @override
  Future<bool> didPushRouteInformation(RouteInformation route) async {
    final code = inviteCodeFromUri(route.uri);
    if (code == null) return false;
    ref.read(pendingGroupInviteCodeProvider.notifier).open(code);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(guidedTourProvider)) return const GuidedTourApp();
    return MaterialApp(
      title: 'Trippy',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ref.watch(themeModeProvider),
      // The address the app was opened with is read by
      // pendingGroupInviteCodeProvider; it is not a screen of its own.
      onGenerateInitialRoutes: (_) => [_home()],
      onGenerateRoute: (_) => _home(),
    );
  }
}
