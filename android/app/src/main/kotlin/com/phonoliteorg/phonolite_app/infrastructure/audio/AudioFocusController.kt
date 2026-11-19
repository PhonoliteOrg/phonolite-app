package com.phonoliteorg.phonolite_app.infrastructure.audio

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build

internal class AudioFocusController(
  private val appContext: Context,
  private val audioManager: AudioManager,
  audioAttributes: AudioAttributes,
  onPauseRequested: () -> Unit,
  onResumeRequested: () -> Unit
) {
  private val focus = AudioFocusState(::requestSystemFocus, ::abandonSystemFocus, onPauseRequested, onResumeRequested)
  private val focusListener = AudioManager.OnAudioFocusChangeListener(focus::onFocusChanged)
  private val noisyReceiver =
    object : BroadcastReceiver() {
      override fun onReceive(context: Context?, intent: Intent?) {
        if (intent?.action == AudioManager.ACTION_AUDIO_BECOMING_NOISY) {
          focus.onNoisy()
        }
      }
    }

  @Volatile
  private var noisyRegistered = false

  private val focusRequest: AudioFocusRequest? =
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
        .setAudioAttributes(audioAttributes)
        .setOnAudioFocusChangeListener(focusListener)
        .setWillPauseWhenDucked(false)
        .build()
    } else {
      null
    }

  fun requestFocus() = focus.requestFocus()

  fun abandonFocus() = focus.abandonFocus()

  private fun requestSystemFocus(): Boolean = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
    audioManager.requestAudioFocus(focusRequest!!) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
  } else {
    @Suppress("DEPRECATION")
    audioManager.requestAudioFocus(
      focusListener,
      AudioManager.STREAM_MUSIC,
      AudioManager.AUDIOFOCUS_GAIN
    ) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
  }

  private fun abandonSystemFocus() {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      audioManager.abandonAudioFocusRequest(focusRequest!!)
    } else {
      @Suppress("DEPRECATION")
      audioManager.abandonAudioFocus(focusListener)
    }
  }

  fun registerNoisyReceiver() {
    if (noisyRegistered) {
      return
    }

    appContext.registerReceiver(noisyReceiver, IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY))
    noisyRegistered = true
  }

  fun unregisterNoisyReceiver() {
    if (!noisyRegistered) {
      return
    }

    runCatching {
      appContext.unregisterReceiver(noisyReceiver)
    }
    noisyRegistered = false
  }
}
