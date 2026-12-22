import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:pasteboard/pasteboard.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/offline/attachment_cache_service.dart';
import '../../views/common/document_viewer.dart';
import 'attachment_picker/attachment_picker.dart';

/// Why a file was not uploaded, in words for the user.
class AttachmentUploadException implements Exception {
  final String message;
  final String? fileName;
  const AttachmentUploadException(this.message, [this.fileName]);

  factory AttachmentUploadException.from(Object error) {
    final code = error is FirebaseException ? error.code : '';
    return AttachmentUploadException(switch (code) {
      'unauthorized' || 'permission-denied' =>
        'You are not allowed to add this file to this trip.',
      'unauthenticated' => 'Sign in to add files.',
      'quota-exceeded' => 'The file storage is full.',
      _ => 'The file could not be uploaded. Check your connection and try '
            'again.',
    });
  }

  @override
  String toString() => message;
}

/// Helper to pick files, paste images from the clipboard, and upload them
/// to Firebase Storage.
class AttachmentUploadHelper {
  /// Stands in for choosing and uploading a file, in tests and with the sample
  /// trip of the tour.
  static Future<String?> Function()? uploadOverride;

  /// Takes the place of the upload itself in tests.
  @visibleForTesting
  static Future<String> Function(Uint8List bytes)? storeOverride;

  /// Picks a file from the device and uploads it to Firebase Storage.
  /// Returns the download URL, or null if cancelled.
  /// Throws [AttachmentUploadException] if it was not uploaded.
  static Future<String?> pickAndUploadFile({
    String? tripId,
    bool photo = false,
  }) async {
    if (uploadOverride case final override?) return override();
    final picked = await pickAttachmentFilePlatform(photo: photo);
    if (picked == null) return null;
    try {
      return await uploadBytes(
        bytes: picked.bytes,
        fileName: picked.name,
        tripId: tripId,
      );
    } on AttachmentUploadException catch (e) {
      throw AttachmentUploadException(e.message, picked.name);
    }
  }

  /// Reads image bytes from system clipboard and uploads them to Firebase Storage.
  /// Returns the download URL, or null if no image was found.
  /// Throws [AttachmentUploadException] if it was not uploaded.
  static Future<String?> pasteAndUploadImage({
    String? tripId,
  }) async {
    if (uploadOverride case final override?) return override();
    Uint8List? imageBytes;
    try {
      imageBytes = await Pasteboard.image;
    } catch (e) {
      debugPrint('Error reading image from pasteboard: $e');
    }
    if (imageBytes == null || imageBytes.isEmpty) return null;
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    return uploadBytes(
      bytes: imageBytes,
      fileName: 'clipboard_image_$timestamp.png',
      tripId: tripId,
    );
  }

  /// Uploads raw bytes to Firebase Storage under `trips/{tripId}/attachments/{fileName}`.
  /// Throws [AttachmentUploadException] if it was not uploaded.
  static Future<String> uploadBytes({
    required Uint8List bytes,
    required String fileName,
    String? tripId,
  }) async {
    if (storeOverride case final store?) return store(bytes);
    if (await uploadOverride?.call() case final url?) return url;
    // Storage rules refuse both.
    if (bytes.isEmpty) {
      throw const AttachmentUploadException('This file is empty. Choose another one.');
    }
    if (bytes.length >= 25 * 1024 * 1024) {
      throw const AttachmentUploadException(
          'Files must be under 25 MB. Make it smaller, or add a link to it.');
    }
    try {
      final sanitizedName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final storagePath = (tripId != null && tripId.isNotEmpty)
          ? 'trips/$tripId/attachments/${timestamp}_$sanitizedName'
          : 'attachments/${timestamp}_$sanitizedName';

      final ref = FirebaseStorage.instance.ref().child(storagePath);

      String contentType = 'application/octet-stream';
      final lower = fileName.toLowerCase();
      if (lower.endsWith('.png')) {
        contentType = 'image/png';
      } else if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) {
        contentType = 'image/jpeg';
      } else if (lower.endsWith('.pdf')) {
        contentType = 'application/pdf';
      } else if (lower.endsWith('.webp')) {
        contentType = 'image/webp';
      }

      final metadata = SettableMetadata(
        contentType: contentType,
        // Who may read a file that does not belong to a trip yet.
        customMetadata: {'owner': ?FirebaseAuth.instance.currentUser?.uid},
      );
      final uploadTask = await ref.putData(bytes, metadata);
      final downloadUrl = await uploadTask.ref.getDownloadURL();

      // Immediately cache bytes locally for zero-latency offline access
      try {
        final cache = AttachmentCacheService();
        await cache.cacheBytesDirectly(downloadUrl, bytes, fileName: fileName);
      } catch (_) {}

      return downloadUrl;
    } catch (e) {
      debugPrint('Firebase Storage upload failed: $e');
      throw AttachmentUploadException.from(e);
    }
  }

  /// Extracts the friendly name if encoded in format "Friendly Name|url_or_path",
  /// or null if no custom friendly name was set.
  static String? extractFriendlyName(String raw) {
    final idx = raw.indexOf('|');
    if (idx != -1) {
      final name = raw.substring(0, idx).trim();
      if (name.isNotEmpty) return name;
    }
    return null;
  }

  /// Extracts the target URL or path from format "Friendly Name|url_or_path" or raw.
  static String extractUrlOrPath(String raw) {
    final idx = raw.indexOf('|');
    if (idx != -1) {
      return raw.substring(idx + 1).trim();
    }
    return raw.trim();
  }

  /// Encodes a friendly name and URL or path into a single string.
  /// If [friendlyName] is null or empty, returns just [urlOrPath].
  static String encodeNamedEntry({
    required String urlOrPath,
    String? friendlyName,
  }) {
    final cleanPath = urlOrPath.trim();
    final cleanName = friendlyName?.trim();
    if (cleanName != null && cleanName.isNotEmpty) {
      return '$cleanName|$cleanPath';
    }
    return cleanPath;
  }

  /// Formats an attachment URL or string for clean presentation in chips.
  /// Displays the friendly name if set, otherwise formatted filename/URL label.
  static String formatAttachmentLabel(String attachment) {
    final friendlyName = extractFriendlyName(attachment);
    if (friendlyName != null) return friendlyName;

    final target = extractUrlOrPath(attachment);
    if (!target.startsWith('http://') && !target.startsWith('https://')) {
      return target;
    }
    try {
      final uri = Uri.parse(target);
      final segment =
          uri.pathSegments.isNotEmpty ? uri.pathSegments.last : target;
      final decoded = Uri.decodeComponent(segment);
      final lastSlash = decoded.lastIndexOf('/');
      final fileNameOnly =
          lastSlash != -1 ? decoded.substring(lastSlash + 1) : decoded;
      // Remove any timestamp prefix like "1728000000_"
      final cleanName = fileNameOnly.replaceFirst(RegExp(r'^\d+_'), '');
      if (cleanName.isNotEmpty) {
        return cleanName;
      }
    } catch (_) {}
    return 'Attachment';
  }

  /// Formats a link for clean presentation in chips and lists.
  /// Displays the friendly name if set, otherwise a clean host name (e.g. 'agoda.com')
  /// instead of a verbose full URL.
  static String formatLinkLabel(String link) {
    final friendlyName = extractFriendlyName(link);
    if (friendlyName != null && friendlyName.isNotEmpty) return friendlyName;
    final target = extractUrlOrPath(link);
    try {
      final uri = Uri.tryParse(target);
      if (uri != null && uri.host.isNotEmpty) {
        var host = uri.host.toLowerCase();
        if (host.startsWith('www.')) {
          host = host.substring(4);
        }
        return host;
      }
    } catch (_) {}
    return target;
  }

  /// Opens an external web link in the default browser.
  static Future<bool> openLink(String raw) async {
    final target = extractUrlOrPath(raw);
    if (!isUrl(target)) return false;
    try {
      final uri = Uri.parse(target);
      if (await canLaunchUrl(uri)) {
        return await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      debugPrint('Error launching url: $e');
    }
    return false;
  }

  /// Checks if the attachment or link target is a URL.
  static bool isUrl(String raw) {
    final target = extractUrlOrPath(raw);
    return target.startsWith('http://') || target.startsWith('https://');
  }

  /// Opens an attachment or link if it is a URL, optionally showing the in-app preview dialog.
  static Future<bool> openAttachment(String raw, [BuildContext? context]) async {
    final target = extractUrlOrPath(raw);
    if (!isUrl(target)) return false;

    // 1. If context is provided, open the rich interactive preview dialog with zoom & offline support
    if (context != null && context.mounted) {
      await DocumentViewerScreen.open(context, [ViewedDocument(raw)]);
      return true;
    }

    // 2. Check if a local cached file exists on disk (native platforms)
    try {
      final cache = AttachmentCacheService();
      final localPath = await cache.getCachedFilePath(target);
      if (localPath != null && !kIsWeb) {
        final uri = Uri.file(localPath);
        if (await canLaunchUrl(uri)) {
          return await launchUrl(uri);
        }
      }
    } catch (_) {}

    // 3. Fallback to launching external URL
    try {
      final uri = Uri.parse(target);
      if (await canLaunchUrl(uri)) {
        return await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {}
    return false;
  }
}
