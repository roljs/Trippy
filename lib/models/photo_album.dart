/// A photo service an album can live in.
///
/// Trippy never stores the photos themselves, only a link to the album.
enum PhotoProviderType {
  lightroom('lightroom', 'Adobe Lightroom', hasApi: true),
  oneDrive('onedrive', 'Microsoft OneDrive', hasApi: true),
  googleDrive('google_drive', 'Google Drive', hasApi: true),
  googlePhotos('google_photos', 'Google Photos'),
  amazonPhotos('amazon_photos', 'Amazon Photos'),
  iCloud('icloud', 'Apple iCloud'),
  other('other', 'Other');

  const PhotoProviderType(this.id, this.label, {this.hasApi = false});

  final String id;
  final String label;

  /// Whether the service lets other apps read and add photos at all. Albums
  /// elsewhere can only be opened.
  final bool hasApi;

  static PhotoProviderType fromString(String? value) => values.firstWhere(
        (p) => p.id == value,
        orElse: () => PhotoProviderType.other,
      );

  /// Best guess from an album link, or null when the address is unknown.
  static PhotoProviderType? fromUrl(String url) {
    final host = Uri.tryParse(url.trim())?.host.toLowerCase() ?? '';
    bool on(String domain) => host == domain || host.endsWith('.$domain');
    if (on('photos.google.com') || on('photos.app.goo.gl')) return googlePhotos;
    if (on('drive.google.com')) return googleDrive;
    if (on('lightroom.adobe.com') || on('adobe.ly')) return lightroom;
    if (on('onedrive.live.com') || on('1drv.ms') || on('sharepoint.com')) {
      return oneDrive;
    }
    if (on('icloud.com')) return iCloud;
    if (RegExp(r'(^|\.)amazon\.[a-z.]+$').hasMatch(host)) return amazonPhotos;
    return null;
  }
}

/// A linked external photo album.
///
/// An album shared with the group is stored on the group, where every member
/// can read it. A private one is stored on its own trip.
class PhotoAlbum {
  final String id;
  final String title;
  final PhotoProviderType provider;
  final String webUrl;

  /// The album or folder ID for the provider's API, when known.
  final String? externalAlbumId;
  final String ownerTripId;
  final String ownerUserId;
  final String? ownerPartyName;
  final bool isPrimary;

  /// The group that holds the album, or null for a private one. Comes from
  /// where the album is stored, so it is not a stored field.
  final String? groupId;
  final DateTime createdAt;
  final DateTime updatedAt;

  const PhotoAlbum({
    required this.id,
    required this.title,
    required this.provider,
    required this.webUrl,
    this.externalAlbumId,
    required this.ownerTripId,
    required this.ownerUserId,
    this.ownerPartyName,
    this.isPrimary = false,
    this.groupId,
    required this.createdAt,
    required this.updatedAt,
  });

  bool get isSharedWithGroup => groupId != null;

  /// Only web links are opened, as other members can add them.
  static bool isValidUrl(String url) {
    final uri = Uri.tryParse(url);
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host.contains('.') &&
        url.length <= 2000;
  }

  PhotoAlbum copyWith({
    String? title,
    PhotoProviderType? provider,
    String? webUrl,
    String? externalAlbumId,
    bool clearExternalAlbumId = false,
    String? ownerPartyName,
    bool? isPrimary,
    String? groupId,
    bool clearGroup = false,
    DateTime? updatedAt,
  }) {
    return PhotoAlbum(
      id: id,
      title: title ?? this.title,
      provider: provider ?? this.provider,
      webUrl: webUrl ?? this.webUrl,
      externalAlbumId: clearExternalAlbumId
          ? null
          : (externalAlbumId ?? this.externalAlbumId),
      ownerTripId: ownerTripId,
      ownerUserId: ownerUserId,
      ownerPartyName: ownerPartyName ?? this.ownerPartyName,
      isPrimary: isPrimary ?? this.isPrimary,
      groupId: clearGroup ? null : (groupId ?? this.groupId),
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'provider': provider.id,
      'webUrl': webUrl,
      'externalAlbumId': ?externalAlbumId,
      'ownerTripId': ownerTripId,
      'ownerUserId': ownerUserId,
      'ownerPartyName': ?ownerPartyName,
      'isPrimary': isPrimary,
      'isSharedWithGroup': isSharedWithGroup,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory PhotoAlbum.fromMap(Map<String, dynamic> map, {String? groupId}) {
    final created =
        DateTime.tryParse(map['createdAt']?.toString() ?? '') ?? DateTime(2000);
    return PhotoAlbum(
      id: map['id'] as String? ?? '',
      title: map['title'] as String? ?? 'Photo album',
      provider: PhotoProviderType.fromString(map['provider'] as String?),
      webUrl: map['webUrl'] as String? ?? '',
      externalAlbumId: map['externalAlbumId'] as String?,
      ownerTripId: map['ownerTripId'] as String? ?? '',
      ownerUserId: map['ownerUserId'] as String? ?? '',
      ownerPartyName: map['ownerPartyName'] as String?,
      isPrimary: map['isPrimary'] as bool? ?? false,
      groupId: groupId,
      createdAt: created,
      updatedAt:
          DateTime.tryParse(map['updatedAt']?.toString() ?? '') ?? created,
    );
  }
}

extension PhotoAlbumList on Iterable<PhotoAlbum> {
  /// The album photos go to by default. A group's choice comes before the
  /// trip's own; if two were picked at the same time, the latest wins.
  PhotoAlbum? get primary {
    final marked = where((a) => a.isPrimary).toList()
      ..sort((a, b) {
        if (a.isSharedWithGroup != b.isSharedWithGroup) {
          return a.isSharedWithGroup ? -1 : 1;
        }
        return b.updatedAt.compareTo(a.updatedAt);
      });
    return marked.firstOrNull;
  }

  /// Primary first, then the order they were added in.
  List<PhotoAlbum> get sortedForHub {
    final first = primary;
    final rest = where((a) => a.id != first?.id).toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return [?first, ...rest];
  }
}

/// One photo read live from a connected album. Never stored.
class ConsolidatedPhotoItem {
  final String id;
  final String thumbnailUrl;
  final String fullUrl;

  /// Sent with image requests, for providers that need it.
  final Map<String, String> headers;

  /// Local time where it was taken, when the provider knows it.
  final DateTime? capturedAt;
  final String albumTitle;
  final String? ownerPartyName;

  const ConsolidatedPhotoItem({
    required this.id,
    required this.thumbnailUrl,
    required this.fullUrl,
    this.headers = const {},
    this.capturedAt,
    this.albumTitle = '',
    this.ownerPartyName,
  });

  ConsolidatedPhotoItem from(PhotoAlbum album) => ConsolidatedPhotoItem(
        id: id,
        thumbnailUrl: thumbnailUrl,
        fullUrl: fullUrl,
        headers: headers,
        capturedAt: capturedAt,
        albumTitle: album.title,
        ownerPartyName: album.ownerPartyName,
      );
}

/// Photos of one trip day.
class PhotoDay {
  final String label;
  final DateTime? date;
  final List<ConsolidatedPhotoItem> photos;

  const PhotoDay({required this.label, this.date, required this.photos});

  /// Sorts by capture time and groups by trip day. Photos from outside the trip
  /// or without a date are kept, under their own headers.
  static List<PhotoDay> group(
    Iterable<ConsolidatedPhotoItem> photos, {
    required DateTime tripStart,
    required DateTime tripEnd,
  }) {
    int day(DateTime d) =>
        DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/
        Duration.millisecondsPerDay;
    final first = day(tripStart);
    final last = day(tripEnd);
    final dated = photos.where((p) => p.capturedAt != null).toList()
      ..sort((a, b) => a.capturedAt!.compareTo(b.capturedAt!));
    final undated = photos.where((p) => p.capturedAt == null).toList();

    final days = <String, PhotoDay>{};
    for (final photo in dated) {
      final at = photo.capturedAt!;
      final number = day(at);
      final (label, date) = number < first
          ? ('Before the trip', null)
          : number > last
              ? ('After the trip', null)
              : ('Day ${number - first + 1}', DateTime(at.year, at.month, at.day));
      days
          .putIfAbsent(
              label, () => PhotoDay(label: label, date: date, photos: []))
          .photos
          .add(photo);
    }
    return [
      ...days.values,
      if (undated.isNotEmpty) PhotoDay(label: 'Date unknown', photos: undated),
    ];
  }
}
