import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/offline/attachment_storage/attachment_storage_platform.dart';

/// A choice that is remembered on this device and not synced.
abstract class DeviceChoiceNotifier<T> extends Notifier<T> {
  String get storageKey;
  T get initial;
  T? decode(String stored);

  /// Null forgets the choice.
  String? encode(T value);

  bool _chosen = false;

  @override
  T build() {
    _load();
    return initial;
  }

  Future<void> _load() async {
    try {
      final bytes =
          await AttachmentStorage.create().getFileBytes(storageKey);
      if (bytes == null || _chosen || !ref.mounted) return;
      state = decode(utf8.decode(bytes)) ?? initial;
    } catch (_) {
      // Stays as it is without storage
    }
  }

  Future<void> choose(T value) async {
    _chosen = true;
    state = value;
    await store();
  }

  /// Also used to write the choice again after the storage was emptied.
  Future<void> store() async {
    try {
      final storage = AttachmentStorage.create();
      final text = encode(state);
      if (text == null) {
        await storage.deleteFile(storageKey);
      } else {
        await storage.saveFile(
            storageKey, Uint8List.fromList(utf8.encode(text)));
      }
    } catch (_) {
      // Holds until the app is closed
    }
  }
}

/// Light, dark, or as the device is set.
class ThemeModeNotifier extends DeviceChoiceNotifier<ThemeMode> {
  @override
  String get storageKey => 'trippy_theme_mode';
  @override
  ThemeMode get initial => ThemeMode.system;
  @override
  ThemeMode? decode(String stored) => ThemeMode.values.asNameMap()[stored];
  @override
  String? encode(ThemeMode value) =>
      value == ThemeMode.system ? null : value.name;
}

final themeModeProvider =
    NotifierProvider<ThemeModeNotifier, ThemeMode>(ThemeModeNotifier.new);

/// Whether trip headers show the picture. Without it they are the plain header.
class TripPictureShownNotifier extends DeviceChoiceNotifier<bool> {
  @override
  String get storageKey => 'trippy_trip_picture_hidden';
  @override
  bool get initial => true;
  @override
  bool decode(String stored) => stored != 'hidden';
  @override
  String? encode(bool value) => value ? null : 'hidden';
}

final tripPictureShownProvider =
    NotifierProvider<TripPictureShownNotifier, bool>(
        TripPictureShownNotifier.new);
