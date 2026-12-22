import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/sharing/share_text.dart';
import '../../state/onboarding_providers.dart';
import '../../state/trip_providers.dart';
import '../ui/ui.dart';

/// What people get: the link first, and the code for those who type it.
String inviteMessage(
    {required String title, required String code, String? from}) {
  final who = from == null || from.isEmpty
      ? 'You\'re invited'
      : '$from invites you';
  return '$who to plan "$title" together in Trippy: ${groupInviteLink(code)}'
      '\n\nOr open Trippy, choose Join with a code, and enter $code.';
}

/// The first name of whoever shares, as the others know them.
String? sharerName(BuildContext context) {
  User? user;
  try {
    user = ProviderScope.containerOf(context, listen: false)
        .read(authServiceProvider)
        .currentUser;
  } catch (_) {
    // No sign-in service, such as in tests
  }
  final name = user == null || user.isAnonymous
      ? ''
      : (user.displayName ?? '').trim();
  return name.isEmpty ? null : name.split(' ').first;
}

/// Opens the share menu with the invitation, or copies it where there is none.
Future<void> shareInvite(BuildContext context,
    {required String title, required String code}) async {
  final text = inviteMessage(title: title, code: code, from: sharerName(context));
  if (await shareText(text, subject: 'Join "$title" in Trippy')) return;
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) {
    showMessage(context, 'Invitation copied. Paste it into a message.');
  }
}
