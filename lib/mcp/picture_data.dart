import 'dart:typed_data';

/// Removes what cameras and phones write into a picture besides the picture:
/// where and when it was taken, with which device, and small copies of it.
/// Only how it must be turned stays. [bytes] of other types stay as they are.
Uint8List withoutPictureData(Uint8List bytes, String mimeType) =>
    switch (mimeType) {
      'image/jpeg' => _jpeg(bytes),
      'image/png' => _png(bytes),
      'image/webp' => _webp(bytes),
      'image/heic' => _heic(bytes),
      _ => bytes,
    };

/// The picture is not built as its type says, so nothing can be removed
class UnreadablePicture implements Exception {}

Uint8List _guard(Uint8List Function() clean) {
  try {
    return clean();
  } on RangeError {
    throw UnreadablePicture();
  }
}

String _text(Uint8List b, int at, int length) =>
    String.fromCharCodes(b, at, at + length);

Uint8List _jpeg(Uint8List b) => _guard(() {
      final out = BytesBuilder()..add([0xff, 0xd8]);
      var turned = 1;
      final kept = BytesBuilder();
      var at = 2;
      while (true) {
        if (b[at] != 0xff) throw UnreadablePicture();
        final marker = b[at + 1];
        if (marker == 0xff) {
          at++;
          continue;
        }
        // Anything after the end is another picture or data of the device
        if (marker == 0xd9) break;
        final end = at + 2 + (b[at + 2] << 8 | b[at + 3]);
        if (end > b.length) throw UnreadablePicture();
        final isExif = marker == 0xe1 && _text(b, at + 4, 4) == 'Exif';
        if (isExif) turned = _orientation(b, at + 10, end) ?? turned;
        final isColorProfile =
            marker == 0xe2 && _text(b, at + 4, 11) == 'ICC_PROFILE';
        final isAppData = marker >= 0xe0 && marker <= 0xef || marker == 0xfe;
        // 0xee says how colors are stored
        if (!isAppData || isColorProfile || marker == 0xee) {
          kept.add(b.sublist(at, end));
        }
        at = end;
        if (marker != 0xda) continue;
        // The picture itself, until the next marker
        final start = at;
        while (at + 1 < b.length &&
            (b[at] != 0xff ||
                b[at + 1] == 0 ||
                b[at + 1] >= 0xd0 && b[at + 1] <= 0xd7)) {
          at++;
        }
        if (at + 1 >= b.length) {
          // Cut off, which programs still show
          kept.add(b.sublist(start));
          break;
        }
        kept.add(b.sublist(start, at));
      }
      if (turned != 1) out.add(_exifWith(turned));
      out
        ..add(kept.takeBytes())
        ..add([0xff, 0xd9]);
      return out.takeBytes();
    });

/// How the picture must be turned, from the tags that start at [tiff]
int? _orientation(Uint8List b, int tiff, int end) {
  if (tiff + 8 > end) return null;
  final data = ByteData.sublistView(b, tiff, end);
  final order = switch (_text(b, tiff, 2)) {
    'II' => Endian.little,
    'MM' => Endian.big,
    _ => null,
  };
  if (order == null) return null;
  final first = data.getUint32(4, order);
  if (first + 2 > data.lengthInBytes) return null;
  final count = data.getUint16(first, order);
  for (var i = 0; i < count; i++) {
    final tag = first + 2 + i * 12;
    if (tag + 12 > data.lengthInBytes) return null;
    if (data.getUint16(tag, order) == 0x112) {
      final value = data.getUint16(tag + 8, order);
      return value >= 1 && value <= 8 ? value : null;
    }
  }
  return null;
}

List<int> _exifWith(int orientation) => [
      0xff, 0xe1, 0, 34, ...'Exif'.codeUnits, 0, 0, //
      ...'MM'.codeUnits, 0, 42, 0, 0, 0, 8, 0, 1,
      0x01, 0x12, 0, 3, 0, 0, 0, 1, 0, orientation, 0, 0, 0, 0, 0, 0,
    ];

Uint8List _png(Uint8List b) => _guard(() {
      const removed = {'eXIf', 'tEXt', 'zTXt', 'iTXt', 'tIME'};
      final view = ByteData.sublistView(b);
      final out = BytesBuilder()..add(b.sublist(0, 8));
      var at = 8;
      while (true) {
        final type = _text(b, at + 4, 4);
        final end = at + 12 + view.getUint32(at);
        if (!removed.contains(type)) out.add(b.sublist(at, end));
        if (type == 'IEND') return out.takeBytes();
        at = end;
      }
    });

Uint8List _webp(Uint8List b) => _guard(() {
      final view = ByteData.sublistView(b);
      final size = 8 + view.getUint32(4, Endian.little);
      final parts = BytesBuilder();
      var at = 12;
      while (at + 8 <= size) {
        final type = _text(b, at, 4);
        final length = view.getUint32(at + 4, Endian.little);
        final end = at + 8 + length + (length & 1);
        if (type != 'EXIF' && type != 'XMP ') {
          final part = b.sublist(at, end);
          // Says which parts there are
          if (type == 'VP8X') part[8] &= ~0x0c;
          parts.add(part);
        }
        at = end;
      }
      final kept = parts.takeBytes();
      final head = ByteData(12);
      for (final (i, c) in 'RIFF'.codeUnits.indexed) {
        head.setUint8(i, c);
      }
      head.setUint32(4, kept.length + 4, Endian.little);
      for (final (i, c) in 'WEBP'.codeUnits.indexed) {
        head.setUint8(8 + i, c);
      }
      return Uint8List.fromList([...head.buffer.asUint8List(), ...kept]);
    });

/// In this type, other parts say at which byte each one starts, so the data
/// is overwritten with zeros in place. How to turn the picture is kept apart.
Uint8List _heic(Uint8List b) => _guard(() {
      final out = Uint8List.fromList(b);
      final view = ByteData.sublistView(out);

      Iterable<({String type, int start, int end})> boxes(
          int from, int until) sync* {
        var at = from;
        while (at + 8 <= until) {
          var size = view.getUint32(at);
          var head = 8;
          if (size == 1) {
            size = view.getUint32(at + 8) << 32 | view.getUint32(at + 12);
            head = 16;
          }
          if (size == 0) size = until - at;
          if (size < head || at + size > until) throw UnreadablePicture();
          yield (type: _text(out, at + 4, 4), start: at + head, end: at + size);
          at += size;
        }
      }

      final all = boxes(0, out.length).toList();
      final meta = all.where((x) => x.type == 'meta').firstOrNull;
      if (meta == null) throw UnreadablePicture();
      final inMeta = boxes(meta.start + 4, meta.end).toList();
      final infos = inMeta.where((x) => x.type == 'iinf').firstOrNull;
      final places = inMeta.where((x) => x.type == 'iloc').firstOrNull;
      final idat = inMeta.where((x) => x.type == 'idat').firstOrNull;
      if (infos == null || places == null) throw UnreadablePicture();

      final hidden = <int>{};
      final infoStart = infos.start + (out[infos.start] == 0 ? 6 : 8);
      for (final info in boxes(infoStart, infos.end)) {
        final version = out[info.start];
        if (info.type != 'infe' || version < 2) continue;
        final long = version > 2;
        final id = long
            ? view.getUint32(info.start + 4)
            : view.getUint16(info.start + 4);
        final type = _text(out, info.start + (long ? 10 : 8), 4);
        if (type == 'Exif' || type == 'mime') hidden.add(id);
      }

      final version = out[places.start];
      var at = places.start + 4;
      int read(int size) {
        var value = 0;
        for (var i = 0; i < size; i++) {
          value = value << 8 | out[at++];
        }
        return value;
      }

      final sizes = read(2);
      final offsetSize = sizes >> 12, lengthSize = sizes >> 8 & 15;
      final baseSize = sizes >> 4 & 15, indexSize = version > 0 ? sizes & 15 : 0;
      final count = read(version < 2 ? 2 : 4);
      for (var i = 0; i < count; i++) {
        final id = read(version < 2 ? 2 : 4);
        final method = version > 0 ? read(2) & 15 : 0;
        read(2);
        final base = read(baseSize);
        final extents = read(2);
        for (var j = 0; j < extents; j++) {
          read(indexSize);
          final offset = base + read(offsetSize);
          final length = read(lengthSize);
          if (!hidden.contains(id)) continue;
          if (method > 1 || method == 1 && idat == null) {
            throw UnreadablePicture();
          }
          final start = method == 1 ? idat!.start + offset : offset;
          out.fillRange(start, length == 0 ? out.length : start + length, 0);
        }
      }
      return out;
    });
