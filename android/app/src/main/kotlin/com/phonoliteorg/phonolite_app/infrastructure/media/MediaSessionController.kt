package com.phonoliteorg.phonolite_app.infrastructure.media

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.os.SystemClock
import android.support.v4.media.session.MediaSessionCompat
import android.support.v4.media.session.PlaybackStateCompat
import android.view.KeyEvent
import androidx.core.content.IntentCompat
import androidx.media.session.MediaButtonReceiver
import com.phonoliteorg.phonolite_app.data.models.playback.NativeNowPlayingState
import com.phonoliteorg.phonolite_app.data.models.playback.NativeRemoteCommand

// The service owns this session; all callbacks and publication use the platform main thread.
class MediaSessionController(
  context: Context,
  contentIntent: PendingIntent,
  private val metadata: MediaMetadataFactory,
  private val sendRemoteCommand: (NativeRemoteCommand) -> Unit,
  private val playMediaId: (String) -> Unit,
  private val likeAction: (Boolean) -> PlaybackStateCompat.CustomAction
) {
  private val session = MediaSessionCompat(context, MediaServiceActions.SESSION_TAG)
  private val trustedMediaCallers = TrustedMediaCallers(context)
  private val toggleKey = MediaToggleKey()
  private var isStalled = false

  val token: MediaSessionCompat.Token
    get() = session.sessionToken

  init {
    session.setCallback(createCallback())
    @Suppress("DEPRECATION") // Existing compat-session flags remain part of this host's registration.
    session.setFlags(
      MediaSessionCompat.FLAG_HANDLES_MEDIA_BUTTONS or MediaSessionCompat.FLAG_HANDLES_TRANSPORT_CONTROLS
    )
    session.setSessionActivity(contentIntent)
    session.isActive = true
  }

  fun release() {
    session.release()
  }

  fun handleIntent(intent: Intent?) {
    MediaButtonReceiver.handleIntent(session, intent)
  }

  fun publish(state: NativeNowPlayingState?) {
    isStalled = state?.isStalled == true
    session.isActive = state != null
    session.setMetadata(metadata.build(state))
    session.setPlaybackState(buildPlaybackState(state))
  }

  fun clear() {
    isStalled = false
    session.setMetadata(null)
    session.setPlaybackState(buildPlaybackState(null))
  }

  private fun buildPlaybackState(state: NativeNowPlayingState?): PlaybackStateCompat {
    if (state == null || state.trackId.isBlank()) {
      return PlaybackStateCompat.Builder()
        .setActions(PlaybackStateCompat.ACTION_PLAY or PlaybackStateCompat.ACTION_PLAY_FROM_MEDIA_ID)
        .setState(PlaybackStateCompat.STATE_STOPPED, 0L, 0f, SystemClock.elapsedRealtime())
        .build()
    }

    val actions = PlaybackStateCompat.ACTION_PLAY or
      PlaybackStateCompat.ACTION_PAUSE or
      PlaybackStateCompat.ACTION_PLAY_PAUSE or
      PlaybackStateCompat.ACTION_SKIP_TO_NEXT or
      PlaybackStateCompat.ACTION_SKIP_TO_PREVIOUS or
      PlaybackStateCompat.ACTION_SEEK_TO or
      PlaybackStateCompat.ACTION_PLAY_FROM_MEDIA_ID

    val status = MediaSessionStatus.of(state)

    return PlaybackStateCompat.Builder()
      .setActions(actions)
      .setState(status.state, state.positionMs, status.speed, SystemClock.elapsedRealtime())
      .addCustomAction(likeAction(state.liked))
      .build()
  }

  private fun createCallback(): MediaSessionCompat.Callback = object : MediaSessionCompat.Callback() {
    override fun onMediaButtonEvent(mediaButtonEvent: Intent?): Boolean {
      val key = mediaButtonEvent?.let {
        IntentCompat.getParcelableExtra(it, Intent.EXTRA_KEY_EVENT, KeyEvent::class.java)
      }
      if (key != null && key.action == KeyEvent.ACTION_DOWN && key.repeatCount == 0) {
        toggleKey.pressed(key.keyCode)
      }

      return super.onMediaButtonEvent(mediaButtonEvent)
    }

    override fun onPlay() = sendResolved(NativeRemoteCommand.Play)

    override fun onPause() = sendResolved(NativeRemoteCommand.Pause)

    override fun onStop() = sendRemoteCommand(NativeRemoteCommand.Pause)

    override fun onSkipToNext() = sendResolved(NativeRemoteCommand.Next)

    override fun onSkipToPrevious() = sendRemoteCommand(NativeRemoteCommand.Previous)

    override fun onSeekTo(pos: Long) = sendRemoteCommand(NativeRemoteCommand.Seek(pos / 1000.0))

    override fun onPlayFromMediaId(mediaId: String?, extras: Bundle?) {
      if (mediaId != null) {
        playMediaId(mediaId)
      }
    }

    override fun onCustomAction(action: String?, extras: Bundle?) {
      // The session can also be discovered outside the browse service. AndroidX reports an unknown UID on older
      // platforms; fail closed there because the caller cannot be authenticated at this mutation boundary.
      val caller = session.currentControllerInfo
      if (action == MediaServiceActions.TOGGLE_LIKE && trustedMediaCallers.allows(caller)) {
        sendRemoteCommand(NativeRemoteCommand.ToggleLike)
      }
    }

    // Every command that Android can report for a play/pause key goes through here.
    private fun sendResolved(reported: NativeRemoteCommand) = sendRemoteCommand(toggleKey.resolve(reported, isStalled))
  }
}
