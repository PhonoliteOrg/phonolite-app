package com.phonoliteorg.phonolite_app.infrastructure.media

import android.view.KeyEvent
import com.phonoliteorg.phonolite_app.data.models.playback.NativeRemoteCommand

/**
 * Lets a headset pause a stalled song. Android waits for a second tap on a play/pause key, then reports the key as
 * Play unless the session is in the playing state, and a stalled session is in the buffering state instead.
 */
class MediaToggleKey {
  private var isPending = false

  fun pressed(keyCode: Int) {
    if (keyCode == KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE || keyCode == KeyEvent.KEYCODE_HEADSETHOOK) {
      isPending = true
    }
  }

  /** Takes the command Android reported, and returns the one the listener meant. */
  fun resolve(reported: NativeRemoteCommand, isStalled: Boolean): NativeRemoteCommand {
    val isFromToggleKey = isPending
    isPending = false

    if (isFromToggleKey && isStalled && reported == NativeRemoteCommand.Play) {
      return NativeRemoteCommand.Pause
    }

    return reported
  }
}
