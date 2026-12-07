part of '../app_controller.dart';

class _SessionCoordinator {
  final AppController _host;
  AuthCredentials? _savedCredentials;
  final _savedCredentialsWrites = SerialActionQueue();
  bool _resettingUserPassword = false;
  bool _restoringSession = false;
  bool _savedCredentialsInvalidated = false;
  int _savedCredentialsRevision = 0;
  final _sessionRestores = RequestGeneration();
  final _serverProbes = RequestGeneration();
  final _passwordLogins = RequestGeneration();
  String? _passwordLoginOrigin;
  final _disconnectingServerOrigins = <String>{};
  final _authController = StreamController<AuthState>.broadcast();
  AuthState _authState;
  int _artistListSessionRevision = -1;

  _SessionCoordinator(this._host) : _authState = AuthState(isAuthorized: false, baseUrl: _host.connection.baseUrl);

  Stream<AuthState> get authStream => _authController.stream;

  AuthState get authState => _authState;

  bool get hasSavedCredentials => _savedCredentials != null;

  String? get savedUsername => _savedCredentials?.username;

  String? get savedBaseUrl => _savedCredentials?.baseUrl;

  bool get canUseServer => _authState.isAuthorized;

  bool get canResetUserPassword =>
      !_host._disposed &&
      !_resettingUserPassword &&
      _authState.isAuthorized &&
      _authState.baseUrl == _host.connection.baseUrl &&
      _host.connection.canChangeOwnPassword;

  bool get _canAttemptRemotePlayback => _host.connection.hasCredential && _authState.hasSession;

  bool get _shouldAutoReconnectServer =>
      _authState.status == SessionStatus.serverUnavailable && _host.connection.hasCredential;

  Future<void> loginWithPassword({
    required String baseUrl,
    required String username,
    required String password,
    bool rememberMe = false,
  }) async {
    _host._gaplessCoordinator.invalidate();
    final origin = ServerTrust.origin(Uri.parse(baseUrl));
    if (_host._disposed || _disconnectingServerOrigins.contains(origin)) {
      return;
    }

    final generation = _passwordLogins.advance();
    _sessionRestores.advance();
    _restoringSession = false;
    _passwordLoginOrigin = origin;
    int? authenticatedRevision;
    String? authenticatedToken;

    bool isCurrent() =>
        !_host._disposed &&
        _passwordLogins.isCurrent(generation) &&
        !_disconnectingServerOrigins.contains(origin) &&
        (authenticatedRevision == null ||
            (_host.connection.sessionRevision == authenticatedRevision &&
                _host.connection.token == authenticatedToken &&
                ServerTrust.origin(Uri.parse(_host.connection.baseUrl)) == origin));

    _host.connection.setToken(null);
    _setSessionStatus(SessionStatus.checking, error: null);

    try {
      if (_host._listeningStats.storageError == null) {
        await _host._listeningStats.setAccount();
        if (!isCurrent()) {
          return;
        }
      }

      _host._listeningSessionContext = null;

      final playingTrack = _host._playbackState.track;

      if (playingTrack != null) {
        _host._prepareListeningSession(playingTrack, newSession: true, updateActive: true);
      }

      _setSessionStatus(SessionStatus.checking, error: null);
      _host.connection.setBaseUrl(baseUrl);

      final token = await _host.connection.login(username: username, password: password);
      if (!isCurrent()) {
        return;
      }

      authenticatedRevision = _host.connection.sessionRevision;
      authenticatedToken = token;
      if (!isCurrent()) {
        return;
      }

      await _host._refreshServerPorts();
      if (!isCurrent()) {
        return;
      }

      _host._serverHealthFailureCount = 0;
      _setAuthorized(true, error: null);

      await _host._loadPlaybackSettings();
      if (!isCurrent()) {
        return;
      }

      _host._resumeOfflineWorkInBackground();

      if (rememberMe) {
        final credentials = AuthCredentials(
          baseUrl: _host.connection.baseUrl,
          token: token,
          username: username,
          serverId: _authState.account?.serverId,
          userId: _authState.account?.userId,
          trust: _host.connection.trust!,
        );

        try {
          await _storeSavedCredentials(credentials);
        } on Object catch (err) {
          if (isCurrent()) {
            _reportSavedCredentialsFailure('remember this sign-in on this device', err);
          }
        }
      } else {
        try {
          await _clearSavedCredentials();
        } on Object catch (err) {
          if (isCurrent()) {
            _reportSavedCredentialsFailure('remove the previously saved sign-in', err);
          }
        }
      }
    } on ApiException catch (err) {
      if (!isCurrent()) {
        return;
      }

      final message = '${_host._formatApiError(err)} (OPAQUE sign-in)';

      _setSessionStatus(SessionStatus.serverReachable, error: message);
      _host._pushMessage('Login failed: $message', level: LogLevel.error);
    } on Object catch (err) {
      if (!isCurrent()) {
        return;
      }

      _setSessionStatus(SessionStatus.offline, error: serverFailureMessage(err));
      _host._pushMessage('Login failed: $err', level: LogLevel.error);
    } finally {
      if (_passwordLogins.isCurrent(generation)) {
        _passwordLoginOrigin = null;
      }
    }
  }

  void loginWithToken({required String baseUrl, required String token}) {
    _host._gaplessCoordinator.invalidate();
    if (_disconnectingServerOrigins.contains(ServerTrust.origin(Uri.parse(baseUrl)))) {
      return;
    }

    _passwordLogins.advance();
    _sessionRestores.advance();
    _restoringSession = false;
    _passwordLoginOrigin = null;
    _authState = _authState.copyWith(account: null);
    _host._listeningSessionContext = null;
    _host._audio?.configureListening(null, discardPending: false);

    final resetStatsAccount = _host._listeningStats.storageError == null
        ? _host._listeningStats.setAccount()
        : Future<void>.value();

    _host.connection.setBaseUrl(baseUrl);
    _host.connection.setToken(token);
    _host._serverHealthFailureCount = 0;
    _setAuthorized(true, error: null);
    final sessionRevision = _host.connection.sessionRevision;

    Future<void> initializeTokenSession() async {
      await resetStatsAccount;
      if (!_isServerSessionCurrent(sessionRevision)) {
        return;
      }

      final playingTrack = _host._playbackState.track;

      if (!_host._disposed && playingTrack != null) {
        _host._prepareListeningSession(playingTrack, newSession: true, updateActive: true);
      }

      await _host._refreshLocalStats();
      if (!_isServerSessionCurrent(sessionRevision)) {
        return;
      }

      await _host._refreshServerPorts();
      if (!_isServerSessionCurrent(sessionRevision)) {
        return;
      }

      await _host._loadPlaybackSettings();
      if (!_isServerSessionCurrent(sessionRevision)) {
        return;
      }

      await _host._offlineDownloadManager.resumePausedForCurrentServer();
      if (!_isServerSessionCurrent(sessionRevision)) {
        return;
      }

      _host._repairOfflineMetadataInBackground();
    }

    Future<void> initializeTokenSessionSafely() async {
      try {
        await initializeTokenSession();
      } on Object catch (error) {
        if (_isServerSessionCurrent(sessionRevision)) {
          _host._pushMessage('Could not finish preparing the session: $error', level: LogLevel.warning);
        }
      }
    }

    // Token sign-in is synchronous for callers; follow-up preparation reports its own failure.
    unawaited(initializeTokenSessionSafely());
  }

  Future<bool> probeServer(String input) async {
    final generation = _serverProbes.advance();

    bool isCurrent() => !_host._disposed && _serverProbes.isCurrent(generation);

    _setSessionStatus(SessionStatus.checking, error: null);

    try {
      final resolved = await _host.connection.resolveBaseUrl(input);
      if (!isCurrent()) {
        return false;
      }

      if (_disconnectingServerOrigins.contains(ServerTrust.origin(Uri.parse(resolved)))) {
        _setSessionStatus(SessionStatus.offline, error: 'Disconnecting from this server. Try again.');

        return false;
      }

      var identityChanged = false;
      try {
        await _host.connection.verifyServerConnection(resolved);
      } on ServerConnectionCheckException catch (error) {
        if (error.reason != ServerConnectionFailure.identityChanged) {
          rethrow;
        }

        // Reachability cannot trust this key. Only password sign-in can verify
        // it against the saved OPAQUE identity and commit a replacement pin.
        identityChanged = true;
      }

      if (!isCurrent()) {
        return false;
      }

      _host.connection.setBaseUrl(resolved);
      _host._serverHealthFailureCount = 0;
      // Reachability is confirmed; OPAQUE sign-in authenticates the account and
      // establishes server trust before any credentials or tokens can be used.
      _setSessionStatus(
        SessionStatus.serverReachable,
        error: identityChanged ? 'Server keys changed. Sign in again to verify the new server key.' : null,
      );

      return true;
    } on Object catch (err) {
      if (!isCurrent()) {
        return false;
      }

      final message = serverFailureMessage(err);

      _setSessionStatus(SessionStatus.offline, error: message);
      _host._pushMessage('Server connection failed: $message', level: LogLevel.warning);

      return false;
    }
  }

  Future<void> logout() async {
    final serverBaseUrl = _host.connection.baseUrl;
    final origin = ServerTrust.origin(Uri.parse(serverBaseUrl));
    if (!_disconnectingServerOrigins.add(origin)) {
      return;
    }

    _passwordLogins.advance();
    _passwordLoginOrigin = null;
    _serverProbes.advance();
    _sessionRestores.advance();
    _restoringSession = false;
    _savedCredentialsRevision++;
    final saved = _savedCredentials;
    if (saved != null && ServerTrust.origin(Uri.parse(saved.baseUrl)) == origin) {
      _savedCredentialsInvalidated = true;
      _savedCredentials = null;
    }

    final preserveLocalPlayback = _host._playbackState.isLocalPlayback && _host._playbackState.track != null;

    // The listener reports its own cancellation failures.
    unawaited(_host._stopMetadataEventListener());
    _host._accountServices.stopPlaybackPresence();
    final serverLogout = _requestServerLogout();
    _pauseDownloadsForDisconnectedServer(serverBaseUrl);

    // The revocation request captures its bearer token now. Clear the local
    // token immediately, but keep the pin until its bounded request finishes.
    _host.connection.setToken(null);
    _host._serverHealthFailureCount = 0;
    _host._serverReconnectAttempt = 0;
    _setSessionStatus(SessionStatus.offline, error: null);
    _host._quicPort = null;

    if (preserveLocalPlayback) {
      _host._closeStreamControl();
    } else {
      _clearPlaybackForServerDisconnect();
    }

    await serverLogout;
    _host.connection.forgetTrust(serverBaseUrl);
    final disconnectedRevision = _host.connection.sessionRevision;

    try {
      await Future.wait<void>([
        _host._detachListeningAccount(expectedSessionRevision: disconnectedRevision),
        _queueSavedCredentialsWrite(() => _host._authStorage.clearForServer(serverBaseUrl)),
        ServerTrustStore.remove(serverBaseUrl),
      ]);
      if (!_host._disposed && _host.connection.sessionRevision == disconnectedRevision) {
        _host.connection.setBaseUrl('');
        _setSessionStatus(SessionStatus.offline, error: null);
      }
    } finally {
      _savedCredentialsRevision++;
      _disconnectingServerOrigins.remove(origin);
    }
  }

  Future<void> resetUserPassword({required String currentPassword, required String newPassword}) async {
    if (!_host.canResetUserPassword) {
      throw PasswordChangeException('Connect to your authenticated server before resetting your password.');
    }

    final baseUrl = _host.connection.baseUrl;
    final token = _host.connection.token;
    final revision = _host.connection.sessionRevision;

    bool sessionIsCurrent() =>
        _host.connection.baseUrl == baseUrl &&
        _host.connection.token == token &&
        _host.connection.sessionRevision == revision;

    _resettingUserPassword = true;

    try {
      await _host.connection.changeOwnPassword(currentPassword: currentPassword, newPassword: newPassword);

      if (!sessionIsCurrent()) {
        throw PasswordChangeException(
          'Your server session changed. Return to settings before resetting your password.',
        );
      }
    } on PasswordChangeException catch (error) {
      if (error.requiresSignIn && sessionIsCurrent()) {
        await _signOutAfterPasswordReset();
      }

      rethrow;
    } finally {
      _resettingUserPassword = false;
    }
  }

  Future<AuthCredentials?> _loadSavedCredentials() async {
    if (_savedCredentialsInvalidated) {
      return null;
    }

    if (_savedCredentials != null) {
      return _savedCredentials;
    }

    final revision = _savedCredentialsRevision;
    final credentials = await _host._authStorage.read();

    if (_savedCredentialsInvalidated || revision != _savedCredentialsRevision) {
      return _savedCredentials;
    }

    if (credentials != null &&
        _disconnectingServerOrigins.contains(ServerTrust.origin(Uri.parse(credentials.baseUrl)))) {
      return null;
    }

    _savedCredentials = credentials;

    return credentials;
  }

  Future<void> restoreSession() async {
    if (_restoringSession || _authState.isAuthorized) {
      return;
    }

    _restoringSession = true;
    final revision = _sessionRestores.advance();

    _setSessionStatus(SessionStatus.checking, error: null);

    try {
      await _restoreSessionInternal(revision, Stopwatch()..start()).timeout(AppController.storedSessionRestoreTimeout);
    } on TimeoutException {
      if (_isRestoreSessionCurrent(revision)) {
        _sessionRestores.advance();
        _restoringSession = false;
        _host._pushMessage(
          'Auto-login timed out after ${AppController.storedSessionRestoreTimeout.inSeconds}s.',
          level: LogLevel.warning,
        );
        _setSessionStatus(SessionStatus.serverUnavailable, error: 'Saved server unavailable');
      }
    } finally {
      if (_isRestoreSessionCurrent(revision)) {
        _restoringSession = false;
      }
    }
  }

  Future<void> startFreshLoginFlow() async {
    await _host.logout();
  }

  Future<void> requireSignIn({String reason = 'Server keys changed. Sign in again to verify the new server key.'}) =>
      _signOutAfterPasswordReset(reason: reason, requiresSignIn: true);

  void _cancelPasswordLoginForServer(String url) {
    if (_passwordLoginOrigin == ServerTrust.origin(Uri.parse(url))) {
      _passwordLogins.advance();
      _passwordLoginOrigin = null;
    }
  }

  Future<void> _signOutAfterPasswordReset({String? reason, bool requiresSignIn = false}) async {
    // Invalidate restoration before the first await. An expired/revoked session
    // cannot authorize logout, so there is no additional request to send.
    _sessionRestores.advance();
    _restoringSession = false;

    final serverBaseUrl = _host.connection.baseUrl;
    _cancelPasswordLoginForServer(serverBaseUrl);

    _host.connection.setToken(null);
    final disconnectedRevision = _host.connection.sessionRevision;
    // Attach the failure policy now: the clear is awaited only after the
    // disconnect steps below, and an unobserved failure would escape the zone.
    final clearSavedCredentials = _clearSavedCredentials().catchError(
      (Object err) => _reportSavedCredentialsFailure('remove the saved sign-in', err),
    );

    if (_host._disposed) {
      await clearSavedCredentials;

      return;
    }

    final preserveLocalPlayback = _host._playbackState.isLocalPlayback && _host._playbackState.track != null;

    // The listener reports its own cancellation failures.
    unawaited(_host._stopMetadataEventListener());
    _pauseDownloadsForDisconnectedServer(serverBaseUrl);
    _host._serverHealthFailureCount = 0;
    _host._serverReconnectAttempt = 0;
    _setSessionStatus(SessionStatus.offline, error: reason, requiresSignIn: requiresSignIn);
    _host._quicPort = null;

    if (preserveLocalPlayback) {
      _host._closeStreamControl();
    } else {
      _clearPlaybackForServerDisconnect();
    }

    await _host._detachListeningAccount(expectedSessionRevision: disconnectedRevision);
    await clearSavedCredentials;
  }

  Future<void> _requestServerLogout() {
    if (!_host.connection.hasCredential) {
      return Future<void>.value();
    }

    Future<void> requestServerLogout() async {
      try {
        // The production transport aborts its request at this deadline. The
        // outer bound also lets disconnect finish if an injected connection
        // does not honor the timeout.
        await _host.connection
            .logout(timeout: AppController._serverLogoutBestEffortTimeout)
            .timeout(AppController._serverLogoutBestEffortTimeout + const Duration(milliseconds: 250));
      } on Object catch (err) {
        AppLogger.debug('Server logout skipped after local disconnect: $err');
      }
    }

    return requestServerLogout();
  }

  void _pauseDownloadsForDisconnectedServer(String serverBaseUrl) {
    Future<void> pauseServerDownloads() async {
      try {
        await _host._offlineDownloadManager.pauseDownloadsForServer(serverBaseUrl);
      } on Object catch (err) {
        if (_host._disposed) {
          return;
        }

        _host._pushMessage('Failed to pause server downloads after disconnect: $err', level: LogLevel.warning);
      }
    }

    unawaited(pauseServerDownloads());
  }

  void _clearPlaybackForServerDisconnect() {
    _host._gaplessCoordinator.invalidate();
    _host._shuffleCoordinator._clearServerShuffleSession();
    _host._resetTrackTransitionState();
    // Disconnect cannot wait for the worker; report a failed stop here.
    unawaited(
      _host._audioEngine.stop().catchError((Object error) {
        AppLogger.warning('Stopping audio after server disconnect failed: $error');
      }),
    );

    _host._playQueue = <Track>[];
    _host._playIndex = 0;
    _host._queueShuffleMode = ShuffleMode.off;
    _host._queueShuffleScope = null;
    _host._queueShuffleArtistId = null;
    _host._queueShuffleAlbumId = null;
    _host._queueShufflePlaylistId = null;
    _host._offlineQueueSource = OfflineQueueSource.none;

    _host._audioOutputStarted = false;

    _host._updatePlayback(
      track: null,
      isPlaying: false,
      isLoading: false,
      position: Duration.zero,
      duration: Duration.zero,
      bufferRatio: 0.0,
      bitrateKbps: null,
      streamQuality: null,
      streamConnected: false,
      streamRttMs: null,
      isLocalPlayback: false,
      queueSource: PlaybackQueueSource.none,
      queueSourcePlaylistId: null,
      localPlaybackSource: LocalPlaybackSource.none,
    );

    // Best effort; clearing Now Playing logs its own failure.
    unawaited(_host._clearNowPlaying());
  }

  bool _isRestoreSessionCurrent(int revision) {
    return !_host._disposed && _sessionRestores.isCurrent(revision);
  }

  Future<void> _restoreSessionInternal(int revision, Stopwatch elapsed) async {
    final AuthCredentials? credentials;

    try {
      credentials = await _loadSavedCredentials();
    } on Object catch (err) {
      if (_isRestoreSessionCurrent(revision)) {
        _reportSavedCredentialsFailure('read the saved sign-in', err);
        _setSessionStatus(SessionStatus.offline, error: null);
      }

      return;
    }

    if (!_isRestoreSessionCurrent(revision) ||
        credentials == null ||
        _disconnectingServerOrigins.contains(ServerTrust.origin(Uri.parse(credentials.baseUrl)))) {
      if (_isRestoreSessionCurrent(revision)) {
        _setSessionStatus(SessionStatus.offline, error: null);
      }

      return;
    }

    _host.connection.setBaseUrl(credentials.baseUrl);

    if (credentials.token.trim().isEmpty) {
      try {
        await _clearSavedCredentials();
      } on Object catch (err) {
        _reportSavedCredentialsFailure('remove the empty saved sign-in', err);
      }

      if (!_isRestoreSessionCurrent(revision)) return;
      _host.connection.setToken(null);
      _setSessionStatus(SessionStatus.offline, error: null);

      return;
    }

    _host.connection.setTrust(credentials.trust);
    _host.connection.setToken(credentials.token);

    final restoredUser = credentials.userId;
    if (restoredUser != null && restoredUser.isNotEmpty) {
      _authState = _authState.copyWith(
        account: SessionAccount(
          userId: restoredUser,
          serverId: credentials.serverId,
          baseUrl: credentials.baseUrl,
          trust: credentials.trust,
        ),
      );
    }
    if (_host._listeningStats.storageError == null && credentials.serverId != null && credentials.userId != null) {
      await _host._listeningStats.setAccount(serverId: credentials.serverId, userId: credentials.userId);

      if (!_isRestoreSessionCurrent(revision)) {
        return;
      }

      await _host._refreshLocalStats();
    }

    if (!_isRestoreSessionCurrent(revision)) return;
    final remaining = AppController.storedSessionRestoreTimeout - elapsed.elapsed;
    if (remaining <= Duration.zero) throw TimeoutException('Session restore timed out');

    try {
      final settings = await _host.connection.fetchPlaybackSettings(
        timeout: remaining < AppController._storedSessionRequestTimeout
            ? remaining
            : AppController._storedSessionRequestTimeout,
        retryable: false,
      );

      if (!_isRestoreSessionCurrent(revision)) {
        return;
      }

      _host._serverHealthFailureCount = 0;
      _setAuthorized(true, error: null);
      await _host._playbackPreferences._adoptLegacyRepeatMode(
        settings.repeatMode,
        sessionRevision: _host.connection.sessionRevision,
      );

      if (!_isRestoreSessionCurrent(revision)) {
        return;
      }

      _host._resumeOfflineWorkInBackground();
      unawaited(_host._refreshServerPorts(timeout: AppController._storedSessionRequestTimeout, retryable: false));
    } on ApiException catch (err) {
      if (!_isRestoreSessionCurrent(revision)) {
        return;
      }

      _host._pushMessage('Auto-login failed: ${_host._formatApiError(err)}');

      if (err.statusCode == 401) {
        await requireSignIn(reason: 'Saved login expired. Sign in again.');
      } else {
        _setSessionStatus(SessionStatus.serverUnavailable, error: 'Saved server unavailable');
      }
    } on Object catch (err) {
      if (!_isRestoreSessionCurrent(revision)) {
        return;
      }

      final identityChanged = await _host.connection.hasServerIdentityChanged();
      if (!_isRestoreSessionCurrent(revision)) {
        return;
      }

      if (identityChanged) {
        await requireSignIn();

        return;
      }

      _host._pushMessage('Auto-login failed: $err');
      _setSessionStatus(SessionStatus.serverUnavailable, error: 'Saved server unavailable');
    }
  }

  Future<void> _storeSavedCredentials(AuthCredentials credentials) async {
    final current = _host.connection.token == credentials.token && _host.connection.baseUrl == credentials.baseUrl;
    final userId = credentials.userId ?? (current ? _authState.account?.userId : null);
    final saved = AuthCredentials(
      baseUrl: credentials.baseUrl,
      token: credentials.token,
      username: credentials.username,
      trust: credentials.trust,
      serverId: credentials.serverId,
      userId: userId,
    );

    _savedCredentialsRevision++;
    _savedCredentialsInvalidated = false;
    _savedCredentials = saved;
    await _queueSavedCredentialsWrite(() => _host._authStorage.write(saved));
  }

  void _updateAccountUsername(String username) {
    final saved = _savedCredentials;

    if (saved == null ||
        username.isEmpty ||
        saved.username == username ||
        saved.token != _host.connection.token ||
        saved.baseUrl != _host.connection.baseUrl) {
      return;
    }

    unawaited(
      _storeSavedCredentials(
        AuthCredentials(
          baseUrl: saved.baseUrl,
          token: saved.token,
          username: username,
          trust: saved.trust,
          serverId: saved.serverId,
          userId: saved.userId,
        ),
      ).catchError((Object error) => AppLogger.debug('Could not update the saved account name: $error')),
    );
  }

  Future<void> _clearSavedCredentials() async {
    _savedCredentialsRevision++;
    _savedCredentialsInvalidated = true;
    _savedCredentials = null;
    await _queueSavedCredentialsWrite(_host._authStorage.clear);
  }

  /// The session itself stays as it is; only the device's saved copy is out of date.
  void _reportSavedCredentialsFailure(String action, Object error) {
    _host._pushMessage('Could not $action: $error', level: LogLevel.warning);
  }

  Future<void> _queueSavedCredentialsWrite(Future<void> Function() operation) {
    // A newly remembered session must be written after an earlier sign-out's
    // deletion, even when the platform secure storage operations finish late.
    return _savedCredentialsWrites.add(operation);
  }

  void _setAuthorized(bool authorized, {String? error}) {
    _setSessionStatus(authorized ? SessionStatus.authenticated : SessionStatus.offline, error: error);
  }

  bool _isServerSessionCurrent(int revision) =>
      !_host._disposed && _host.connection.sessionRevision == revision && _authState.isAuthorized;

  void _setSessionStatus(SessionStatus status, {String? error, bool? isReconnecting, bool requiresSignIn = false}) {
    if (_host._disposed) {
      return;
    }

    if (_artistListSessionRevision != _host.connection.sessionRevision) {
      unawaited(_host._accountServices.stop());
      _host._resumeCoordinator.detachDownloadedSource();
      _artistListSessionRevision = _host.connection.sessionRevision;
      _host._invalidateArtistPages();
      _host._invalidateArtistReleases();
      _host._artists = [];
      _host._albums = [];
      _host._artistReleases = const ArtistReleases();
      _host._artistsOffset = 0;
      _host._artistsHasMore = true;
      _host._lastArtistId = null;
      _host._artistReleasesArtistId = null;
      _host._artistsController.add(const []);
      _host._albumsController.add(const []);
      _host._artistReleasesController.add(_host._artistReleases);
      _host._favoritesCoordinator._clearServerData();
      _host._playlistsCoordinator._clearServerData();
      _host._libraryCoordinator._clearPersonalizedData();
      _host._shuffleCoordinator._clearServerShuffleSession();
      if (_host._playbackState.track != null && !_host._playbackState.isLocalPlayback) {
        _clearPlaybackForServerDisconnect();
      }
    }

    _authState = _authState.copyWith(
      status: status,
      account: status == SessionStatus.authenticated || status == SessionStatus.serverUnavailable
          ? _authState.account
          : null,
      baseUrl: _host.connection.baseUrl,
      error: error,
      isReconnecting: isReconnecting,
      requiresSignIn: requiresSignIn,
    );
    _authController.add(_authState);
    _host._notifyCarPlayAuthState(_authState.isAuthorized);

    if (_authState.isAuthorized) {
      _host._startMetadataEventListener();
      unawaited(_host._collectionCoordinator.start());
      unawaited(_host._listeningSync?.sync(immediate: true) ?? Future<void>.value());
    } else {
      // The listener reports its own cancellation failures.
      unawaited(_host._stopMetadataEventListener());
      unawaited(_host._collectionCoordinator.stop());
      unawaited(_host._accountServices.stop());
    }

    _host._syncServerReconnectLoop();

    final saved = _savedCredentials;

    if (status == SessionStatus.serverUnavailable && saved != null) {
      _restoreSavedPlayback(saved);
    }
  }

  bool _requireServer(String action) {
    if (_authState.isAuthorized) {
      return true;
    }

    if (_authState.status == SessionStatus.serverUnavailable) {
      _host._pushMessage(
        'Server is unavailable before $action. Reconnecting in the background.',
        level: LogLevel.warning,
      );
      unawaited(_host._triggerImmediateServerReconnect(reason: 'server action'));

      return false;
    }

    _host._pushMessage('Connect to a server before $action.', level: LogLevel.warning);

    return false;
  }
}

// Forwarding preserves the existing library entry point and virtual dispatch.
mixin _SessionFacade {
  _SessionCoordinator get _sessionCoordinator;

  RequestGeneration get _sessionRestores => _sessionCoordinator._sessionRestores;

  StreamController<AuthState> get _authController => _sessionCoordinator._authController;

  AuthState get _authState => _sessionCoordinator._authState;

  Stream<AuthState> get authStream => _sessionCoordinator.authStream;

  AuthState get authState => _sessionCoordinator.authState;

  bool get hasSavedCredentials => _sessionCoordinator.hasSavedCredentials;

  String? get savedUsername => _sessionCoordinator.savedUsername;

  String? get savedBaseUrl => _sessionCoordinator.savedBaseUrl;

  bool get canUseServer => _sessionCoordinator.canUseServer;

  bool get canResetUserPassword => _sessionCoordinator.canResetUserPassword;

  bool get _canAttemptRemotePlayback => _sessionCoordinator._canAttemptRemotePlayback;

  bool get _shouldAutoReconnectServer => _sessionCoordinator._shouldAutoReconnectServer;

  Future<void> loginWithPassword({
    required String baseUrl,
    required String username,
    required String password,
    bool rememberMe = false,
  }) => _sessionCoordinator.loginWithPassword(
    baseUrl: baseUrl,
    username: username,
    password: password,
    rememberMe: rememberMe,
  );

  void loginWithToken({required String baseUrl, required String token}) =>
      _sessionCoordinator.loginWithToken(baseUrl: baseUrl, token: token);

  Future<bool> probeServer(String input) => _sessionCoordinator.probeServer(input);

  Future<void> logout() => _sessionCoordinator.logout();

  Future<void> resetUserPassword({required String currentPassword, required String newPassword}) =>
      _sessionCoordinator.resetUserPassword(currentPassword: currentPassword, newPassword: newPassword);

  Future<String?> loadSavedUsername() async => (await _sessionCoordinator._loadSavedCredentials())?.username;

  Future<void> restoreSession() => _sessionCoordinator.restoreSession();

  Future<void> startFreshLoginFlow() => _sessionCoordinator.startFreshLoginFlow();

  bool _requireServer(String action) => _sessionCoordinator._requireServer(action);
}
