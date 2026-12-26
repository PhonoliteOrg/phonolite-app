part of '../audio_engine.dart';

class _FileAudioSource {
  static const int _maximumRemotePcmBytes = 16 * 1024 * 1024;

  final _PlaybackSession _host;
  bool _pumpRunning = false;
  bool _streamEnded = false;
  int _channels = 2;
  int _frameSamples = 0;
  int _routeGeneration = 0;
  int _nextPresentationFrame = 0;
  int? _recoveryCheckpoint;
  Duration? _healthySince;
  ({int sampleRate, int channels, int bitDepth, int? playableFrames})? _sourceFormat;
  final Stopwatch _clock = Stopwatch()..start();
  static const _recoveryPolicy = AudioRecoveryPolicy();

  _FileAudioSource(this._host);

  void notifyNetworkChange(int generation) {
    if (generation <= _routeGeneration || _host._isLocalFile || !_host._isActive) {
      return;
    }
    _routeGeneration = generation;
    _healthySince = null;
    _host._fileDecoder?.notifyNetworkChange(generation);
  }

  Future<void> _runLocalFilePlayback(String filePath) async {
    _host._log('Opening local audio file: $filePath');

    await _runFilePlayback(
      _host._fileDecoderFactory?.call(Uri.file(filePath), _host.startOffset) ??
          AudioFileDecoder.local(filePath: filePath, startOffset: _host.startOffset),
    );
  }

  Future<void> _runOriginalFilePlayback() async {
    final base = Uri.parse(_host.baseUrl);
    final httpPort = base.hasPort ? base.port : (base.scheme == 'https' ? 443 : 80);
    final port = _host.quicPort != null && _host.quicPort! > 0 ? _host.quicPort! : httpPort + 1;
    final host = base.host == 'localhost' ? '127.0.0.1' : base.host;
    final endpoint = Uri(scheme: 'quic', host: host, port: port, pathSegments: [_host.trackId]);

    final decoder =
        _host._fileDecoderFactory?.call(endpoint, _host.startOffset) ??
        AudioFileDecoder.quic(
          host: host,
          port: port,
          trackId: _host.trackId,
          token: _host.token,
          serverPin: _host.serverPin,
          startOffset: _host.startOffset,
        );

    await _runFilePlayback(decoder);
  }

  Future<void> _runFilePlayback(AudioFileDecoder decoder) async {
    if (_host._isLocalFile) {
      _host._configureLocalBufferProfile();
    } else {
      _host._configureBufferProfile(Uri.parse(_host.baseUrl).host);
    }
    _host._fileDecoder = decoder;
    decoder.notifyNetworkChange(_routeGeneration);
    await decoder.initialize();

    if (!_host._isActive) {
      return;
    }

    final format = decoder.format;
    _sourceFormat = (
      sampleRate: format.sampleRate,
      channels: format.channels,
      bitDepth: format.bitDepth,
      playableFrames: format.playableFrames,
    );

    _host._sampleRate = format.sampleRate;
    _host._sourceBitDepth = format.bitDepth;
    _host._pcmBitsPerSample = 32;
    _channels = format.channels;
    _nextPresentationFrame = _host.startOffset.inMilliseconds * format.sampleRate ~/ 1000;

    _host._baseOffsetMs = _host.startOffset.inMilliseconds;
    _host._quickStart = _host.quickStart && _host.startOffset.inMilliseconds > 0;
    _host._updateAdaptiveBufferProfile(bufferedMs: 0, rttMs: decoder.transportRttMilliseconds);

    _host._log(
      'Source decoder: ${format.sampleRate} Hz, ${format.bitDepth}-bit, ${_channels}ch, '
      'duration=${format.duration.inMilliseconds} ms',
    );

    await _createLocalPcmOutput();
    _host._startStats();

    Future<void>? pumpTask;

    if (!_pumpRunning) {
      pumpTask = _host._runPump();
    }

    final readSamples = math.max(_channels, ((_host._sampleRate * _channels * 200) / 1000).round());
    final alignedReadSamples = readSamples - (readSamples % _channels);
    final readBufferSize = alignedReadSamples > 0 ? alignedReadSamples : _channels;

    var failedDecoder = false;
    while (_host._isActive) {
      decoder = _host._fileDecoder ?? decoder;
      _observeRecovery(decoder);
      final pendingSeekMs = _host._pendingSeekMs;

      if (pendingSeekMs != null) {
        if (failedDecoder) {
          final generation = _host._seekRequestGeneration;
          try {
            decoder = await _replaceDecoder(decoder, pendingSeekMs * _host._sampleRate ~/ 1000, resetBudget: true);
            failedDecoder = false;
          } on Object catch (_) {
            if (!_host._isActive || generation != _host._seekRequestGeneration) {
              continue;
            }
            rethrow;
          }
        }
        await _applyLocalSeek(decoder, pendingSeekMs);
        continue;
      }

      if (!_pumpRunning) {
        pumpTask = _host._runPump();
      }

      if (_streamEnded) {
        if (_host._autoPaused && !_host._userPaused) {
          _host._resumeFromAutoPause();
        }

        if (!_host._paused && (_host._buffer?.length ?? 0) == 0) {
          final generation = _host._seekRequestGeneration;
          final epoch = _host._outputEpoch;
          final player = _host._player!;
          final idle = await player.isIdle();

          if (!_host._isActive ||
              generation != _host._seekRequestGeneration ||
              epoch != _host._outputEpoch ||
              !identical(player, _host._player)) {
            continue;
          }

          if (idle && !_host._paused && (_host._buffer?.length ?? 0) == 0) {
            break;
          }
        }

        await Future<void>.delayed(const Duration(milliseconds: 5));
        continue;
      }

      final buffer = _host._buffer;

      if (buffer != null && !_streamEnded) {
        if (!_host._isLocalFile) {
          final readAhead = _remoteReadAheadSamples();
          buffer.ensureCapacity(readAhead);

          if (buffer.length >= readAhead) {
            await Future<void>.delayed(const Duration(milliseconds: 5));
            continue;
          }
        }

        final minFree = _host._pumpChunkSamples > 0 ? _host._pumpChunkSamples : _channels;

        if (buffer.free < minFree) {
          await Future<void>.delayed(const Duration(milliseconds: 5));
          continue;
        }
      }

      final generation = _host._seekRequestGeneration;
      final Int32List samples;
      try {
        decoder.reportPlayableMilliseconds(_host._bufferedAudioMs());
        samples = await decoder.read32(readBufferSize);
      } on AudioFileTransportFailure {
        if (!_host._isActive || generation != _host._seekRequestGeneration) {
          continue;
        }

        if (_host._isLocalFile) {
          rethrow;
        }
        _recoveryCheckpoint ??= _nextPresentationFrame;
        _healthySince = null;
        try {
          decoder = await _repairDecoder(decoder, _nextPresentationFrame);
        } on Object catch (_) {
          if (!_host._isActive || generation != _host._seekRequestGeneration) {
            failedDecoder = true;
            continue;
          }
          rethrow;
        }
        continue;
      } on Object catch (_) {
        if (!_host._isActive || generation != _host._seekRequestGeneration) {
          continue;
        }
        rethrow;
      }

      if (!_host._isActive || generation != _host._seekRequestGeneration) {
        continue;
      }

      if (samples.isEmpty) {
        _streamEnded = true;
        decoder.finishRecovery();
        continue;
      }

      if (decoder.recoveryAttempts > 0 || decoder.recoveryRemaining > Duration.zero) {
        _recoveryCheckpoint ??= _nextPresentationFrame;
      }
      await _host._writeToBuffer(
        samples,
        onAccepted: (count) {
          _nextPresentationFrame += count ~/ _channels;
        },
      );
    }

    _streamEnded = true;
    _host._log('Source file ended.');

    if (_host._autoPaused && !_host._userPaused) {
      _host._resumeFromAutoPause();
    }

    if (pumpTask != null) {
      await pumpTask;
    }

    if (_host._isActive) {
      _host._listening.flush(endReason: 'finished');
      _host._sendPlaybackMessage({'type': 'complete'});
    }
  }

  /// Repeats a failed reopening for as long as accepted audio covers it.
  Future<AudioFileDecoder> _repairDecoder(AudioFileDecoder previous, int frame) async {
    final generation = _host._seekRequestGeneration;

    while (true) {
      try {
        return await _replaceDecoder(previous, frame);
      } on AudioFileTransportFailure {
        if (!_host._hasAudibleReserve || !_host._isActive || generation != _host._seekRequestGeneration) {
          rethrow;
        }
      }
    }
  }

  Future<AudioFileDecoder> _replaceDecoder(AudioFileDecoder previous, int frame, {bool resetBudget = false}) async {
    final generation = _host._seekRequestGeneration;
    final expected = _sourceFormat!;
    if (!resetBudget) {
      previous.beginRecovery();
    }
    final remaining = resetBudget ? AudioRecoveryPolicy.budget : previous.recoveryRemaining;
    final attempts = resetBudget ? 0 : previous.recoveryAttempts;
    _host._log('Original source repair: frame=$frame attempts=$attempts remaining_ms=${remaining.inMilliseconds}.');
    // A decoder that already closed reports no remaining budget, so its later reopenings take this path too.
    final exhausted = remaining <= Duration.zero || attempts >= AudioRecoveryPolicy.maximumAttempts;
    if (exhausted && !_host._hasAudibleReserve) {
      throw TimeoutException('Original audio connection recovery exhausted.', AudioRecoveryPolicy.budget);
    }

    final delay = resetBudget
        ? Duration.zero
        : _recoveryPolicy.retryDelay(exhausted ? AudioRecoveryPolicy.maximumAttempts : attempts);
    final waiting = Stopwatch()..start();
    if (delay > Duration.zero) {
      await Future<void>.delayed(exhausted || delay < remaining ? delay : remaining);
    }
    if (!_host._isActive || generation != _host._seekRequestGeneration) {
      throw StateError('Original recovery was superseded.');
    }
    final replacement = await previous.replacementAtFrame(
      frame,
      remaining: exhausted ? AudioRecoveryPolicy.budget : remaining - waiting.elapsed,
      attemptsRemaining: exhausted ? 1 : AudioRecoveryPolicy.maximumAttempts - attempts,
      onCreated: (replacement) {
        _host._fileDecoder = replacement;
        replacement.notifyNetworkChange(_routeGeneration);
      },
    );
    if (!_host._isActive || generation != _host._seekRequestGeneration) {
      await replacement.close();
      throw StateError('Original recovery was superseded.');
    }
    final actual = replacement.format;
    if (actual.sampleRate != expected.sampleRate ||
        actual.channels != expected.channels ||
        actual.bitDepth != expected.bitDepth ||
        actual.playableFrames != expected.playableFrames) {
      throw AudioSourceRejected('Original source presentation changed during recovery.');
    }
    return replacement;
  }

  void _observeRecovery(AudioFileDecoder decoder) {
    final checkpoint = _recoveryCheckpoint;
    if (checkpoint == null || _nextPresentationFrame <= checkpoint) {
      return;
    }
    if (_host._bufferedAudioMs() < _host._ownerBuffer.healthyReserveMilliseconds) {
      _healthySince = null;
      return;
    }
    _healthySince ??= _clock.elapsed;
    if (_clock.elapsed - _healthySince! >= AudioRecoveryPolicy.healthyPeriod) {
      decoder.finishRecovery();
      _recoveryCheckpoint = null;
      _healthySince = null;
    }
  }

  Future<void> _applyLocalSeek(AudioFileDecoder decoder, int requestedMs) async {
    final seekId = _host._allocateSeekId();
    final requestGeneration = _host._seekRequestGeneration;
    // Container seeking needs a position inside the final packet. FLAC can
    // reject an exact EOF timestamp before the pump can acknowledge readiness.
    final durationMs = decoder.format.duration.inMilliseconds;
    final targetMs = math.max(0, durationMs > 0 ? math.min(requestedMs, durationMs - 1) : requestedMs);

    await _host._resetOutputForSeek(targetMs);

    if (!_host._isActive || requestGeneration != _host._seekRequestGeneration) {
      return;
    }

    _host._pendingSeekMs = null;
    _host._pendingSeekId = null;
    _host._activeSeekId = seekId;

    final Duration actual;
    try {
      actual = await decoder.seek(Duration(milliseconds: targetMs));
    } on Object catch (_) {
      if (!_host._isActive || requestGeneration != _host._seekRequestGeneration) {
        return;
      }
      rethrow;
    }

    if (!_host._isActive || requestGeneration != _host._seekRequestGeneration) {
      return;
    }

    _host._baseOffsetMs = actual.inMilliseconds;
    _nextPresentationFrame = actual.inMilliseconds * _host._sampleRate ~/ 1000;
    _recoveryCheckpoint = null;
    _healthySince = null;
    decoder.finishRecovery();

    final requestedAtMs = _host._pendingSeekRequestedAtMs;

    if (requestedAtMs != null) {
      final latencyMs = DateTime.now().millisecondsSinceEpoch - requestedAtMs;

      _host._log('File seek accepted after ${latencyMs}ms (seek_id=$seekId).');
    }

    _host._pendingSeekRequestedAtMs = null;

    await _createLocalPcmOutput();
    _host._pumpSuspended = false;
  }

  Future<void> _createLocalPcmOutput() async {
    _frameSamples = (_host._sampleRate * 20 / 1000).round();
    _host._pumpChunkSamples = ((_host._sampleRate * _channels * _PlaybackSession._pumpChunkMs) / 1000).round();

    if (_host._pumpChunkSamples <= 0) {
      _host._pumpChunkSamples = math.max(1, _frameSamples * _channels);
    }

    _host._refreshBufferTargets();

    final double targetSeconds;

    if (_host._quickStart) {
      targetSeconds = _PlaybackSession._seekCatchupTargetSeconds;
    } else if (_host._prebufferSeconds > _host._rebufferTargetSeconds) {
      targetSeconds = _host._prebufferSeconds;
    } else {
      targetSeconds = _host._rebufferTargetSeconds;
    }

    final capacitySamples = (targetSeconds * 4.0 * _host._sampleRate * _channels).round();
    final minCapacitySamples = _host._rebufferTargetSamples * 2;
    var finalCapacity = capacitySamples;

    if (minCapacitySamples > finalCapacity) {
      finalCapacity = minCapacitySamples;
    }

    final minPumpCapacity = _host._pumpChunkSamples * 4;

    if (minPumpCapacity > finalCapacity) {
      finalCapacity = minPumpCapacity;
    }

    if (!_host._isLocalFile) {
      final maximumSamples = _maximumRemotePcmBytes ~/ (_host._pcmBitsPerSample ~/ 8);
      finalCapacity = math.min(maximumSamples, math.max(finalCapacity, _remoteReadAheadSamples()));
    }

    _host._buffer = PcmRingBuffer(finalCapacity, bitsPerSample: _host._pcmBitsPerSample);

    try {
      await _host._configurePcmOutput();
    } on Object catch (error) {
      if (!_host._isLocalFile) {
        throw AudioSourceRejected(
          'The selected output could not open Original audio at ${_host._sampleRate} Hz '
          'and ${_host._sourceBitDepth}-bit precision: $error',
        );
      }

      rethrow;
    }
  }

  int _remoteReadAheadSamples() {
    // Source containers have no Opus packet cache. Keep the shared media-time
    // horizon as precise PCM, bounded independently of rate and source size.
    final target = _host._encodedReadAheadTargetMs * _host._sampleRate * _channels ~/ 1000;
    final maximumSamples = _maximumRemotePcmBytes ~/ (_host._pcmBitsPerSample ~/ 8);

    return math.max(_host._rebufferTargetSamples * 2, math.min(target, maximumSamples));
  }
}

// Forwarding preserves the existing library entry point and virtual dispatch.
mixin _FileAudioSourceFacade {
  _FileAudioSource get _ownerFile;

  bool get _pumpRunning => _ownerFile._pumpRunning;

  set _pumpRunning(bool value) => _ownerFile._pumpRunning = value;

  bool get _streamEnded => _ownerFile._streamEnded;

  set _streamEnded(bool value) => _ownerFile._streamEnded = value;

  int get _channels => _ownerFile._channels;

  set _channels(int value) => _ownerFile._channels = value;

  int get _frameSamples => _ownerFile._frameSamples;

  set _frameSamples(int value) => _ownerFile._frameSamples = value;

  Future<void> _runLocalFilePlayback(String filePath) => _ownerFile._runLocalFilePlayback(filePath);

  Future<void> _runOriginalFilePlayback() => _ownerFile._runOriginalFilePlayback();
}
