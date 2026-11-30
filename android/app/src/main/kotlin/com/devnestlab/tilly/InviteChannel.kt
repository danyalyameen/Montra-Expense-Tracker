package com.devnestlab.tilly

import android.app.Activity
import android.content.Context
import android.content.Intent
import com.android.installreferrer.api.InstallReferrerClient
import com.android.installreferrer.api.InstallReferrerStateListener
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Friend invites. A link opened with Tilly installed arrives as an intent
 * (https://devnestlab.com/tilly/invite/<token>); a fresh install from the
 * Play link carries the token in the install referrer, read once.
 */
class InviteChannel(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "tilly/invite")
    private var pending: String? = null

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "take" -> {
                    result.success(pending)
                    pending = null
                }
                "installReferrer" -> readReferrer { result.success(it) }
                else -> result.notImplemented()
            }
        }
    }

    /** True when [intent] was an invite link. */
    fun handle(intent: Intent?, notify: Boolean): Boolean {
        val data = intent?.data ?: return false
        if (intent.action != Intent.ACTION_VIEW) return false
        val segments = data.pathSegments
        val i = segments.indexOf("invite")
        val token = if (i >= 0 && i + 1 < segments.size) segments[i + 1] else null
        if (token == null || !TOKEN.matches(token)) return false
        pending = token
        if (notify) channel.invokeMethod("incoming", null)
        return true
    }

    /** The invite token of the Play install, once per install. */
    private fun readReferrer(done: (String?) -> Unit) {
        val prefs = activity.getSharedPreferences("tilly_invite", Context.MODE_PRIVATE)
        if (prefs.getBoolean("referrer_read", false)) {
            done(null)
            return
        }
        val client = InstallReferrerClient.newBuilder(activity).build()
        try {
            client.startConnection(object : InstallReferrerStateListener {
                override fun onInstallReferrerSetupFinished(code: Int) {
                    var token: String? = null
                    if (code == InstallReferrerClient.InstallReferrerResponse.OK) {
                        val referrer = try {
                            client.installReferrer.installReferrer
                        } catch (e: Exception) {
                            null
                        }
                        token = referrer
                            ?.split("&")
                            ?.map { it.split("=", limit = 2) }
                            ?.firstOrNull { it.size == 2 && it[0] == "invite" }
                            ?.get(1)
                            ?.takeIf { TOKEN.matches(it) }
                    }
                    prefs.edit().putBoolean("referrer_read", true).apply()
                    try { client.endConnection() } catch (e: Exception) {}
                    activity.runOnUiThread { done(token) }
                }

                override fun onInstallReferrerServiceDisconnected() {
                    activity.runOnUiThread { done(null) }
                }
            })
        } catch (e: Exception) {
            done(null)
        }
    }

    companion object {
        private val TOKEN = Regex("^[a-z0-9]{16}$")
    }
}
