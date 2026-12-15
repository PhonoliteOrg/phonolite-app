import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:phonolite_vibe/phonolite_vibe.dart';

import 'package:phonolite_app/data/repositories/shuffle_preferences.dart';
import 'package:phonolite_app/data/repositories/preferences_coordinator.dart';
import 'package:phonolite_app/infrastructure/platform/media/native_artwork_access.dart';
import 'package:phonolite_app/application/collections/account_collection_sync.dart';
import 'package:phonolite_app/application/controllers/auth/server_failure_messages.dart';
import 'package:phonolite_app/application/controllers/library/catalog_controller.dart';
import 'package:phonolite_app/application/downloads/offline_download_manager.dart';
import 'package:phonolite_app/application/controllers/settings/download_settings_controller.dart';
import 'package:phonolite_app/application/library/metadata_event_listener.dart';
import 'package:phonolite_app/application/library/offline_artist_metadata_repair_queue.dart';
import 'package:phonolite_app/application/library/track_source_resolver.dart';
import 'package:phonolite_app/application/listening_stats/listening_stats_sync.dart';
import 'package:phonolite_app/application/playback/now_playing_artwork.dart';
import 'package:phonolite_app/application/playback/playback_presence_reporter.dart';
import 'package:phonolite_app/application/playback/server_shuffle_deck.dart';
import 'package:phonolite_app/application/playback/vibe_device_catalogue.dart';
import 'package:phonolite_app/application/playback/vibe_shuffle_deck.dart';
import 'package:phonolite_app/application/workflows/debounced_action.dart';
import 'package:phonolite_app/application/workflows/request_generation.dart';
import 'package:phonolite_app/data/structures/async/serial_action_queue.dart';
import 'package:phonolite_app/application/workflows/revision_snapshot_sync.dart';
import 'package:phonolite_app/data/models/artwork/artwork_preloader.dart';
import 'package:phonolite_app/data/models/artwork/artwork_request.dart';
import 'package:phonolite_app/data/models/auth/account_revisions.dart';
import 'package:phonolite_app/data/models/auth/account_state.dart';
import 'package:phonolite_app/data/models/auth/auth_credentials.dart';
import 'package:phonolite_app/data/models/auth/auth_state.dart';
import 'package:phonolite_app/data/models/auth/session_account.dart';
import 'package:phonolite_app/data/models/auth/local_network_permission_state.dart';
import 'package:phonolite_app/data/models/auth/server_trust.dart';
import 'package:phonolite_app/data/models/collections/account_collection_snapshot.dart';
import 'package:phonolite_app/data/models/collections/local_playlist_entry.dart';
import 'package:phonolite_app/data/models/collections/playlist.dart';
import 'package:phonolite_app/data/models/collections/playlist_image_edit.dart';
import 'package:phonolite_app/data/models/diagnostics/log_entry.dart';
import 'package:phonolite_app/data/models/diagnostics/log_listener.dart';
import 'package:phonolite_app/data/models/library/album.dart';
import 'package:phonolite_app/data/models/library/artist.dart';
import 'package:phonolite_app/data/models/library/artist_browse_snapshot.dart';
import 'package:phonolite_app/data/models/library/artist_credit.dart';
import 'package:phonolite_app/data/models/library/artist_releases.dart';
import 'package:phonolite_app/data/models/library/artist_summary.dart';
import 'package:phonolite_app/data/models/library/local_library_selection.dart';
import 'package:phonolite_app/data/models/library/metadata_update_event.dart';
import 'package:phonolite_app/data/models/library/search_result.dart';
import 'package:phonolite_app/data/models/library/source_track_ref.dart';
import 'package:phonolite_app/data/models/library/track.dart';
import 'package:phonolite_app/data/models/listening_stats/listening_event.dart';
import 'package:phonolite_app/data/models/listening_stats/listening_id.dart';
import 'package:phonolite_app/data/models/listening_stats/listening_report.dart';
import 'package:phonolite_app/data/models/listening_stats/listening_stats_snapshot.dart';
import 'package:phonolite_app/data/models/network/network_connectivity.dart';
import 'package:phonolite_app/data/models/playback/account_playback_snapshot.dart';
import 'package:phonolite_app/data/models/playback/custom_shuffle_settings.dart';
import 'package:phonolite_app/data/models/playback/device_playback_snapshot.dart';
import 'package:phonolite_app/data/models/playback/native_artwork_source.dart';
import 'package:phonolite_app/data/models/playback/native_now_playing_snapshot.dart';
import 'package:phonolite_app/data/models/playback/native_remote_command.dart';
import 'package:phonolite_app/data/models/playback/output_device.dart';
import 'package:phonolite_app/data/models/playback/playback_resume_checkpoint.dart';
import 'package:phonolite_app/data/models/playback/playback_source_context.dart';
import 'package:phonolite_app/data/models/app/action_scope.dart';
import 'package:phonolite_app/data/models/playback/local_playback_source.dart';
import 'package:phonolite_app/data/models/playback/playback_queue_source.dart';
import 'package:phonolite_app/data/models/playback/playback_repeat_mode.dart';
import 'package:phonolite_app/data/models/playback/playback_state.dart';
import 'package:phonolite_app/data/models/playback/shuffle_mode.dart';
import 'package:phonolite_app/data/models/playback/stream_mode.dart';
import 'package:phonolite_app/data/models/playback/offline_queue_source.dart';
import 'package:phonolite_app/data/models/playback/seek_direction.dart';
import 'package:phonolite_app/data/models/playback/shuffle_context.dart';
import 'package:phonolite_app/data/models/playback/shuffle_preset.dart';
import 'package:phonolite_app/data/models/playback/vehicle_item.dart';
import 'package:phonolite_app/data/models/playback/vehicle_request.dart';
import 'package:phonolite_app/data/models/playback/vehicle_response.dart';
import 'package:phonolite_app/data/models/playback/vibe_report.dart';
import 'package:phonolite_app/data/models/preferences/offline_storage_locations.dart';
import 'package:phonolite_app/data/models/server/revision_event.dart';
import 'package:phonolite_app/data/models/server/server_capabilities.dart';
import 'package:phonolite_app/data/models/server/vibe_picks.dart';
import 'package:phonolite_app/data/projections/library/offline_album_group.dart';
import 'package:phonolite_app/data/projections/library/offline_library_views.dart';
import 'package:phonolite_app/data/repositories/library/artist_browse_repository.dart';
import 'package:phonolite_app/data/repositories/library/artist_metadata_repository.dart';
import 'package:phonolite_app/data/repositories/listening_stats_service.dart';
import 'package:phonolite_app/data/storage/auth/auth_storage.dart';
import 'package:phonolite_app/data/storage/auth/server_trust_store.dart';
import 'package:phonolite_app/data/storage/logs/app_log.dart';
import 'package:phonolite_app/data/storage/offline/library/offline_library.dart';
import 'package:phonolite_app/data/storage/playback/playback_resume_storage.dart';
import 'package:phonolite_app/infrastructure/artwork/now_playing_artwork_loader.dart';
import 'package:phonolite_app/infrastructure/audio/engine/audio_engine.dart';
import 'package:phonolite_app/infrastructure/platform/connectivity/connectivity_plus_signal_source.dart';
import 'package:phonolite_app/infrastructure/platform/connectivity/connectivity_signal_source.dart';
import 'package:phonolite_app/infrastructure/platform/media/now_playing_platform_service.dart'
    show NowPlayingPlatformService;
import 'package:phonolite_app/infrastructure/platform/media/vehicle_surface_service.dart';
import 'package:phonolite_app/infrastructure/platform/permissions/local_network_permission_service.dart';
import 'package:phonolite_app/infrastructure/server/server_connection.dart';

export 'package:phonolite_app/data/models/auth/local_network_permission_state.dart';
export 'package:phonolite_app/data/models/app/action_scope.dart';
export 'package:phonolite_app/data/models/playback/local_playback_source.dart';
export 'package:phonolite_app/data/models/playback/playback_queue_source.dart';
export 'package:phonolite_app/data/models/playback/playback_repeat_mode.dart';
export 'package:phonolite_app/data/models/playback/playback_state.dart';
export 'package:phonolite_app/data/models/playback/shuffle_mode.dart';
export 'package:phonolite_app/data/models/playback/stream_mode.dart';

part 'collections/favorites_coordinator.dart';
part 'collections/account_collection_coordinator.dart';
part 'collections/playlist_coordinator.dart';
part 'collections/playlist_source_coordinator.dart';
part 'diagnostics/diagnostics_coordinator.dart';
part 'downloads/download_coordinator.dart';
part 'library/library_coordinator.dart';
part 'library/artist_catalog_coordinator.dart';
part 'library/playback_track_resolver.dart';
part 'library/vehicle_library_coordinator.dart';
part 'listening_stats/listening_stats_coordinator.dart';
part 'local_data/local_data_coordinator.dart';
part 'playback/native_media_coordinator.dart';
part 'playback/gapless_coordinator.dart';
part 'playback/playback_coordinator.dart';
part 'playback/playback_artwork_coordinator.dart';
part 'playback/playback_queue.dart';
part 'playback/playback_resume_coordinator.dart';
part 'playback/playback_resume_restorer.dart';
part 'playback/seek_coordinator.dart';
part 'playback/shuffle_artwork_preloading.dart';
part 'playback/shuffle_context_resolution.dart';
part 'playback/shuffle_coordinator.dart';
part 'playback/shuffle_facade.dart';
part 'playback/stream_recovery_coordinator.dart';
part 'playback/vibe_backends.dart';
part 'playback/vibe_coordinator.dart';
part 'preferences/playback_preference_binding.dart';
part 'session/local_network_permission_coordinator.dart';
part 'session/server_availability_coordinator.dart';
part 'session/session_coordinator.dart';
part 'session/session_identity.dart';
part 'session/account_services_coordinator.dart';

const Object _unset = Object();

/// Owns application workflows and their current state observations.
///
/// State streams support multiple listeners, deliver asynchronously and do not
/// replay an initial value. Read the corresponding getter for the current state;
/// reading and subscribing are separate operations. Operations report failures
/// through their futures or application messages. [close] closes owned streams.
class AppController
    with
        _ListeningStatsFacade,
        _SessionFacade,
        _PreferencesFacade,
        _LocalNetworkPermissionFacade,
        _NativeMediaFacade,
        _SeekFacade,
        _PlaybackFacade,
        _StreamRecoveryFacade,
        _ServerAvailabilityFacade,
        _LibraryFacade,
        _PlaylistFacade,
        _FavoritesFacade,
        _DiagnosticsFacade,
        _LocalDataFacade,
        _PlaybackQueueFacade,
        _ShuffleFacade,
        _PlaybackTrackResolverFacade,
        _VehicleLibraryFacade,
        _DownloadFacade {
  static const Duration storedSessionRestoreTimeout = Duration(seconds: 10);
  static const Duration _storedSessionRequestTimeout = Duration(seconds: 4);
  static const Duration _offlineRefreshTimeout = Duration(seconds: 5);
  static const Duration _seekCompletionGuard = Duration(seconds: 8);
  static const int _seekCompletionToleranceMs = 400;
  static const Duration _interruptedStreamRestartCooldown = Duration(seconds: 8);
  static const int _interruptedStreamRestartPositionToleranceMs = 5000;
  static const int _serverUnavailableHealthFailureThreshold = 2;
  static const List<Duration> _serverReconnectForegroundBackoff = <Duration>[
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 10),
    Duration(seconds: 20),
    Duration(seconds: 30),
  ];
  static const List<Duration> _serverReconnectBackgroundBackoff = <Duration>[
    Duration(seconds: 15),
    Duration(seconds: 30),
    Duration(seconds: 60),
    Duration(seconds: 120),
  ];
  static const Duration _serverReconnectJitterMax = Duration(milliseconds: 750);
  static const Duration _serverLogoutBestEffortTimeout = Duration(milliseconds: 750);

  @override
  late final _DownloadCoordinator _downloadsCoordinator;
  @override
  late final _VehicleLibraryCoordinator _vehicleCoordinator;
  @override
  late final _PlaybackTrackResolver _resolverCoordinator;
  @override
  late final _ShuffleCoordinator _shuffleCoordinator;
  late final _VibeCoordinator _vibeCoordinator;
  @override
  late final _PlaybackQueue _queueCoordinator;
  @override
  late final _LocalDataCoordinator _localDataCoordinator;
  @override
  late final _DiagnosticsCoordinator _diagnosticsCoordinator;
  @override
  late final _FavoritesCoordinator _favoritesCoordinator;
  late final _AccountCollectionCoordinator _collectionCoordinator;
  late final _AccountServicesCoordinator _accountServices;
  late final _PlaybackResumeCoordinator _resumeCoordinator;
  @override
  late final _PlaylistCoordinator _playlistsCoordinator;
  late final _PlaylistSourceCoordinator _playlistSources;
  @override
  late final _LibraryCoordinator _libraryCoordinator;
  @override
  late final _ServerAvailabilityCoordinator _availabilityCoordinator;
  @override
  late final _StreamRecoveryCoordinator _recoveryCoordinator;
  @override
  late final _PlaybackCoordinator _playbackCoordinator;
  late final _PlaybackArtworkCoordinator _playbackArtworkCoordinator;
  late final _GaplessCoordinator _gaplessCoordinator;
  @override
  late final _SeekCoordinator _seekCoordinator;
  @override
  late final _NativeMediaCoordinator _nativeCoordinator;
  @override
  late final _LocalNetworkPermissionCoordinator _permissionsCoordinator;
  @override
  late final _PlaybackPreferenceBinding _playbackPreferences;
  @override
  late final _SessionCoordinator _sessionCoordinator;
  @override
  late final _ListeningStatsCoordinator _statsCoordinator;
  late final CatalogController catalog = CatalogController(connection);
  Future<void>? _initialization;
  Future<void>? _shutdown;
  bool _initialized = false;
  bool _startupBegun = false;
  final ServerConnection connection;
  final ConnectivitySignalSource _connectivitySignalSource;
  late final OfflineLibraryStorage _offlineStorage;
  late final OfflineDownloadManager _offlineDownloadManager;
  final AudioEngineFactory _audioEngineFactory;
  final NowPlayingPlatformService _nowPlayingPlatform;
  final NowPlayingArtwork _artwork;
  final ArtworkPreloader? _shuffleArtworkPreloader;
  final VehicleSurfaceService _vehicleSurface;
  final LocalNetworkPermissionService _localNetworkPermissions;
  final AuthStorage _authStorage;
  final PreferencesCoordinator _preferences;
  final PlaybackResumeStorage _playbackResumeStorage;
  final bool _resumeDeviceStorageEnabled;
  final ListeningStatsService _listeningStats;
  final DateTime Function() _playbackClock;
  late final LogListener _logListener;
  bool _disposed = false;

  AppController({
    required this.connection,
    this._audioEngineFactory = AudioEngine.new,
    OfflineDownloadManager? offlineDownloadManager,
    OfflineLibraryStorage? offlineStorage,
    this._authStorage = const AuthStorage(),
    PreferencesCoordinator? preferences,
    PlaybackResumeStorage? playbackResumeStorage,
    ConnectivitySignalSource? connectivitySignalSource,
    NowPlayingPlatformService? nowPlayingPlatformService,
    NowPlayingArtworkLoader? nowPlayingArtworkLoader,
    this._shuffleArtworkPreloader,
    VehicleSurfaceService? vehicleSurfaceService,
    LocalNetworkPermissionService? localNetworkPermissionService,
    ListeningStatsService? listeningStatsService,
    DownloadSettingsController? downloadSettings,
    DateTime Function()? playbackClock,
    VibePickerStarter? vibePicker,
  }) : _playbackClock = playbackClock ?? DateTime.now,
       _listeningStats =
           listeningStatsService ?? ListeningStatsService(inMemory: Platform.environment.containsKey('FLUTTER_TEST')),
       _preferences = preferences ?? downloadSettings?.preferences ?? PreferencesCoordinator(),
       _playbackResumeStorage = playbackResumeStorage ?? PlaybackResumeStorage(),
       _resumeDeviceStorageEnabled = playbackResumeStorage != null || !Platform.environment.containsKey('FLUTTER_TEST'),
       _connectivitySignalSource = connectivitySignalSource ?? ConnectivityPlusSignalSource(),
       _nowPlayingPlatform = nowPlayingPlatformService ?? NowPlayingPlatformService(),
       _artwork = NowPlayingArtwork(loader: nowPlayingArtworkLoader ?? NowPlayingArtworkLoader(connection: connection)),
       _vehicleSurface = vehicleSurfaceService ?? VehicleSurfaceService(),
       _localNetworkPermissions = localNetworkPermissionService ?? LocalNetworkPermissionService() {
    _offlineStorage = offlineStorage ?? OfflineLibraryStorage(preferences: _preferences);
    _offlineDownloadManager =
        offlineDownloadManager ??
        OfflineDownloadManager(
          connection: connection,
          storage: _offlineStorage,
          qualityProvider: () async {
            if (downloadSettings != null) {
              await downloadSettings.initialize();
              return downloadSettings.settings.quality;
            }
            await _preferences.downloads.load();
            return _preferences.downloads.value.quality;
          },
        );
    final artworkAccess = NativeArtworkAccess(connection);
    _vehicleSurface.artworkAccess = artworkAccess;
    _nowPlayingPlatform.artworkAccess = artworkAccess;

    // Create state owners in the same zone as the parent and before UI subscriptions.
    _downloadsCoordinator = _DownloadCoordinator(this);
    _playlistSources = _PlaylistSourceCoordinator(this);
    _vehicleCoordinator = _VehicleLibraryCoordinator(this);
    _resolverCoordinator = _PlaybackTrackResolver(this);
    _shuffleCoordinator = _ShuffleCoordinator(this);
    _vibeCoordinator = _VibeCoordinator(this, vibePicker ?? NativeVibePicker.start);
    _queueCoordinator = _PlaybackQueue(this);
    _localDataCoordinator = _LocalDataCoordinator(this);
    _diagnosticsCoordinator = _DiagnosticsCoordinator(this);
    _favoritesCoordinator = _FavoritesCoordinator(this);
    _playlistsCoordinator = _PlaylistCoordinator(this);
    _collectionCoordinator = _AccountCollectionCoordinator(this);
    _accountServices = _AccountServicesCoordinator(this);
    _resumeCoordinator = _PlaybackResumeCoordinator(this);
    _libraryCoordinator = _LibraryCoordinator(this);
    _availabilityCoordinator = _ServerAvailabilityCoordinator(this);
    _recoveryCoordinator = _StreamRecoveryCoordinator(this);
    _playbackCoordinator = _PlaybackCoordinator(this);
    _playbackArtworkCoordinator = _PlaybackArtworkCoordinator(this);
    _gaplessCoordinator = _GaplessCoordinator(this);
    _seekCoordinator = _SeekCoordinator(this);
    _nativeCoordinator = _NativeMediaCoordinator(this);
    _permissionsCoordinator = _LocalNetworkPermissionCoordinator(this);
    _playbackPreferences = _PlaybackPreferenceBinding(this);
    _sessionCoordinator = _SessionCoordinator(this);
    _statsCoordinator = _ListeningStatsCoordinator(this);

    _logListener = _addLogEntry;
    _playbackState = PlaybackState(
      track: null,
      isPlaying: false,
      isLoading: false,
      position: Duration.zero,
      duration: Duration.zero,
      bufferRatio: 0.0,
      volume: 1.0,
      shuffleMode: ShuffleMode.off,
      shuffleScope: ActionScope.server,
      repeatMode: PlaybackRepeatMode.off,
      streamMode: StreamMode.auto,
      bitrateKbps: null,
      streamQuality: null,
      streamConnected: false,
      streamRttMs: null,
      queueSource: PlaybackQueueSource.none,
      queueSourcePlaylistId: null,
      localPlaybackSource: LocalPlaybackSource.none,
      isLocalPlayback: false,
    );

    _stats = StatsResponse(
      year: DateTime.now().toUtc().year,
      month: null,
      totalMinutes: 0,
      topArtists: [],
      topTracks: [],
      topGenres: [],
    );
  }

  bool get isInitialized => _initialized;

  /// True after an authoritative snapshot for the current server account.
  bool get serverCollectionsLoaded => _collectionCoordinator.hasSnapshot;

  List<ShufflePreset> get shufflePresets => _accountServices.presets;

  AccountState? get accountState => _accountServices.state;

  Stream<AccountState?> get accountStateStream => _accountServices.accountChanges;

  Stream<List<ShufflePreset>> get shufflePresetsStream => _accountServices.changes;

  bool get shufflePresetsAvailable => _accountServices.presetsAvailable;

  bool get sessionManagementAvailable => _accountServices.sessionsAvailable;

  /// Whether the signed-in server offers VIBE shuffle.
  bool get vibeShuffleAvailable => _accountServices.vibeAvailable;

  /// Whether enough downloaded songs had VIBE vectors for VIBE offline when last checked.
  bool get localVibeShuffleAvailable => _vibeCoordinator.deviceReady;

  /// Checks whether enough downloaded songs have VIBE vectors for VIBE offline.
  Future<bool> refreshLocalVibeShuffle() => _vibeCoordinator.refreshDevice();

  Future<void> loadShufflePresets() => _accountServices.loadPresets();

  Future<void> saveShufflePreset({
    String? id,
    required String name,
    required List<String> artistIds,
    required List<String> genres,
    int? expectedRevision,
  }) => _accountServices.savePreset(
    id: id,
    name: name,
    artistIds: artistIds,
    genres: genres,
    expectedRevision: expectedRevision,
  );

  Future<void> deleteShufflePreset(ShufflePreset preset) => _accountServices.deletePreset(preset);

  Future<void> applyShufflePreset(ShufflePreset preset) => _accountServices.applyPreset(preset);

  Future<void> importCustomShufflePreset() => _accountServices.importPreset();

  Future<int> signOutOtherDevices() => _accountServices.revokeOthers();

  Future<void> signOutAllDevices() => _accountServices.revokeAll();

  /// Stable authenticated account scope when the server supplies its identity.
  String? get artworkAccountScope => authState.account?.artworkScope;

  AudioEngine get _audioEngine => _audio ?? (throw StateError('Call initialize() before using playback'));

  bool get statsCollectionEnabled => _listeningStats.enabled;

  int get pendingStatsCount => _listeningStats.pendingCount;

  DateTime? get statsLastSyncedAt => _listeningStats.lastSyncedAt;

  Stream<List<OfflineTrackDownload>> get offlineDownloadsStream => _offlineDownloadManager.stream;

  Stream<OfflineDownloadSnapshot> get offlineDownloadSnapshotStream => _offlineDownloadManager.downloadSnapshotStream;

  Stream<OfflineLibrarySnapshot> get offlineLibrarySnapshotStream => _offlineDownloadManager.librarySnapshotStream;

  Stream<List<Track>> get localLikedStream => _offlineDownloadManager.localLikedStream;

  Stream<List<Playlist>> get localPlaylistsStream => _offlineDownloadManager.localPlaylistsStream;

  Stream<List<Track>> get localPlaylistTracksStream => _offlineDownloadManager.localPlaylistTracksStream;

  List<OfflineTrackDownload> get offlineDownloads => _offlineDownloadManager.downloads;

  OfflineDownloadSnapshot get offlineDownloadSnapshot => _offlineDownloadManager.downloadSnapshot;

  OfflineLibrarySnapshot get offlineLibrarySnapshot => _offlineDownloadManager.librarySnapshot;

  List<OfflineDownloadJob> get offlineDownloadJobs => _offlineDownloadManager.jobs;

  List<Track> get offlineTracks => _offlineDownloadManager.localDownloadedTracks();

  List<Track> get localLiked => _offlineDownloadManager.localLiked;

  List<Playlist> get localPlaylists => _offlineDownloadManager.localPlaylists;

  List<Track> get localPlaylistTracks => _offlineDownloadManager.localPlaylistTracks;

  CustomShuffleSettings get customShuffleSettings => CustomShuffleSettings(
    artistIds: customShuffleArtistIds,
    genres: customShuffleGenres,
    localArtistIds: localCustomShuffleArtistIds,
    localGenres: localCustomShuffleGenres,
  );

  bool get localNetworkPermissionSupported => _localNetworkPermissions.isSupported;

  /// Starts owned audio, storage, platform subscriptions and timers once.
  /// Construction alone is inert. Injected dependencies are owned by this
  /// controller and are released by [close], including on startup failure.
  Future<void> initialize() {
    if (_disposed) {
      return Future<void>.error(StateError('Controller is closed'));
    }

    return _initialization ??= _initialize();
  }

  void dispose() => unawaited(close());

  /// Awaitable, idempotent release of resources, including partial startup.
  Future<void> close() => _shutdown ??= _close();

  Future<void> openAppSettings() async {
    if (!localNetworkPermissionSupported) {
      return;
    }

    try {
      await _localNetworkPermissions.openAppSettings();
    } on Object catch (error) {
      // Best effort: the settings shortcut is a convenience; the user can open Settings manually.
      AppLogger.warning('Opening app settings failed: $error');
    }
  }

  void handleAppLifecycleState(AppLifecycleState state) {
    if (_disposed || !_startupBegun) {
      return;
    }

    final wasForeground = _appInForeground;

    _appInForeground = state == AppLifecycleState.resumed;
    if (!_appInForeground) {
      _resumeCoordinator.progress(force: true);
    }

    if (_appInForeground && !wasForeground) {
      unawaited(_availabilityCoordinator._refreshConnectivitySnapshot());
      _collectionCoordinator.refresh();
      _accountServices.refresh();
      unawaited(_listeningSync?.sync(immediate: true) ?? Future<void>.value());
    }

    if (state == AppLifecycleState.detached) {
      _accountServices.stopPlaybackPresence();
      // The process is being detached, so nothing can wait for the stop; report its failure here.
      unawaited(
        _audioEngine.stop().catchError((Object error) {
          AppLogger.warning('Stopping audio on app detach failed: $error');
        }),
      );
      _closeStreamControl();
    }

    if (_authState.status != SessionStatus.serverUnavailable) {
      return;
    }

    if (_appInForeground && !wasForeground) {
      unawaited(_triggerImmediateServerReconnect(reason: 'app resumed'));

      return;
    }

    if (_appInForeground != wasForeground) {
      _serverReconnectTimer?.cancel();
      _serverReconnectTimer = null;
      _scheduleServerReconnect();
    }
  }

  Future<void> _initialize() async {
    _startupBegun = true;

    try {
      AppLogger.instance.attach(_logListener, includeHistory: true);
      connection.onTransportFailure = _handleServerTransportFailure;

      _carPlayOfflineLibrarySubscription = _offlineDownloadManager.librarySnapshotStream.listen((_) {
        _scheduleCarPlayStateUpdate();
        _resumeCoordinator.reconcileLocal();
      });
      _carPlayLocalLikedSubscription = _offlineDownloadManager.localLikedStream.listen((_) {
        _scheduleCarPlayStateUpdate();
        _resumeCoordinator.reconcileLocal();
      });
      _carPlayLocalPlaylistsSubscription = _offlineDownloadManager.localPlaylistsStream.listen((_) {
        _scheduleCarPlayStateUpdate();
        _resumeCoordinator.reconcileLocal();
      });

      _audio = _audioEngineFactory(
        onMessage: _pushMessage,
        onStats: _handleAudioStats,
        onComplete: _handleTrackFinished,
        onStarted: _handleAudioStarted,
        onState: _handleAudioEngineState,
      );
      _audio!.onListeningSegment = _recordListeningSegment;
      _audio!.onGaplessTransition = _gaplessCoordinator.transitioned;
      _audio!.onGaplessPreparationFailed = _gaplessCoordinator.preparationFailed;
      _audio!.onGaplessBuffering = _gaplessCoordinator.buffering;
      await _audio!.initialize();

      _configureLocalNetworkPermissions();
      _configureNowPlaying();
      _configureCarPlay();
      _configureConnectivitySignals();
      _startHealthMonitor();
      final shuffleLoaded = _ensureCustomShuffleSettingsLoaded(force: true);

      await Future.wait([
        _initializeListeningStats(),
        _loadOfflineLibraryAtStartup(),
        loadOfflineStorageLocations(),
        shuffleLoaded,
        _loadPlaybackPreferences(),
      ]);

      await _resumeCoordinator.initialize();

      if (!_disposed) {
        _initialized = true;
      }
    } on Object catch (_) {
      if (_disposed) {
        return;
      }

      await close();

      rethrow;
    }
  }

  void _handleAudioStats(
    Duration position,
    Duration bufferedAhead,
    double? bitrateKbps,
    int? rttMs,
    bool isLocalPlayback,
  ) {
    if (_disposed) {
      return;
    }

    if (!_audioOutputStarted && _playbackState.isPlaying && !_audioEngine.isPaused) {
      _audioOutputStarted = true;
      _queueCoordinator._ignoreCompleteUntil = null;
      _accountServices.reportStartedTrack();
      _updatePlayback(isLoading: false, nowPlaying: false);
    }

    final duration = _playbackState.duration;
    var rawClamped = position;

    if (duration != Duration.zero && position > duration) {
      rawClamped = duration;
    }

    final correctedPositionMs = _correctReportedPositionMs(rawClamped.inMilliseconds);
    final clamped = Duration(milliseconds: correctedPositionMs);

    _actualPositionMs = correctedPositionMs;
    _updateDisplayPosition(_actualPositionMs);
    _maybeClearSeekHold(clamped);
    _updateBufferedEndHighWater(
      duration: duration,
      position: Duration(milliseconds: _actualPositionMs),
      bufferedAhead: bufferedAhead,
    );

    final displayBufferRatio = _displayBufferRatio(duration: duration);
    final nextRtt = rttMs ?? _playbackState.streamRttMs;

    _updatePlayback(
      position: Duration(milliseconds: _displayPositionMs),
      bufferRatio: displayBufferRatio,
      bitrateKbps: isLocalPlayback ? null : bitrateKbps,
      streamQuality: isLocalPlayback ? null : _audioEngine.streamQuality,
      streamConnected: !isLocalPlayback,
      streamRttMs: isLocalPlayback ? null : nextRtt,
      isLocalPlayback: isLocalPlayback,
    );
    _recoveryCoordinator.noteHealthyPlayback(clamped, bufferedAhead);
    _maybeAutoAdvance(clamped, bufferedAhead);
    _resumeCoordinator.progress();
    _gaplessCoordinator.prepare();
  }

  void _handleAudioStarted() {
    if (_disposed) {
      return;
    }

    if (!_audioOutputStarted) {
      _audioOutputStarted = true;
      _queueCoordinator._ignoreCompleteUntil = null;
      _accountServices.reportStartedTrack();
      _updatePlayback(isLoading: false);
      // The push logs its own platform failures, so the engine callback does not wait on it.
      unawaited(_pushNowPlayingUpdate(force: true));
    }
    _gaplessCoordinator.prepare();
  }

  Future<void> _close() async {
    _gaplessCoordinator.invalidate();
    _accountServices.stopPlaybackPresence();
    await _resumeCoordinator.close();
    _disposed = true;
    _shuffleCoordinator._clearServerShuffleSession();
    _initialized = false;
    _sessionRestores.advance();

    _statsRefreshDebounce.cancel();
    await _listeningSync?.close();
    await _listeningSubscription?.cancel();

    if (_startupBegun) {
      connection.onTransportFailure = null;
    }

    final metadataEventsStopped = _stopMetadataEventListener();
    final collectionEventsStopped = _collectionCoordinator.stop();
    final accountEventsStopped = _accountServices.close();
    final libraryResourcesClosed = closeLibraryMemoryResources();

    final clearNowPlaying = _startupBegun ? _clearNowPlaying() : Future<void>.value();

    _artwork.clear();

    _healthTimer?.cancel();
    _healthTimer = null;
    _stopServerReconnectLoop(resetAttempts: true);

    _isScrubbing = false;
    _seekRequests.advance();
    _playbackStarts.advance();
    _wantsPlayback = false;

    _streamRecoveryTimer?.cancel();
    _streamRecoveryTimer = null;

    _carPlayStateDebounce.cancel();
    final preferencesFlushed = _preferences.closePlayback();

    final cancellations = <Future<void>>[
      _availabilityCoordinator._stopConnectivitySignals(),
      if (_carPlayOfflineLibrarySubscription != null) _carPlayOfflineLibrarySubscription!.cancel(),
      if (_carPlayLocalLikedSubscription != null) _carPlayLocalLikedSubscription!.cancel(),
      if (_carPlayLocalPlaylistsSubscription != null) _carPlayLocalPlaylistsSubscription!.cancel(),
    ];

    if (_startupBegun) {
      _nowPlayingPlatform.dispose();
      _vehicleSurface.dispose();
      _localNetworkPermissions.dispose();
    }

    AppLogger.instance.detach(_logListener);
    _messageUpdateTimer?.cancel();
    _messageUpdateTimer = null;

    // Broadcast controllers complete close() once the done event is delivered; it cannot
    // fail, and listeners that never finish must not stall shutdown, so it is not awaited.
    for (final controller in <StreamController<Object?>>[
      _artistsController,
      _albumsController,
      _artistReleasesController,
      _tracksController,
      _playlistsController,
      _playlistTracksController,
      _likedController,
      _statsController,
      _statsCollectionController,
      _searchController,
      _artistUpdatesController,
      _albumUpdatesController,
      _messageController,
      _playbackController,
      _authController,
      _localNetworkPermissionController,
      _offlineStorageLocationsController,
      _collectionListModeController,
      _artistsLoadingController,
      _albumsLoadingController,
      _tracksLoadingController,
      _searchLoadingController,
    ]) {
      unawaited(controller.close());
    }
    _closeStreamControl();

    try {
      await Future.wait([
        clearNowPlaying,
        libraryResourcesClosed,
        metadataEventsStopped,
        collectionEventsStopped,
        accountEventsStopped,
        _playbackPreferences.close(),
        ...cancellations,
        if (_audio != null) _audio!.dispose(),
        _offlineDownloadManager.dispose(),
        preferencesFlushed,
      ]);
    } finally {
      // Listening history is flushed even when another owner failed to shut down.
      _listeningClosed = true;

      if (_audio != null) {
        _audio!.onListeningSegment = null;
      }

      await _listeningStats.close();
    }
  }
}
