import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/repositories/trip_repository.dart';
import '../../models/models.dart';
import '../../state/trip_providers.dart';
import 'attachment_cache_service.dart';

/// Summary of a trip's offline availability and cached assets.
class TripOfflineStatus {
  final String tripId;
  final bool isDownloaded;
  final DateTime? lastSyncedAt;
  final int staysCount;
  final int flightsCount;
  final int activitiesCount;
  final int groupItemsCount;
  final int totalAttachments;
  final int cachedAttachments;
  final int totalBytes;

  const TripOfflineStatus({
    required this.tripId,
    required this.isDownloaded,
    this.lastSyncedAt,
    this.staysCount = 0,
    this.flightsCount = 0,
    this.activitiesCount = 0,
    this.groupItemsCount = 0,
    this.totalAttachments = 0,
    this.cachedAttachments = 0,
    this.totalBytes = 0,
  });

  bool get hasMissingAttachments => cachedAttachments < totalAttachments;
  int get totalItems => 1 + staysCount + flightsCount + activitiesCount;

  TripOfflineStatus copyWith({
    bool? isDownloaded,
    DateTime? lastSyncedAt,
    int? staysCount,
    int? flightsCount,
    int? activitiesCount,
    int? groupItemsCount,
    int? totalAttachments,
    int? cachedAttachments,
    int? totalBytes,
  }) {
    return TripOfflineStatus(
      tripId: tripId,
      isDownloaded: isDownloaded ?? this.isDownloaded,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      staysCount: staysCount ?? this.staysCount,
      flightsCount: flightsCount ?? this.flightsCount,
      activitiesCount: activitiesCount ?? this.activitiesCount,
      groupItemsCount: groupItemsCount ?? this.groupItemsCount,
      totalAttachments: totalAttachments ?? this.totalAttachments,
      cachedAttachments: cachedAttachments ?? this.cachedAttachments,
      totalBytes: totalBytes ?? this.totalBytes,
    );
  }
}

/// A file of a trip and whether this device has it
class OfflineFile {
  static const tripPhoto = 'Trip photo';

  final String attachment;

  /// What it belongs to
  final String source;
  final bool isSaved;

  const OfflineFile(this.attachment, this.source, {this.isSaved = false});
}

class _TripOfflineBundle {
  final Trip trip;
  final List<Stay> stays;
  final List<Flight> flights;
  final List<Activity> activities;
  final int groupItemsCount;
  final List<GroupPartyDetails> accessiblePartyDetails;

  const _TripOfflineBundle({
    required this.trip,
    required this.stays,
    required this.flights,
    required this.activities,
    required this.groupItemsCount,
    required this.accessiblePartyDetails,
  });
}

/// Service that coordinates prefetching structured Firestore documents
/// and caching all external attachments locally for 100% offline access.
class OfflineSyncService {
  final TripRepository repo;
  final AttachmentCacheService _attachmentCache;

  // In-memory status map of known synced trips
  final Map<String, TripOfflineStatus> _statusCache = {};
  final _statusController = StreamController<Map<String, TripOfflineStatus>>.broadcast();

  OfflineSyncService({
    required this.repo,
    AttachmentCacheService? attachmentCache,
  })  : _attachmentCache = attachmentCache ?? AttachmentCacheService();

  Stream<Map<String, TripOfflineStatus>> get statusStream => _statusController.stream;

  /// Check offline status and count of cached items for a given trip.
  Future<TripOfflineStatus> checkTripStatus(String tripId) async {
    if (tripId.isEmpty) {
      return const TripOfflineStatus(tripId: '', isDownloaded: false);
    }

    try {
      final trip = await repo.getTripById(tripId);
      if (trip == null) {
        return TripOfflineStatus(tripId: tripId, isDownloaded: false);
      }

      final bundle = await _loadTripAndGroupBundle(trip);
      final allAttachments = _collectAttachments(bundle);
      int cachedCount = 0;
      for (final att in allAttachments) {
        if (await _attachmentCache.isCached(att)) {
          cachedCount++;
        }
      }

      final isDownloaded = bundle.stays.isNotEmpty ||
          bundle.flights.isNotEmpty ||
          bundle.activities.isNotEmpty;
      final status = TripOfflineStatus(
        tripId: tripId,
        isDownloaded: isDownloaded,
        lastSyncedAt: _statusCache[tripId]?.lastSyncedAt ?? DateTime.now(),
        staysCount: bundle.stays.length,
        flightsCount: bundle.flights.length,
        activitiesCount: bundle.activities.length,
        groupItemsCount: bundle.groupItemsCount,
        totalAttachments: allAttachments.length,
        cachedAttachments: cachedCount,
        totalBytes: await _attachmentCache.getCacheSizeBytes(),
      );

      _statusCache[tripId] = status;
      _statusController.add(Map.unmodifiable(_statusCache));
      return status;
    } catch (_) {
      return _statusCache[tripId] ??
          TripOfflineStatus(tripId: tripId, isDownloaded: false);
    }
  }

  /// Eagerly prefetch and cache an entire trip and all of its assets for offline use.
  /// Reading all Firestore subcollections populates the local disk persistence cache.
  Future<TripOfflineStatus> prefetchTripForOffline(
    String tripId, {
    void Function(String message, double progress)? onProgress,
  }) async {
    onProgress?.call('Loading trip details...', 0.1);
    final trip = await repo.getTripById(tripId);
    if (trip == null) {
      throw Exception('Trip $tripId not found.');
    }

    final bundle = await _loadTripAndGroupBundle(
      trip,
      onProgress: onProgress,
    );

    await _loadPhotoAlbumLinks(trip);

    final allAttachments = _collectAttachments(bundle);
    int cachedCount = 0;

    if (allAttachments.isNotEmpty) {
      final total = allAttachments.length;
      for (int i = 0; i < total; i++) {
        final att = allAttachments[i];
        final pct = 0.72 + (0.26 * ((i + 1) / total));
        onProgress?.call('Caching attachment ${i + 1} of $total...', pct);
        try {
          final res = await _attachmentCache.downloadAndCache(att);
          if (res != null) {
            cachedCount++;
          }
        } catch (e) {
          debugPrint('Error caching attachment $att: $e');
        }
      }
    }

    onProgress?.call(
      cachedCount == allAttachments.length
          ? 'Trip ready for offline use!'
          : 'Trip details cached ($cachedCount of ${allAttachments.length} files saved)',
      1.0,
    );

    final status = TripOfflineStatus(
      tripId: tripId,
      isDownloaded: true,
      lastSyncedAt: DateTime.now(),
      staysCount: bundle.stays.length,
      flightsCount: bundle.flights.length,
      activitiesCount: bundle.activities.length,
      groupItemsCount: bundle.groupItemsCount,
      totalAttachments: allAttachments.length,
      cachedAttachments: cachedCount,
      totalBytes: await _attachmentCache.getCacheSizeBytes(),
    );

    _statusCache[tripId] = status;
    _statusController.add(Map.unmodifiable(_statusCache));
    return status;
  }

  /// Reads the whole trip, which keeps its plans and notes on this device, and
  /// returns its files. They are saved one by one with [saveFile].
  Future<List<OfflineFile>> prepareTrip(String tripId) async {
    final trip = await repo.getTripById(tripId);
    if (trip == null) throw Exception('Trip $tripId not found.');
    final bundle = await _loadTripAndGroupBundle(trip);
    await _loadPhotoAlbumLinks(trip);
    final files = _collectFiles(bundle);
    return [
      for (final MapEntry(key: attachment, value: source) in files.entries)
        OfflineFile(attachment, source,
            isSaved: await _attachmentCache.isCached(attachment)),
    ];
  }

  /// Whether it worked
  Future<bool> saveFile(OfflineFile file) async {
    try {
      return await _attachmentCache.downloadAndCache(file.attachment) != null;
    } catch (e) {
      debugPrint('A file was not saved for offline: $e');
      return false;
    }
  }

  /// Reads the links of photo albums so they are there offline. The photos stay
  /// online: they would crowd out the travel documents.
  Future<void> _loadPhotoAlbumLinks(Trip trip) async {
    try {
      await Future.wait([
        repo.watchTripPhotoAlbums(trip.id).first,
        if (trip.isInGroup) repo.watchGroupPhotoAlbums(trip.groupId!).first,
      ]);
    } catch (e) {
      debugPrint('Photo album links were not saved for offline: $e');
    }
  }

  /// Remove cached attachments for a trip from local disk.
  Future<void> removeTripOfflineCache(String tripId) async {
    try {
      final trip = await repo.getTripById(tripId);
      if (trip != null) {
        final bundle = await _loadTripAndGroupBundle(trip);
        final attachments = _collectAttachments(bundle);
        for (final att in attachments) {
          await _attachmentCache.removeCached(att);
        }
      }
    } catch (_) {}

    _statusCache.remove(tripId);
    _statusController.add(Map.unmodifiable(_statusCache));
  }

  Future<_TripOfflineBundle> _loadTripAndGroupBundle(
    Trip trip, {
    void Function(String message, double progress)? onProgress,
  }) async {
    onProgress?.call('Caching stays and accommodations...', 0.25);
    final personalStays = await repo.getStays(trip.id);

    onProgress?.call('Caching flights and itineraries...', 0.4);
    final personalFlights = await repo.getFlights(trip.id);

    onProgress?.call('Caching daily activities...', 0.55);
    final personalActivities = await repo.getActivities(trip.id);

    final allStays = List<Stay>.from(personalStays);
    final allFlights = List<Flight>.from(personalFlights);
    final allActivities = List<Activity>.from(personalActivities);
    final accessibleDetails = <GroupPartyDetails>[];
    int groupItemsCount = 0;

    // A trip can stay linked to a deleted group for a while; treat it as solo.
    final group =
        trip.isInGroup ? await repo.getTripGroup(trip.groupId!) : null;
    if (group != null && !group.isDissolved) {
      final groupId = group.id;
      onProgress?.call('Caching shared group plans and attachments...', 0.68);

      final groupStays = (await repo.getGroupStays(groupId))
          .where((s) => s.appliesToParty(trip.id))
          .toList();
      final groupFlights = (await repo.getGroupFlights(groupId))
          .where((f) => f.appliesToParty(trip.id))
          .toList();
      final groupActivities = (await repo.getGroupActivities(groupId))
          .where((a) => a.appliesToParty(trip.id))
          .toList();

      allStays.addAll(groupStays);
      allFlights.addAll(groupFlights);
      allActivities.addAll(groupActivities);
      groupItemsCount =
          groupStays.length + groupFlights.length + groupActivities.length;

      for (final stay in groupStays) {
        accessibleDetails.addAll(
          await repo.getAccessibleGroupPartyDetails(
            groupId: groupId,
            itemType: GroupItemType.stay,
            itemId: stay.id,
            myPartyTripId: trip.id,
          ),
        );
      }
      for (final flight in groupFlights) {
        accessibleDetails.addAll(
          await repo.getAccessibleGroupPartyDetails(
            groupId: groupId,
            itemType: GroupItemType.flight,
            itemId: flight.id,
            myPartyTripId: trip.id,
          ),
        );
      }
      for (final activity in groupActivities) {
        accessibleDetails.addAll(
          await repo.getAccessibleGroupPartyDetails(
            groupId: groupId,
            itemType: GroupItemType.activity,
            itemId: activity.id,
            myPartyTripId: trip.id,
          ),
        );
      }
    }

    return _TripOfflineBundle(
      trip: trip,
      stays: allStays,
      flights: allFlights,
      activities: allActivities,
      groupItemsCount: groupItemsCount,
      accessiblePartyDetails: accessibleDetails,
    );
  }

  /// Every file of the trip once, its photo, those of its plans and of the
  /// details of others this user may see, with what it belongs to.
  Map<String, String> _collectFiles(_TripOfflineBundle bundle) {
    final files = <String, String>{};
    void add(List<String> attachments, String source) {
      for (final attachment in attachments) {
        final file = attachment.trim();
        if (file.isNotEmpty) files.putIfAbsent(file, () => source);
      }
    }

    add(bundle.trip.attachments, bundle.trip.title);
    for (final flight in bundle.flights) {
      add(flight.attachments, '${flight.airline} ${flight.flightNumber}'.trim());
    }
    for (final stay in bundle.stays) {
      add(stay.attachments, stay.name);
    }
    for (final activity in bundle.activities) {
      add(activity.attachments, activity.title);
    }
    for (final details in bundle.accessiblePartyDetails) {
      add(details.attachments, details.partyDisplayName);
    }
    add([bundle.trip.coverImageUrl ?? ''], OfflineFile.tripPhoto);
    return files;
  }

  List<String> _collectAttachments(_TripOfflineBundle bundle) =>
      _collectFiles(bundle).keys.toList();
}

// -----------------------------------------------------------------------------
// Riverpod Providers
// -----------------------------------------------------------------------------

final offlineSyncServiceProvider = Provider<OfflineSyncService>((ref) {
  final repo = ref.watch(tripRepositoryProvider);
  return OfflineSyncService(repo: repo);
});

class SyncingTripsNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() => const <String>{};

  void setSyncing(String tripId, bool isSyncing) {
    if (isSyncing) {
      state = {...state, tripId};
    } else {
      state = state.where((id) => id != tripId).toSet();
    }
  }
}

final syncingTripsProvider =
    NotifierProvider<SyncingTripsNotifier, Set<String>>(
        SyncingTripsNotifier.new);

final isTripSyncingProvider = Provider.family<bool, String>((ref, tripId) {
  final syncing = ref.watch(syncingTripsProvider);
  return syncing.contains(tripId);
});

final tripOfflineStatusProvider =
    FutureProvider.family<TripOfflineStatus, String>((ref, tripId) async {
  final service = ref.watch(offlineSyncServiceProvider);
  return await service.checkTripStatus(tripId);
});

final activeTripOfflineStatusProvider = FutureProvider<TripOfflineStatus?>((ref) async {
  final tripId = ref.watch(effectiveActiveTripIdProvider);
  if (tripId == null || tripId.isEmpty) return null;
  final service = ref.watch(offlineSyncServiceProvider);
  return await service.checkTripStatus(tripId);
});
