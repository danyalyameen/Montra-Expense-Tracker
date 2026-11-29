package com.devnestlab.tilly

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import org.json.JSONObject
import java.security.MessageDigest

/**
 * Reads notifications only from the bank and wallet apps the user linked in
 * Tilly, keeps their title and text on the phone, and lets the app record
 * the payment. Every other app's notifications are ignored unread.
 */
class PaymentListenerService : NotificationListenerService() {

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        val watched = AutoTrackStore.watched(this)
        if (!watched.contains(sbn.packageName)) return
        val n = sbn.notification ?: return
        // The bank app itself marked it as marketing.
        if (n.category == Notification.CATEGORY_PROMO ||
            n.category == Notification.CATEGORY_RECOMMENDATION
        ) return
        // Group summaries and ongoing ones (music, uploads) are not payments.
        if (n.flags and Notification.FLAG_GROUP_SUMMARY != 0) return
        if (n.flags and Notification.FLAG_ONGOING_EVENT != 0) return

        val extras = n.extras ?: return
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString() ?: ""
        val big = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()
        val text = big ?: extras.getCharSequence(Notification.EXTRA_TEXT)?.toString() ?: ""
        if (title.isBlank() && text.isBlank()) return
        // Only text that names an amount is worth keeping.
        if (!amountHint.containsMatchIn("$title $text")) return

        val app = try {
            packageManager.getApplicationLabel(
                packageManager.getApplicationInfo(sbn.packageName, 0),
            ).toString()
        } catch (e: Exception) {
            sbn.packageName
        }
        val key = sha256("${sbn.packageName}|${sbn.postTime}|$title|$text")
        AutoTrackStore.add(
            this,
            JSONObject()
                .put("key", key)
                .put("package", sbn.packageName)
                .put("app", app)
                .put("title", title.take(300))
                .put("text", text.take(1000))
                .put("postedAt", sbn.postTime)
                .put("category", n.category ?: "")
                .put(
                    "channel",
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) n.channelId ?: "" else "",
                ),
        )
        listener?.invoke()
        if (listener == null) nudge()
    }

    /**
     * One notification for everything waiting, however many payments came
     * in: "Payment spotted in Monzo" or "3 payments spotted: Monzo, Revolut".
     */
    private fun nudge() {
        val apps = AutoTrackStore.pendingApps(this)
        if (apps.isEmpty()) return
        val names = apps.distinct().joinToString(", ")
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL,
                    "Automatic tracking",
                    NotificationManager.IMPORTANCE_LOW,
                ).apply { description = "When Tilly spots a payment in a linked app" },
            )
        }
        val open = Intent(this, MainActivity::class.java)
            .putExtra(EXTRA_ROUTE, "review")
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val pending = PendingIntent.getActivity(
            this, 0, open,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL)
        } else {
            @Suppress("DEPRECATION") Notification.Builder(this)
        }
        val notification = builder
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(
                if (apps.size == 1) "Payment spotted in $names"
                else "${apps.size} payments spotted: $names",
            )
            .setContentText(
                if (apps.size == 1) "Open Tilly to record it and pick a category."
                else "Open Tilly to record them and pick categories.",
            )
            .setNumber(apps.size)
            .setContentIntent(pending)
            .setAutoCancel(true)
            .build()
        try {
            // One notification at a time; a new payment replaces it.
            manager.notify(NUDGE_ID, notification)
        } catch (e: SecurityException) {
            // Notification permission not granted: the payment is still kept.
        }
    }

    private fun sha256(s: String): String =
        MessageDigest.getInstance("SHA-256").digest(s.toByteArray())
            .joinToString("") { "%02x".format(it) }

    companion object {
        const val CHANNEL = "autotrack"
        const val EXTRA_ROUTE = "tilly_route"
        private const val NUDGE_ID = 7301

        /** Set while the app is open, so it records the payment at once. */
        @Volatile
        var listener: (() -> Unit)? = null

        private val amountHint = Regex("""[£€$]|\d[.,]\d{2}\b|\b[A-Z]{3}\b""")
    }
}
