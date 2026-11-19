package com.phonoliteorg.phonolite_app.infrastructure.audio

import android.media.AudioManager

object AudioFocusStateTest {
  @JvmStatic
  fun main(args: Array<String>) {
    val calls = mutableListOf<String>()
    var granted = true
    val focus = AudioFocusState(
      request = {
        calls.add("request")
        granted
      },
      abandon = { calls.add("abandon") },
      onPauseRequested = { calls.add("pause") },
      onResumeRequested = { calls.add("resume") }
    )
    focus.requestFocus()
    focus.requestFocus()
    focus.onFocusChanged(AudioManager.AUDIOFOCUS_LOSS_TRANSIENT)
    focus.onFocusChanged(AudioManager.AUDIOFOCUS_GAIN)
    focus.onFocusChanged(AudioManager.AUDIOFOCUS_LOSS)
    granted = false
    focus.requestFocus()
    focus.abandonFocus()
    focus.abandonFocus()
    check(calls == listOf("request", "pause", "resume", "pause", "request", "abandon"))

    calls.clear()
    granted = true
    focus.requestFocus()
    focus.onFocusChanged(AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK)
    focus.onFocusChanged(AudioManager.AUDIOFOCUS_GAIN)
    focus.onFocusChanged(AudioManager.AUDIOFOCUS_LOSS_TRANSIENT)
    focus.abandonFocus()
    check(calls == listOf("request", "pause", "abandon"))
  }
}
