import 'dart:convert';
import 'package:crypto/crypto.dart';

/// Where a trip is in its life. Always derived from its dates, never stored.
enum TripStage {
  planning,
  inTrip,
  postTrip;

  /// In-Trip starts the day before the trip, for online check-in and packing.
  static TripStage forDates({
    required DateTime today,
    required DateTime start,
    required DateTime end,
  }) {
    final day = DateTime(today.year, today.month, today.day);
    final first = DateTime(start.year, start.month, start.day - 1);
    final last = DateTime(end.year, end.month, end.day);
    if (day.isBefore(first)) return TripStage.planning;
    return day.isAfter(last) ? TripStage.postTrip : TripStage.inTrip;
  }
}

enum AttachmentCategory {
  boardingPass('boarding_pass', 'Boarding Pass'),
  visa('visa', 'Visa'),
  hotelConfirmation('hotel_confirmation', 'Hotel Confirmation'),
  ticket('ticket', 'Ticket'),
  idPassport('id_passport', 'ID / Passport'),
  insurance('insurance', 'Insurance'),
  other('other', 'Other');

  const AttachmentCategory(this.id, this.displayName);

  /// The stored value.
  final String id;
  final String displayName;

  /// Null when [value] is missing or not a known category.
  static AttachmentCategory? tryParse(Object? value) {
    for (final category in values) {
      if (category.id == value) return category;
    }
    return null;
  }
}

/// Optional extras for one entry of an `attachments` list.
///
/// The lists keep their `"Label|URL"` strings, so older apps, exports and MCP
/// clients are unaffected. Metadata is stored next to them, by [keyFor].
class AttachmentMeta {
  /// Null means "use the default for the kind of item it is attached to".
  final AttachmentCategory? category;
  final bool isPinned;
  final String? mimeType;

  const AttachmentMeta({this.category, this.isPinned = false, this.mimeType});

  /// SHA-256 of the URL or path, so renaming an attachment keeps its metadata.
  static String keyFor(String rawAttachment) {
    final target = rawAttachment.substring(rawAttachment.indexOf('|') + 1);
    return sha256.convert(utf8.encode(target.trim())).toString();
  }

  AttachmentMeta copyWith({
    AttachmentCategory? category,
    bool? isPinned,
    String? mimeType,
  }) =>
      AttachmentMeta(
        category: category ?? this.category,
        isPinned: isPinned ?? this.isPinned,
        mimeType: mimeType ?? this.mimeType,
      );

  Map<String, dynamic> toMap() => {
        if (category != null) 'category': category!.id,
        // Always written: saves are merged, so leaving it out would not unpin.
        'isPinned': isPinned,
        if (mimeType != null) 'mimeType': mimeType,
      };

  factory AttachmentMeta.fromMap(Map<dynamic, dynamic> map) => AttachmentMeta(
        category: AttachmentCategory.tryParse(map['category']),
        isPinned: map['isPinned'] == true,
        mimeType: map['mimeType'] is String ? map['mimeType'] as String : null,
      );

  static Map<String, AttachmentMeta> mapFrom(Object? raw) => raw is! Map
      ? const {}
      : {
          for (final entry in raw.entries)
            if (entry.value is Map)
              entry.key.toString(): AttachmentMeta.fromMap(entry.value as Map),
        };

  static Map<String, dynamic> mapToJson(Map<String, AttachmentMeta> meta) =>
      {for (final entry in meta.entries) entry.key: entry.value.toMap()};

  @override
  bool operator ==(Object other) =>
      other is AttachmentMeta &&
      other.category == category &&
      other.isPinned == isPinned &&
      other.mimeType == mimeType;

  @override
  int get hashCode => Object.hash(category, isPinned, mimeType);
}

extension AttachmentMetaMap on Map<String, AttachmentMeta> {
  AttachmentMeta of(String rawAttachment) =>
      this[AttachmentMeta.keyFor(rawAttachment)] ?? const AttachmentMeta();

  Map<String, AttachmentMeta> withMeta(
    String rawAttachment,
    AttachmentMeta meta,
  ) =>
      {...this, AttachmentMeta.keyFor(rawAttachment): meta};

  /// Without entries for attachments that are no longer in the list.
  Map<String, AttachmentMeta> keepFor(Iterable<String> attachments) {
    final keys = attachments.map(AttachmentMeta.keyFor).toSet();
    return {
      for (final entry in entries)
        if (keys.contains(entry.key)) entry.key: entry.value,
    };
  }
}
