package com.devnestlab.tilly

import android.content.Context
import android.content.Intent
import android.telephony.TelephonyManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

// A FragmentActivity so the fingerprint / face prompt (local_auth) can show.
class MainActivity : FlutterFragmentActivity() {
    private var autoTrack: AutoTrackChannel? = null
    private var sharedFiles: SharedFileChannel? = null
    private var invites: InviteChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        autoTrack = AutoTrackChannel(this, flutterEngine.dartExecutor.binaryMessenger).also {
            it.launchRoute = intent?.getStringExtra(PaymentListenerService.EXTRA_ROUTE)
        }
        invites = InviteChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        val wasInvite = invites?.handle(intent, notify = false) == true
        sharedFiles = SharedFileChannel(this, flutterEngine.dartExecutor.binaryMessenger).also {
            if (!wasInvite) it.handle(intent, notify = false)
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app/region")
            .setMethodCallHandler { call, result ->
                if (call.method == "getRegionHints") {
                    result.success(regionHints())
                } else {
                    result.notImplemented()
                }
            }
    }

    override fun onResume() {
        super.onResume()
        autoTrack?.attach()
    }

    override fun onPause() {
        autoTrack?.detach()
        super.onPause()
    }

    // Tapping the "payment spotted" notification while the app is open.
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        intent.getStringExtra(PaymentListenerService.EXTRA_ROUTE)?.let {
            autoTrack?.openRoute(it)
        }
        if (invites?.handle(intent, notify = true) != true) {
            sharedFiles?.handle(intent, notify = true)
        }
    }

    /**
     * Country hints used to pick the user's default currency. None of these
     * need a runtime permission. Values are ISO 3166 alpha-2 codes or empty.
     */
    private fun regionHints(): Map<String, String?> {
        val telephony = getSystemService(Context.TELEPHONY_SERVICE) as? TelephonyManager
        return mapOf(
            "simCountry" to telephony?.simCountryIso?.uppercase(Locale.ROOT),
            "networkCountry" to telephony?.networkCountryIso?.uppercase(Locale.ROOT),
            "localeCountry" to Locale.getDefault().country,
        )
    }
}
