import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/repositories/mock_trip_repository.dart';
import '../../state/allow_providers.dart';
import '../../state/confirm_providers.dart';
import '../../state/onboarding_providers.dart';
import '../../state/trip_providers.dart';
import '../common/app_nav_scaffold.dart';
import '../onboarding/allow_screen.dart';
import '../onboarding/confirm_access_screen.dart';
import '../onboarding/group_invite_landing_screen.dart';
import 'sign_in_screen.dart';

class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(tripRepositoryProvider);
    // In mock repository mode (such as test environments), proceed directly
    if (repo is MockTripRepository) {
      return const AppNavScaffold();
    }

    final authState = ref.watch(authStateChangesProvider);
    if (ref.watch(pendingAllowProvider) != null && !authState.isLoading) {
      return const AllowScreen();
    }
    if (ref.watch(pendingConfirmProvider) != null && !authState.isLoading) {
      return const ConfirmAccessScreen();
    }

    return authState.when(
      data: (user) {
        if (user != null) {
          return const AppNavScaffold();
        }
        final invite = ref.watch(pendingGroupInviteCodeProvider);
        return invite == null
            ? const SignInScreen()
            : GroupInviteLandingScreen(
                key: ValueKey(invite),
                inviteCode: invite,
              );
      },
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => SignInScreen(initialError: e.toString()),
    );
  }
}
