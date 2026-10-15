package com.trippulse.triprank

import android.Manifest
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log
import androidx.core.content.ContextCompat
import com.google.android.gms.location.ActivityRecognition
import com.google.android.gms.location.ActivityRecognitionResult
import com.google.android.gms.location.DetectedActivity
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Chunk 4 — Native Low-Power Drive Detection (Android)
 *
 * This plugin bridges Google Play Services Activity Recognition to Flutter.
 *
 * Architecture:
 *   - MethodChannel: start / stop recognition + permission request
 *   - EventChannel:  streams normalised activity events to Dart
 *
 * The detection intentionally requires NO continuous GPS.  Google's
 * Activity Recognition API uses on-device sensor fusion (accelerometer +
 * barometer + gyroscope) at ≈ 1 μA average current draw.
 *
 * Confidence threshold before emitting an "inVehicle" event: 75 %.
 */
class ActivityRecognitionPlugin : FlutterPlugin, MethodChannel.MethodCallHandler,
    EventChannel.StreamHandler, ActivityAware {

    companion object {
        private const val TAG = "NativeActivityPlugin"
        private const val METHOD_CHANNEL = "com.trippulse.triprank/activity_detection"
        private const val EVENT_CHANNEL = "com.trippulse.triprank/activity_detection_events"
        private const val ACTION_ACTIVITY_RESULT =
            "com.trippulse.triprank.ACTIVITY_RECOGNITION_RESULT"

        /** Minimum confidence to emit an inVehicle event (0-100). */
        private const val CONFIDENCE_THRESHOLD = 75

        /** Detection interval in milliseconds. 30 s is a good idle balance. */
        private const val DETECTION_INTERVAL_MS = 30_000L
    }

    // -------------------------------------------------------------------------
    // Plugin infrastructure
    // -------------------------------------------------------------------------

    private lateinit var context: Context
    private var methodChannel: MethodChannel? = null
    private var eventChannel: EventChannel? = null
    private var activityPluginBinding: ActivityPluginBinding? = null

    /** Sink held open while Flutter is subscribed. */
    private var eventSink: EventChannel.EventSink? = null

    // -------------------------------------------------------------------------
    // Activity Recognition state
    // -------------------------------------------------------------------------

    private var pendingIntent: PendingIntent? = null
    private var broadcastReceiver: BroadcastReceiver? = null
    private var isRecognising = false

    // -------------------------------------------------------------------------
    // FlutterPlugin
    // -------------------------------------------------------------------------

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext

        methodChannel = MethodChannel(binding.binaryMessenger, METHOD_CHANNEL)
        methodChannel!!.setMethodCallHandler(this)

        eventChannel = EventChannel(binding.binaryMessenger, EVENT_CHANNEL)
        eventChannel!!.setStreamHandler(this)

        Log.d(TAG, "Plugin attached to Flutter engine")
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        methodChannel?.setMethodCallHandler(null)
        eventChannel?.setStreamHandler(null)
        methodChannel = null
        eventChannel = null
        stopRecognition()
        Log.d(TAG, "Plugin detached from Flutter engine")
    }

    // -------------------------------------------------------------------------
    // ActivityAware
    // -------------------------------------------------------------------------

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activityPluginBinding = binding
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activityPluginBinding = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        activityPluginBinding = binding
    }

    override fun onDetachedFromActivity() {
        activityPluginBinding = null
    }

    // -------------------------------------------------------------------------
    // MethodChannel.MethodCallHandler
    // -------------------------------------------------------------------------

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "requestActivityPermission" -> handleRequestPermission(result)
            "startActivityRecognition"  -> handleStart(result)
            "stopActivityRecognition"   -> handleStop(result)
            else                        -> result.notImplemented()
        }
    }

    private fun handleRequestPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            // Permission not required below API 29.
            result.success(true)
            return
        }
        val granted = ContextCompat.checkSelfPermission(
            context, Manifest.permission.ACTIVITY_RECOGNITION
        ) == PackageManager.PERMISSION_GRANTED

        if (granted) {
            result.success(true)
            return
        }

        // Ask for the permission via the activity.
        val activity = activityPluginBinding?.activity
        if (activity == null) {
            Log.w(TAG, "No activity available to request permission")
            result.success(false)
            return
        }

        // Use a simple ActivityResultLauncher pattern-less request for
        // compatibility.  The next time startActivityRecognition is called
        // the permission will be present if the user granted it.
        activity.requestPermissions(
            arrayOf(Manifest.permission.ACTIVITY_RECOGNITION),
            /* requestCode = */ 0x4001
        )

        // Return the current state immediately; Dart can retry start() after
        // the user responds to the system dialog.
        result.success(false)
    }

    private fun handleStart(result: MethodChannel.Result) {
        if (isRecognising) {
            result.success(null)
            return
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val granted = ContextCompat.checkSelfPermission(
                context, Manifest.permission.ACTIVITY_RECOGNITION
            ) == PackageManager.PERMISSION_GRANTED
            if (!granted) {
                result.error(
                    "PERMISSION_DENIED",
                    "ACTIVITY_RECOGNITION permission not granted",
                    null
                )
                return
            }
        }

        startRecognition()
        result.success(null)
    }

    private fun handleStop(result: MethodChannel.Result) {
        stopRecognition()
        result.success(null)
    }

    // -------------------------------------------------------------------------
    // EventChannel.StreamHandler
    // -------------------------------------------------------------------------

    override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
        eventSink = sink
        Log.d(TAG, "EventChannel: Dart subscribed to activity events")
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
        Log.d(TAG, "EventChannel: Dart unsubscribed from activity events")
    }

    // -------------------------------------------------------------------------
    // Activity Recognition internals
    // -------------------------------------------------------------------------

    private fun startRecognition() {
        if (isRecognising) return

        // Build the PendingIntent that receives broadcast results.
        val intent = Intent(context, ActivityRecognitionReceiver::class.java).apply {
            action = ACTION_ACTIVITY_RESULT
        }
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        pendingIntent = PendingIntent.getBroadcast(context, 0, intent, flags)

        // Register a local BroadcastReceiver to forward events to Flutter.
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(ctx: Context?, intent: Intent?) {
                intent?.let { processRecognitionIntent(it) }
            }
        }
        broadcastReceiver = receiver

        val filter = IntentFilter(ACTION_ACTIVITY_RESULT)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            context.registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            context.registerReceiver(receiver, filter)
        }

        // Register with Google's Activity Recognition API.
        ActivityRecognition.getClient(context)
            .requestActivityUpdates(DETECTION_INTERVAL_MS, pendingIntent!!)
            .addOnSuccessListener {
                isRecognising = true
                Log.d(TAG, "Activity recognition started (interval=${DETECTION_INTERVAL_MS}ms)")
            }
            .addOnFailureListener { e ->
                Log.e(TAG, "Failed to start activity recognition", e)
            }
    }

    private fun stopRecognition() {
        if (!isRecognising && pendingIntent == null) return

        pendingIntent?.let { pi ->
            ActivityRecognition.getClient(context)
                .removeActivityUpdates(pi)
                .addOnSuccessListener {
                    Log.d(TAG, "Activity recognition stopped")
                }
        }
        pendingIntent = null

        broadcastReceiver?.let { context.unregisterReceiver(it) }
        broadcastReceiver = null

        isRecognising = false
    }

    /** Decode an ActivityRecognitionResult and forward to Flutter. */
    private fun processRecognitionIntent(intent: Intent) {
        if (!ActivityRecognitionResult.hasResult(intent)) return

        val result = ActivityRecognitionResult.extractResult(intent) ?: return
        val mostProbable = result.mostProbableActivity

        Log.d(
            TAG,
            "Activity detected: type=${mostProbable.type} " +
            "confidence=${mostProbable.confidence}"
        )

        val type: String
        val confidence = mostProbable.confidence

        type = when {
            mostProbable.type == DetectedActivity.IN_VEHICLE &&
            confidence >= CONFIDENCE_THRESHOLD -> "inVehicle"

            mostProbable.type == DetectedActivity.IN_VEHICLE &&
            confidence < CONFIDENCE_THRESHOLD -> "uncertain"

            mostProbable.type == DetectedActivity.STILL ||
            mostProbable.type == DetectedActivity.ON_FOOT ||
            mostProbable.type == DetectedActivity.WALKING ||
            mostProbable.type == DetectedActivity.RUNNING ||
            mostProbable.type == DetectedActivity.ON_BICYCLE -> "notInVehicle"

            else -> "uncertain"
        }

        val payload = mapOf(
            "type"       to type,
            "confidence" to confidence,
            "timestamp"  to System.currentTimeMillis()
        )

        // EventSink must be called on the main thread.
        android.os.Handler(android.os.Looper.getMainLooper()).post {
            eventSink?.success(payload)
        }
    }
}

/**
 * Manifest-registered receiver that wakes the app when the OS delivers
 * Activity Recognition results (works even with app backgrounded).
 */
class ActivityRecognitionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        // Re-broadcast locally so [ActivityRecognitionPlugin] picks it up.
        val local = Intent("com.trippulse.triprank.ACTIVITY_RECOGNITION_RESULT")
        local.setPackage(context.packageName)
        intent.extras?.let { local.putExtras(it) }
        // Copy the original activity result.
        local.putExtras(intent.extras ?: android.os.Bundle.EMPTY)
        // Android < 34: we need to pass the original intent action data through.
        // The simplest safe approach: re-send the original intent locally.
        context.sendBroadcast(local)
    }
}
