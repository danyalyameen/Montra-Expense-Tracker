package com.devnestlab.tilly

import android.app.Activity
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

/** The "tilly/autotrack" channel between the app and [PaymentListenerService]. */
class AutoTrackChannel(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "tilly/autotrack")
    private val main = Handler(Looper.getMainLooper())

    /** A route the app was opened with from the nudge notification. */
    var launchRoute: String? = null

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "hasAccess" -> result.success(hasAccess())
                "openAccessSettings" -> {
                    activity.startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                    result.success(null)
                }
                "setWatched" -> {
                    val list = call.argument<List<String>>("packages") ?: emptyList()
                    AutoTrackStore.setWatched(activity, list.toSet())
                    result.success(null)
                }
                "take" -> result.success(AutoTrackStore.take(activity))
                "takeLaunchRoute" -> {
                    result.success(launchRoute)
                    launchRoute = null
                }
                "installedApps" -> Thread {
                    val apps = installedApps()
                    main.post { result.success(apps) }
                }.start()
                else -> result.notImplemented()
            }
        }
    }

    fun attach() {
        PaymentListenerService.listener = {
            main.post { channel.invokeMethod("captured", null) }
        }
    }

    fun detach() {
        PaymentListenerService.listener = null
    }

    fun openRoute(route: String) {
        channel.invokeMethod("openRoute", route)
    }

    private fun hasAccess(): Boolean {
        val enabled = Settings.Secure.getString(
            activity.contentResolver,
            "enabled_notification_listeners",
        ) ?: return false
        val me = ComponentName(activity, PaymentListenerService::class.java)
        return enabled.split(":").any {
            ComponentName.unflattenFromString(it) == me
        }
    }

    /** Apps with a launcher icon (no special permission needed). */
    private fun installedApps(): List<Map<String, Any?>> {
        val pm = activity.packageManager
        val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        @Suppress("DEPRECATION")
        val infos = pm.queryIntentActivities(launcher, 0)
        return infos
            .map { it.activityInfo.applicationInfo }
            .distinctBy { it.packageName }
            .filter { it.packageName != activity.packageName }
            .map { info ->
                mapOf(
                    "package" to info.packageName,
                    "name" to pm.getApplicationLabel(info).toString(),
                    "icon" to icon(pm, info.packageName),
                )
            }
            .sortedBy { (it["name"] as String).lowercase() }
    }

    private fun icon(pm: PackageManager, pkg: String): ByteArray? = try {
        val drawable = pm.getApplicationIcon(pkg)
        val size = 96
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        drawable.setBounds(0, 0, size, size)
        drawable.draw(canvas)
        ByteArrayOutputStream().use {
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, it)
            it.toByteArray()
        }
    } catch (e: Exception) {
        null
    }
}
