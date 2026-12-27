import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/repositories/trip_repository.dart';
import '../models/models.dart';
import '../services/offline/attachment_storage/attachment_storage_platform.dart';
import 'onboarding_providers.dart';
import 'trip_providers.dart';

/// What an invite code leads to, as far as somebody not in it yet can see
class InviteLookup {
  final String code;

  /// Null for a code of one trip, which shows nothing before joining
  final GroupInvitePreview? group;

  /// For one person: to a trip planned for them, or to coordinate a group
  final PersonalInvite? personal;

  const InviteLookup(this.code, this.group, [this.personal]);
}

/// Null when [code] leads nowhere. Throws without a connection: the group
/// lookup also shows that Trippy can reach its server for a trip code.
Future<InviteLookup?> lookUpInvite(TripRepository repo, String code) async {
  final group = await repo
      .getGroupInviteByCode(code)
      .timeout(const Duration(seconds: 15));
  if (!isGroupCode(code)) {
    final personal = await repo
        .getPersonalInvite(code)
        .timeout(const Duration(seconds: 15));
    return InviteLookup(code, null, personal);
  }
  return group == null || group.isDissolved ? null : InviteLookup(code, group);
}

/// A code somebody typed without a connection. Trippy looks it up once it is
/// back online, then opens it as if its link had been followed. Kept when the
/// app closes.
class WaitingInviteNotifier extends Notifier<String?> {
  static const storageKey = 'trippy_waiting_invite';
  Timer? _timer;
  AppLifecycleListener? _lifecycle;
  bool _checking = false;

  @override
  String? build() {
    ref.onDispose(_stop);
    _load();
    return null;
  }

  Future<void> _load() async {
    try {
      final bytes = await AttachmentStorage.create().getFileBytes(storageKey);
      if (bytes != null && ref.mounted && state == null) {
        _start(utf8.decode(bytes).trim());
        await check();
      }
    } catch (_) {}
  }

  void wait(String code) {
    _start(code);
    AttachmentStorage.create()
        .saveFile(storageKey, Uint8List.fromList(utf8.encode(code)))
        .catchError((_) => null);
  }

  void _start(String code) {
    state = code;
    _timer ??= Timer.periodic(const Duration(seconds: 30), (_) => check());
    _lifecycle ??= AppLifecycleListener(onResume: check);
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
    _lifecycle?.dispose();
    _lifecycle = null;
  }

  void cancel() {
    state = null;
    _stop();
    AttachmentStorage.create().deleteFile(storageKey).catchError((_) {});
  }

  Future<void> check() async {
    final code = state;
    if (code == null || _checking) return;
    _checking = true;
    try {
      await lookUpInvite(ref.read(tripRepositoryProvider), code);
      if (!ref.mounted || state != code) return;
      cancel();
      ref.read(pendingGroupInviteCodeProvider.notifier).open(code);
    } catch (_) {
      // Still offline
    } finally {
      _checking = false;
    }
  }
}

final waitingInviteProvider =
    NotifierProvider<WaitingInviteNotifier, String?>(WaitingInviteNotifier.new);
