package com.phonoliteorg.phonolite_app.infrastructure.media

import android.support.v4.media.session.PlaybackStateCompat
import com.phonoliteorg.phonolite_app.data.models.playback.NativeNowPlayingState

// The state and speed that system surfaces show. They calculate the position from the speed between updates.
data class MediaSessionStatus(val state: Int, val speed: Float) {
  companion object {
    fun of(nowPlaying: NativeNowPlayingState): MediaSessionStatus = when {
      nowPlaying.isStalled -> MediaSessionStatus(PlaybackStateCompat.STATE_BUFFERING, 0f)
      nowPlaying.isPlaying -> MediaSessionStatus(PlaybackStateCompat.STATE_PLAYING, 1f)
      else -> MediaSessionStatus(PlaybackStateCompat.STATE_PAUSED, 0f)
    }
  }
}
