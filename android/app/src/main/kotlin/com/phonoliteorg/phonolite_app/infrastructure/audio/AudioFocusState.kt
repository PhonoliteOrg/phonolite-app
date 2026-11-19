package com.phonoliteorg.phonolite_app.infrastructure.audio

import android.media.AudioManager

internal class AudioFocusState(
  private val request: () -> Boolean,
  private val abandon: () -> Unit,
  private val onPauseRequested: () -> Unit,
  private val onResumeRequested: () -> Unit
) {
  @Volatile
  private var hasFocus = false

  @Volatile
  private var focusRegistered = false

  // Set only by a transient loss so the matching gain resumes. A user pause during the loss cannot be told
  // apart from the pause this controller requested; a user play re-requests focus and clears it instead.
  @Volatile
  private var pausedByTransientLoss = false

  fun requestFocus() {
    if (hasFocus) return
    val granted = request()
    if (granted) {
      focusRegistered = true
      pausedByTransientLoss = false
    }
    hasFocus = granted
  }

  fun abandonFocus() {
    // Loss of ownership leaves the registration active until the session ends.
    if (!focusRegistered) return
    abandon()
    focusRegistered = false
    hasFocus = false
    pausedByTransientLoss = false
  }

  fun onNoisy() {
    pausedByTransientLoss = false
    onPauseRequested()
  }

  fun onFocusChanged(change: Int) {
    when (change) {
      AudioManager.AUDIOFOCUS_LOSS -> {
        hasFocus = false
        pausedByTransientLoss = false
        onPauseRequested()
      }
      AudioManager.AUDIOFOCUS_LOSS_TRANSIENT -> {
        hasFocus = false
        pausedByTransientLoss = true
        onPauseRequested()
      }
      AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK -> hasFocus = false
      AudioManager.AUDIOFOCUS_GAIN -> {
        hasFocus = true

        if (pausedByTransientLoss) {
          pausedByTransientLoss = false
          onResumeRequested()
        }
      }
    }
  }
}
