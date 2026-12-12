package com.example.blockverify

import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity

/// FLAG_SECURE blocks screenshots and screen recording everywhere in the
/// app, and replaces its thumbnail in the recent-apps switcher with a
/// blank placeholder. Set before super.onCreate() so it's in effect from
/// the very first frame — this app displays evidence photos, wallet
/// addresses, and QR checkpoint data that shouldn't be capturable outside
/// the app itself.
class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        window.setFlags(
            WindowManager.LayoutParams.FLAG_SECURE,
            WindowManager.LayoutParams.FLAG_SECURE
        )
        super.onCreate(savedInstanceState)
    }
}
