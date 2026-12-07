package com.phonoliteorg.phonolite_app.infrastructure.media

import android.content.Context
import android.os.Process
import androidx.media.MediaSessionManager

/** Authorizes external media browsers and account-changing session actions. */
class TrustedMediaCallers(context: Context) {
  companion object {
    private val BROWSER_PACKAGES = setOf(
      "com.google.android.projection.gearhead", // Android Auto
      "com.google.android.carassistant", // Android Auto assistant
      "com.android.car.media", // Android Automotive OS media center
      "com.android.systemui", // Media controls and resumption
      "com.google.android.googlequicksearchbox" // Google Assistant
    )
  }

  private val manager = MediaSessionManager.getSessionManager(context)

  fun allows(packageName: String, uid: Int): Boolean {
    if (uid == Process.myUid() || uid == Process.SYSTEM_UID) {
      return true
    }
    if (uid < 0 || packageName !in BROWSER_PACKAGES) {
      return false
    }

    // AndroidX checks that this package belongs to the UID and holds media-control permission or an enabled
    // notification listener. A package name by itself is not proof of the caller's identity.
    return manager.isTrustedForMediaControl(MediaSessionManager.RemoteUserInfo(packageName, -1, uid))
  }

  fun allows(caller: MediaSessionManager.RemoteUserInfo): Boolean = allows(caller.packageName, caller.uid)
}
