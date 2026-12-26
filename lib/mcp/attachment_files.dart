import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'trippy_sign_in.dart';

/// Storage rules refuse larger files from the app, so they are the limit here.
const maxFileBytes = 25 * 1024 * 1024;

/// Why a file was not added, in words for the assistant.
class FileProblem implements Exception {
  final String text;
  const FileProblem(this.text);

  @override
  String toString() => text;
}

/// A file that was checked and can be stored
typedef CheckedFile = ({Uint8List bytes, String name, String mimeType});

const _extensions = {
  'image/png': ['.png'],
  'image/jpeg': ['.jpg', '.jpeg'],
  'image/gif': ['.gif'],
  'image/webp': ['.webp'],
  'image/heic': ['.heic', '.heif'],
  'application/pdf': ['.pdf'],
};

/// Decodes what an assistant wrote as base64, with or without `data:` before it.
Uint8List decodeFile(String text) {
  var data = text.trim();
  if (data.startsWith('data:')) data = data.substring(data.indexOf(',') + 1);
  try {
    return base64.decode(
      base64.normalize(data.replaceAll(RegExp(r'\s'), '')),
    );
  } on FormatException {
    throw const FileProblem(
      'The data is not valid base64. Encode the file with a program instead of '
      'writing it out, or use fileUrl or trippy_create_upload_link.',
    );
  }
}

/// Finds out what the file is from its content, because names and types that
/// come with a file can be wrong. The app chooses how to show a file by the
/// ending of its name, so that is corrected.
///
/// [wasWritten] is for data that an AI model may have copied, where a single
/// wrong character damages the file.
CheckedFile checkFile(
  Uint8List bytes, {
  String? name,
  bool wasWritten = false,
}) {
  if (bytes.isEmpty) throw const FileProblem('The file is empty.');
  if (bytes.length >= maxFileBytes) {
    throw const FileProblem('Files must be under 25 MB.');
  }
  final type = _typeOf(bytes);
  if (type == null) {
    final start = utf8
        .decode(bytes.sublist(0, bytes.length.clamp(0, 1024)),
            allowMalformed: true)
        .trimLeft()
        .toLowerCase();
    if (start.startsWith('<!doctype html') || start.startsWith('<html')) {
      throw const FileProblem(
        'This is a web page, not a file. It may be a sign-in page: download '
        'the file itself, and use trippy_create_upload_link to add it.',
      );
    }
    if (start.contains('<svg')) {
      throw const FileProblem(
        'Trippy cannot show SVG pictures. Convert it to PNG first.',
      );
    }
  }
  if (wasWritten && !_isComplete(bytes, type)) {
    throw const FileProblem(
      'The file is damaged or not complete. Encode it with a program instead '
      'of writing it out, or use fileUrl or trippy_create_upload_link.',
    );
  }

  var clean = (name ?? '')
      .split(RegExp(r'[/\\]'))
      .last
      .replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_')
      .replaceFirst(RegExp(r'^\.+'), '');
  final dot = clean.lastIndexOf('.');
  var ending = dot > 0 && clean.length - dot <= 6 ? clean.substring(dot) : '';
  var stem = clean.substring(0, clean.length - ending.length);
  if (type == null) {
    if (_extensions.values.any((e) => e.contains(ending.toLowerCase()))) {
      throw FileProblem('The content is not a valid $ending file.');
    }
  } else if (!_extensions[type]!.contains(ending.toLowerCase())) {
    ending = _extensions[type]!.first;
    stem = clean;
  }
  if (stem.isEmpty) stem = 'file';
  if (stem.length > 80) stem = stem.substring(0, 80);
  return (
    bytes: bytes,
    name: '$stem$ending',
    mimeType: type ?? 'application/octet-stream',
  );
}

String? _typeOf(Uint8List b) {
  bool at(int offset, List<int> expected) {
    if (b.length < offset + expected.length) return false;
    for (var i = 0; i < expected.length; i++) {
      if (b[offset + i] != expected[i]) return false;
    }
    return true;
  }

  if (at(0, _pngStart)) return 'image/png';
  if (at(0, const [0xff, 0xd8, 0xff])) return 'image/jpeg';
  if (at(0, ascii.encode('GIF8'))) return 'image/gif';
  if (at(0, ascii.encode('RIFF')) && at(8, ascii.encode('WEBP'))) {
    return 'image/webp';
  }
  if (at(4, ascii.encode('ftyp')) &&
      ['heic', 'heix', 'hevc', 'mif1'].any((x) => at(8, ascii.encode(x)))) {
    return 'image/heic';
  }
  // Some programs write a few bytes before the start
  final start = latin1.decode(b.sublist(0, b.length.clamp(0, 1024)));
  return start.contains('%PDF-') ? 'application/pdf' : null;
}

const _pngStart = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];

bool _isComplete(Uint8List b, String? type) {
  String end() => latin1.decode(b.sublist((b.length - 2048).clamp(0, b.length)));
  return switch (type) {
    'image/png' => _isCompletePng(b),
    'image/jpeg' => end().contains('\xff\xd9'),
    'application/pdf' => end().contains('%%EOF'),
    _ => true,
  };
}

/// PNG holds a checksum for each of its parts
bool _isCompletePng(Uint8List b) {
  final view = ByteData.sublistView(b);
  var at = _pngStart.length;
  while (at + 12 <= b.length) {
    final crcAt = at + 8 + view.getUint32(at);
    if (crcAt + 4 > b.length) return false;
    var crc = 0xffffffff;
    for (var i = at + 4; i < crcAt; i++) {
      crc ^= b[i];
      for (var bit = 0; bit < 8; bit++) {
        crc = crc & 1 == 1 ? (crc >> 1) ^ 0xedb88320 : crc >> 1;
      }
    }
    if (crc ^ 0xffffffff != view.getUint32(crcAt)) return false;
    if (latin1.decode(b.sublist(at + 4, at + 8)) == 'IEND') return true;
    at = crcAt + 4;
  }
  return false;
}

/// Downloads a file from a public address. The address comes from outside, so
/// every step on the way is checked not to reach inside the server's network.
Future<Uint8List> downloadPublicFile(Uri address) async {
  final client = publicOnlyClient(const Duration(seconds: 5));
  try {
    return await () async {
      var next = address;
      for (var hops = 0; hops < 6; hops++) {
        if (next.scheme != 'https' || next.host.isEmpty) {
          throw const FileProblem('The address of the file must use https.');
        }
        final request = await client.getUrl(next);
        request.followRedirects = false;
        final response = await request.close();
        final to = response.headers.value(HttpHeaders.locationHeader);
        if (response.isRedirect && to != null) {
          await response.drain<void>();
          next = next.resolve(to);
          continue;
        }
        if (response.statusCode != HttpStatus.ok) {
          throw FileProblem(
            'The address answered with status ${response.statusCode}. It must '
            'open without signing in. If you have the file, use '
            'trippy_create_upload_link.',
          );
        }
        return await readBytes(response, maxFileBytes);
      }
      throw const FileProblem('The address forwards too often.');
    }()
        .timeout(const Duration(seconds: 40));
  } on FileProblem {
    rethrow;
  } on TooLong {
    throw const FileProblem('Files must be under 25 MB.');
  } catch (e) {
    stderr.writeln('A file could not be downloaded: ${e.runtimeType}');
    throw const FileProblem(
      'The file could not be downloaded from this address. If you have the '
      'file, use trippy_create_upload_link.',
    );
  } finally {
    client.close(force: true);
  }
}
