package com.kernelloader.driver

import android.content.Context

object ControllerApiClient {

    const val REVOKED_POPUP_MESSAGE = "This driver has been freezed by the developer. Please contact the developer to restore access."

    private const val PREF_NAME = "kloder_controller_config"
    private const val KEY_ACCESS_REVOKED = "access_revoked"
    private const val KEY_REVOKED_REASON = "revoked_reason"

    fun isAccessRevoked(context: Context): Boolean {
        val prefs = context.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE)
        return prefs.getBoolean(KEY_ACCESS_REVOKED, false)
    }

    fun getRevokedReason(context: Context): String {
        val prefs = context.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE)
        val reason = prefs.getString(KEY_REVOKED_REASON, "")?.trim().orEmpty()
        return reason.ifBlank { REVOKED_POPUP_MESSAGE }
    }

    fun setAccessRevoked(context: Context, revoked: Boolean, reason: String = "") {
        val prefs = context.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE)
        prefs.edit()
            .putBoolean(KEY_ACCESS_REVOKED, revoked)
            .putString(KEY_REVOKED_REASON, if (revoked) reason.trim() else "")
            .apply()
    }
}
