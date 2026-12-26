package com.phonoliteorg.phonolite_app.infrastructure.media

import android.support.v4.media.session.PlaybackStateCompat
import android.view.KeyEvent
import com.phonoliteorg.phonolite_app.data.models.playback.NativeNowPlayingState
import com.phonoliteorg.phonolite_app.data.models.playback.NativeRemoteCommand

// Dependency-free JVM checks: no Android service, media session, Flutter engine or worker.
object MediaSessionStallTest {
  @JvmStatic
  fun main(args: Array<String>) {
    aStallHoldsThePositionAsBuffering()
    playingAndPausedKeepTheirStates()
    aToggleKeyPausesAStalledSong()
    explicitCommandsKeepTheirMeaningDuringAStall()
    aDoubleTapStillSkipsAStalledSong()
    aResolvedToggleKeyDoesNotAffectALaterPlay()

    println("MediaSessionStall: 6 headless JVM checks passed")
  }

  private fun aStallHoldsThePositionAsBuffering() {
    val status = MediaSessionStatus.of(snapshot(isPlaying = true, isBuffering = true))

    check(status == MediaSessionStatus(PlaybackStateCompat.STATE_BUFFERING, 0f))
  }

  private fun playingAndPausedKeepTheirStates() {
    val playing = MediaSessionStatus.of(snapshot(isPlaying = true, isBuffering = false))
    val paused = MediaSessionStatus.of(snapshot(isPlaying = false, isBuffering = false))
    val pausedWhileFilling = MediaSessionStatus.of(snapshot(isPlaying = false, isBuffering = true))

    check(playing == MediaSessionStatus(PlaybackStateCompat.STATE_PLAYING, 1f))
    check(paused == MediaSessionStatus(PlaybackStateCompat.STATE_PAUSED, 0f))
    check(pausedWhileFilling == paused)
  }

  private fun aToggleKeyPausesAStalledSong() {
    for (keyCode in listOf(KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE, KeyEvent.KEYCODE_HEADSETHOOK)) {
      val key = MediaToggleKey()
      key.pressed(keyCode)
      check(key.resolve(NativeRemoteCommand.Play, isStalled = true) == NativeRemoteCommand.Pause)

      key.pressed(keyCode)
      check(key.resolve(NativeRemoteCommand.Play, isStalled = false) == NativeRemoteCommand.Play)
    }
  }

  private fun explicitCommandsKeepTheirMeaningDuringAStall() {
    val key = MediaToggleKey()
    check(key.resolve(NativeRemoteCommand.Play, isStalled = true) == NativeRemoteCommand.Play)

    key.pressed(KeyEvent.KEYCODE_MEDIA_PLAY)
    check(key.resolve(NativeRemoteCommand.Play, isStalled = true) == NativeRemoteCommand.Play)
    check(key.resolve(NativeRemoteCommand.Pause, isStalled = true) == NativeRemoteCommand.Pause)
  }

  private fun aDoubleTapStillSkipsAStalledSong() {
    val key = MediaToggleKey()
    key.pressed(KeyEvent.KEYCODE_HEADSETHOOK)
    key.pressed(KeyEvent.KEYCODE_HEADSETHOOK)

    check(key.resolve(NativeRemoteCommand.Next, isStalled = true) == NativeRemoteCommand.Next)
    check(key.resolve(NativeRemoteCommand.Play, isStalled = true) == NativeRemoteCommand.Play)
  }

  private fun aResolvedToggleKeyDoesNotAffectALaterPlay() {
    val key = MediaToggleKey()
    key.pressed(KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE)
    check(key.resolve(NativeRemoteCommand.Pause, isStalled = false) == NativeRemoteCommand.Pause)
    check(key.resolve(NativeRemoteCommand.Play, isStalled = true) == NativeRemoteCommand.Play)
  }

  private fun snapshot(isPlaying: Boolean, isBuffering: Boolean): NativeNowPlayingState = NativeNowPlayingState(
    epoch = 1,
    trackId = "track",
    title = "Track",
    artist = "Artist",
    album = "Album",
    durationMs = 90_000L,
    positionMs = 25_000L,
    isPlaying = isPlaying,
    isBuffering = isBuffering,
    liked = false,
    artworkBytes = null
  )
}
