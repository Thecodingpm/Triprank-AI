package com.trippulse.triprank

import android.os.Bundle
import androidx.core.view.WindowCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        WindowCompat.setDecorFitsSystemWindows(window, false)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Register the Chunk 4 native activity recognition plugin.
        flutterEngine.plugins.add(ActivityRecognitionPlugin())
        // Read-only Play Billing purchase-token bridge for backend
        // subscription verification.
        flutterEngine.plugins.add(PlayBillingTokenPlugin())
        // Interactive 360-degree GLB showroom view.
        flutterEngine.plugins.add(CarShowroomPlugin())
    }
}
