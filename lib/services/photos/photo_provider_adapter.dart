import 'dart:convert';
import 'package:cross_file/cross_file.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';
import '../../models/models.dart';
import 'photo_auth.dart';

/// An album found in the user's own account.
class ExternalAlbumSummary {
  final String id;
  final String title;
  final String webUrl;

  const ExternalAlbumSummary({
    required this.id,
    required this.title,
    required this.webUrl,
  });
}

/// What Trippy can do with one photo service.
abstract class PhotoProviderAdapter {
  PhotoProviderType get provider;

  /// False when photos can only be seen in the service's own app.
  bool get supportsDirectUpload;
  bool get supportsConsolidatedFeed;
  Future<bool> isConnected();
  Future<void> connectOAuth();
  Future<void> disconnect();
  Future<List<ExternalAlbumSummary>> listUserAlbums();

  /// Whether [createAlbum] works.
  bool get canCreateAlbums;
  Future<ExternalAlbumSummary> createAlbum(String title);

  /// The album's API ID when its web link is enough to find it.
  String? albumIdFromUrl(String webUrl);
  Future<List<ConsolidatedPhotoItem>> fetchAlbumPhotos(String externalAlbumId);

  /// Uploads one by one, so a failure leaves earlier photos in the album.
  Future<void> uploadPhotos({
    required String externalAlbumId,
    required List<XFile> files,
    void Function(int completed, int total)? onProgress,
  });
}

/// For services without an API for shared albums, and for the others while this
/// build has no app registration for them.
class LinkOnlyPhotoAdapter implements PhotoProviderAdapter {
  @override
  final PhotoProviderType provider;

  const LinkOnlyPhotoAdapter(this.provider);

  @override
  bool get supportsDirectUpload => false;

  @override
  bool get supportsConsolidatedFeed => false;

  @override
  bool get canCreateAlbums => false;

  @override
  Future<bool> isConnected() async => false;

  @override
  String? albumIdFromUrl(String webUrl) => null;

  Never _unsupported() =>
      throw UnsupportedError('${provider.label} albums can only be opened.');

  @override
  Future<void> connectOAuth() async => _unsupported();

  @override
  Future<void> disconnect() async {}

  @override
  Future<List<ExternalAlbumSummary>> listUserAlbums() async => _unsupported();

  @override
  Future<ExternalAlbumSummary> createAlbum(String title) async =>
      _unsupported();

  @override
  Future<List<ConsolidatedPhotoItem>> fetchAlbumPhotos(String id) async =>
      _unsupported();

  @override
  Future<void> uploadPhotos({
    required String externalAlbumId,
    required List<XFile> files,
    void Function(int completed, int total)? onProgress,
  }) async =>
      _unsupported();
}

class PhotoServiceException implements Exception {
  final String message;
  const PhotoServiceException(this.message);

  @override
  String toString() => message;
}

/// Shared by the services that have an API.
abstract class ConnectedPhotoAdapter implements PhotoProviderAdapter {
  final PhotoTokenSource auth;
  final http.Client client;

  ConnectedPhotoAdapter({required this.auth, required this.client});

  @override
  bool get supportsDirectUpload => true;

  @override
  bool get supportsConsolidatedFeed => true;

  @override
  bool get canCreateAlbums => false;

  @override
  Future<bool> isConnected() => auth.isConnected();

  @override
  Future<void> connectOAuth() => auth.connect();

  @override
  Future<void> disconnect() => auth.disconnect();

  @override
  String? albumIdFromUrl(String webUrl) => null;

  @override
  Future<ExternalAlbumSummary> createAlbum(String title) async =>
      throw UnsupportedError('Create the album in ${provider.label} first.');

  Map<String, String> get extraHeaders => const {};

  Future<Map<String, String>> authHeaders() async => {
        'Authorization': 'Bearer ${await auth.accessToken()}',
        ...extraHeaders,
      };

  Future<http.Response> send(
    String method,
    Uri url, {
    Map<String, String> headers = const {},
    Object? json,
    List<int>? bytes,
    bool authorized = true,
  }) async {
    final request = http.Request(method, url);
    if (authorized) request.headers.addAll(await authHeaders());
    request.headers.addAll(headers);
    if (json != null) {
      request.headers['Content-Type'] = 'application/json';
      request.bodyBytes = utf8.encode(jsonEncode(json));
    } else if (bytes != null) {
      request.bodyBytes = bytes;
    }
    final response = await http.Response.fromStream(await client.send(request));
    if (response.statusCode == 401) throw const PhotoAuthRequired();
    if (response.statusCode == 403 || response.statusCode == 404) {
      throw PhotoServiceException(
        'Your ${provider.label} account has no access to this album.',
      );
    }
    if (response.statusCode >= 400) {
      throw PhotoServiceException(
        '${provider.label} could not do this (${response.statusCode}).',
      );
    }
    return response;
  }

  Future<Map<String, dynamic>> getJson(Uri url) async =>
      decode(await send('GET', url));

  Map<String, dynamic> decode(http.Response response) =>
      jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;

  Future<void> uploadOne(String albumId, XFile file);

  @override
  Future<void> uploadPhotos({
    required String externalAlbumId,
    required List<XFile> files,
    void Function(int completed, int total)? onProgress,
  }) async {
    onProgress?.call(0, files.length);
    for (final (i, file) in files.indexed) {
      await uploadOne(externalAlbumId, file);
      onProgress?.call(i + 1, files.length);
    }
  }

  static String mimeTypeOf(XFile file) {
    final known = file.mimeType;
    if (known != null && known.startsWith('image/')) return known;
    return switch (file.name.split('.').last.toLowerCase()) {
      'png' => 'image/png',
      'gif' => 'image/gif',
      'webp' => 'image/webp',
      'heic' => 'image/heic',
      'heif' => 'image/heif',
      _ => 'image/jpeg',
    };
  }

  /// Providers send the local time of the place, sometimes marked as UTC. It is
  /// kept as written so a photo lands on the day it was taken.
  static DateTime? parseLocalTime(Object? value) {
    final text = value?.toString() ?? '';
    if (text.isEmpty || text.startsWith('0000')) return null;
    // Photo metadata writes dates as 2026:10:01 12:30:00.
    final iso = text.replaceFirstMapped(
      RegExp(r'^(\d{4}):(\d{2}):(\d{2})'),
      (m) => '${m[1]}-${m[2]}-${m[3]}',
    );
    return DateTime.tryParse(
      iso.replaceFirst(RegExp(r'(Z|[+-]\d{2}:?\d{2})$'), ''),
    );
  }
}

/// Adobe Lightroom, through the Lightroom Services API.
class LightroomPhotoAdapter extends ConnectedPhotoAdapter {
  static const scopes = [
    'openid',
    'AdobeID',
    'lr_partner_apis',
    'lr_partner_rendition_apis',
    'offline_access',
  ];
  static const _base = 'https://lr.adobe.io/v2/';

  final String clientId;
  String? _catalog;

  LightroomPhotoAdapter({
    required super.auth,
    required super.client,
    required this.clientId,
  });

  @override
  PhotoProviderType get provider => PhotoProviderType.lightroom;

  @override
  Map<String, String> get extraHeaders => {'X-API-Key': clientId};

  /// Adobe puts "while (1) {}" in front of its JSON.
  @override
  Map<String, dynamic> decode(http.Response response) {
    final text = utf8.decode(response.bodyBytes);
    return jsonDecode(text.replaceFirst(RegExp(r'^\s*while\s*\(1\)\s*\{\}'), ''))
        as Map<String, dynamic>;
  }

  Future<String> _catalogUrl() async {
    final id = _catalog ??=
        (await getJson(Uri.parse('${_base}catalog')))['id'] as String;
    return '${_base}catalogs/$id';
  }

  @override
  Future<void> disconnect() {
    _catalog = null;
    return super.disconnect();
  }

  /// Every resource of a list that comes in pages.
  Future<List<Map<String, dynamic>>> _all(String url) async {
    final all = <Map<String, dynamic>>[];
    String? next = url;
    while (next != null) {
      final page = await getJson(Uri.parse(next));
      all.addAll((page['resources'] as List? ?? const []).cast());
      final link = (page['links'] as Map?)?['next'] as Map?;
      final base = page['base'] as String? ?? _base;
      next = link == null
          ? null
          : Uri.parse(base).resolve(link['href'] as String).toString();
    }
    return all;
  }

  @override
  Future<List<ExternalAlbumSummary>> listUserAlbums() async {
    final albums = await _all('${await _catalogUrl()}/albums');
    return [
      for (final album in albums)
        // Skips folders, which hold albums and no photos.
        if (!(album['subtype'] as String? ?? '').endsWith('_set'))
          ExternalAlbumSummary(
            id: album['id'] as String,
            title: (album['payload'] as Map?)?['name'] as String? ?? 'Album',
            webUrl: 'https://lightroom.adobe.com/libraries/'
                '$_catalog/albums/${album['id']}',
          ),
    ];
  }

  @override
  Future<List<ConsolidatedPhotoItem>> fetchAlbumPhotos(String id) async {
    final catalog = await _catalogUrl();
    final headers = await authHeaders();
    final links = await _all(
      '$catalog/albums/${Uri.encodeComponent(id)}/assets'
      '?embed=asset&subtype=image',
    );
    return [
      for (final link in links)
        if (link['asset'] case final Map asset)
          ConsolidatedPhotoItem(
            id: asset['id'] as String,
            thumbnailUrl: '$catalog/assets/${asset['id']}/renditions/640',
            fullUrl: '$catalog/assets/${asset['id']}/renditions/2048',
            headers: headers,
            capturedAt: ConnectedPhotoAdapter.parseLocalTime(
              (asset['payload'] as Map?)?['captureDate'],
            ),
          ),
    ];
  }

  @override
  Future<void> uploadOne(String albumId, XFile file) async {
    final catalog = await _catalogUrl();
    final assetId = const Uuid().v4().replaceAll('-', '');
    final bytes = await file.readAsBytes();
    await send('PUT', Uri.parse('$catalog/assets/$assetId'), json: {
      'subtype': 'image',
      'payload': {
        // Lightroom fills this in from the photo itself.
        'captureDate': '0000-00-00T00:00:00',
        'importSource': {
          'fileName': file.name,
          'importedOnDevice': 'Trippy',
          'importedBy': 'Trippy',
          'importTimestamp': DateTime.now().toUtc().toIso8601String(),
        },
      },
    });
    await send(
      'PUT',
      Uri.parse('$catalog/assets/$assetId/master'),
      headers: {'Content-Type': 'application/octet-stream'},
      bytes: bytes,
    );
    await send(
      'PUT',
      Uri.parse('$catalog/albums/${Uri.encodeComponent(albumId)}/assets'),
      json: {
        'resources': [
          {'id': assetId, 'payload': <String, dynamic>{}},
        ],
      },
    );
  }
}

/// Microsoft OneDrive, through Microsoft Graph. Album IDs are either
/// `driveId/itemId` or a `u!...` token made from a sharing link.
class OneDrivePhotoAdapter extends ConnectedPhotoAdapter {
  static const scopes = ['offline_access', 'Files.ReadWrite.All'];
  static const _base = 'https://graph.microsoft.com/v1.0';

  /// Larger files go up in parts, whose size must be a multiple of 320 KiB.
  static const simpleUploadLimit = 4 * 1024 * 1024;
  static const chunkSize = 16 * 320 * 1024;

  OneDrivePhotoAdapter({required super.auth, required super.client});

  @override
  PhotoProviderType get provider => PhotoProviderType.oneDrive;

  @override
  bool get canCreateAlbums => true;

  @override
  String? albumIdFromUrl(String webUrl) =>
      PhotoProviderType.fromUrl(webUrl) == PhotoProviderType.oneDrive
          ? 'u!${base64Url.encode(utf8.encode(webUrl)).replaceAll('=', '')}'
          : null;

  static String _item(String albumId) {
    if (albumId.startsWith('u!')) {
      return '$_base/shares/${Uri.encodeComponent(albumId)}/driveItem';
    }
    final at = albumId.indexOf('/');
    final drive = Uri.encodeComponent(albumId.substring(0, at));
    final item = Uri.encodeComponent(albumId.substring(at + 1));
    return '$_base/drives/$drive/items/$item';
  }

  static ExternalAlbumSummary _folder(Map<String, dynamic> item) =>
      ExternalAlbumSummary(
        id: '${(item['parentReference'] as Map)['driveId']}/${item['id']}',
        title: item['name'] as String,
        webUrl: item['webUrl'] as String,
      );

  Future<List<Map<String, dynamic>>> _all(String url) async {
    final all = <Map<String, dynamic>>[];
    String? next = url;
    while (next != null) {
      final page = await getJson(Uri.parse(next));
      all.addAll((page['value'] as List? ?? const []).cast());
      next = page['@odata.nextLink'] as String?;
    }
    return all;
  }

  @override
  Future<List<ExternalAlbumSummary>> listUserAlbums() async => [
        for (final item in await _all(
          '$_base/me/drive/root/children'
          '?\$select=id,name,webUrl,folder,parentReference&\$top=200',
        ))
          if (item['folder'] != null) _folder(item),
      ];

  @override
  Future<ExternalAlbumSummary> createAlbum(String title) async =>
      _folder(decode(await send(
        'POST',
        Uri.parse('$_base/me/drive/root/children'),
        json: {
          'name': title,
          'folder': <String, dynamic>{},
          '@microsoft.graph.conflictBehavior': 'rename',
        },
      )));

  @override
  Future<List<ConsolidatedPhotoItem>> fetchAlbumPhotos(String id) async {
    final items =
        await _all('${_item(id)}/children?\$expand=thumbnails&\$top=200');
    return [
      for (final item in items)
        if (((item['file'] as Map?)?['mimeType'] as String? ?? '')
            .startsWith('image/'))
          if ((item['thumbnails'] as List?)?.firstOrNull case final Map thumbs)
            if ((thumbs['large'] ?? thumbs['medium']) case final Map large)
              ConsolidatedPhotoItem(
                id: item['id'] as String,
                thumbnailUrl:
                    ((thumbs['medium'] ?? large) as Map)['url'] as String,
                // Browsers cannot show every original format, such as HEIC.
                fullUrl: large['url'] as String,
                capturedAt: ConnectedPhotoAdapter.parseLocalTime(
                  (item['photo'] as Map?)?['takenDateTime'],
                ),
              ),
    ];
  }

  @override
  Future<void> uploadOne(String albumId, XFile file) async {
    final bytes = await file.readAsBytes();
    final target = '${_item(albumId)}:/${Uri.encodeComponent(file.name)}:';
    if (bytes.length < simpleUploadLimit) {
      await send(
        'PUT',
        Uri.parse('$target/content?@microsoft.graph.conflictBehavior=rename'),
        headers: {'Content-Type': ConnectedPhotoAdapter.mimeTypeOf(file)},
        bytes: bytes,
      );
      return;
    }
    final session = decode(await send(
      'POST',
      Uri.parse('$target/createUploadSession'),
      json: {
        'item': {'@microsoft.graph.conflictBehavior': 'rename'},
      },
    ));
    final url = Uri.parse(session['uploadUrl'] as String);
    for (var start = 0; start < bytes.length; start += chunkSize) {
      final end =
          start + chunkSize < bytes.length ? start + chunkSize : bytes.length;
      await send(
        'PUT',
        url,
        // The address itself grants access; Microsoft refuses a token here.
        authorized: false,
        headers: {'Content-Range': 'bytes $start-${end - 1}/${bytes.length}'},
        bytes: bytes.sublist(start, end),
      );
    }
  }
}

/// Google Drive folders. Trippy only asks for `drive.file`, so it sees the
/// folders and photos it created itself and nothing else in the user's Drive.
class GoogleDrivePhotoAdapter extends ConnectedPhotoAdapter {
  static const scopes = ['https://www.googleapis.com/auth/drive.file'];
  static const _base = 'https://www.googleapis.com/drive/v3/files';
  static const _folderType = 'application/vnd.google-apps.folder';

  GoogleDrivePhotoAdapter({required super.auth, required super.client});

  @override
  PhotoProviderType get provider => PhotoProviderType.googleDrive;

  @override
  bool get canCreateAlbums => true;

  @override
  String? albumIdFromUrl(String webUrl) =>
      RegExp(r'/folders/([\w-]+)').firstMatch(webUrl)?.group(1);

  static ExternalAlbumSummary _folder(Map<String, dynamic> file) =>
      ExternalAlbumSummary(
        id: file['id'] as String,
        title: file['name'] as String,
        webUrl: file['webViewLink'] as String? ??
            'https://drive.google.com/drive/folders/${file['id']}',
      );

  Future<List<Map<String, dynamic>>> _search(String query, String fields) async {
    final all = <Map<String, dynamic>>[];
    String? pageToken;
    do {
      final page = await getJson(Uri.parse(_base).replace(queryParameters: {
        'q': '$query and trashed = false',
        'fields': 'nextPageToken,files($fields)',
        'pageSize': '200',
        'supportsAllDrives': 'true',
        'includeItemsFromAllDrives': 'true',
        'pageToken': ?pageToken,
      }));
      all.addAll((page['files'] as List? ?? const []).cast());
      pageToken = page['nextPageToken'] as String?;
    } while (pageToken != null);
    return all;
  }

  @override
  Future<List<ExternalAlbumSummary>> listUserAlbums() async => [
        for (final file in await _search(
            "mimeType = '$_folderType'", 'id,name,webViewLink'))
          _folder(file),
      ];

  @override
  Future<ExternalAlbumSummary> createAlbum(String title) async =>
      _folder(decode(await send(
        'POST',
        Uri.parse('$_base?fields=id,name,webViewLink'),
        json: {'name': title, 'mimeType': _folderType},
      )));

  @override
  Future<List<ConsolidatedPhotoItem>> fetchAlbumPhotos(String id) async {
    final folder = id.replaceAll(RegExp(r'[^\w-]'), '');
    final files = await _search(
      "'$folder' in parents and mimeType contains 'image/'",
      'id,thumbnailLink,imageMediaMetadata(time)',
    );
    return [
      for (final file in files)
        if (file['thumbnailLink'] case final String thumbnail)
          ConsolidatedPhotoItem(
            id: file['id'] as String,
            thumbnailUrl: _sized(thumbnail, 400),
            fullUrl: _sized(thumbnail, 2048),
            capturedAt: ConnectedPhotoAdapter.parseLocalTime(
              (file['imageMediaMetadata'] as Map?)?['time'],
            ),
          ),
    ];
  }

  /// Thumbnail links end in their size, such as `=s220`.
  static String _sized(String url, int size) =>
      url.replaceFirst(RegExp(r'=s\d+$'), '=s$size');

  @override
  Future<void> uploadOne(String albumId, XFile file) async {
    const boundary = 'trippy-photo-upload';
    final metadata = jsonEncode({
      'name': file.name,
      'parents': [albumId],
    });
    await send(
      'POST',
      Uri.parse('https://www.googleapis.com/upload/drive/v3/files'
          '?uploadType=multipart&supportsAllDrives=true'),
      headers: {'Content-Type': 'multipart/related; boundary=$boundary'},
      bytes: [
        ...utf8.encode('--$boundary\r\n'
            'Content-Type: application/json; charset=UTF-8\r\n\r\n'
            '$metadata\r\n'
            '--$boundary\r\n'
            'Content-Type: ${ConnectedPhotoAdapter.mimeTypeOf(file)}\r\n\r\n'),
        ...await file.readAsBytes(),
        ...utf8.encode('\r\n--$boundary--'),
      ],
    );
  }
}
