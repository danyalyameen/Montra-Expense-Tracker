package com.example.expense_tracker

import android.content.Context
import android.telephony.TelephonyManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

// A FragmentActivity so the fingerprint / face prompt (local_auth) can show.
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app/region")
            .setMethodCallHandler { call, result ->
                if (call.method == "getRegionHints") {
                    result.success(regionHints())
                } else {
                    result.notImplemented()
                }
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
