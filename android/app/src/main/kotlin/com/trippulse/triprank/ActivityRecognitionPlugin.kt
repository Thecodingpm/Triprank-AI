package com.trippulse.triprank

import android.Manifest
import android.annotation.SuppressLint
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import com.google.android.gms.location.ActivityRecognition
import com.google.android.gms.location.ActivityRecognitionResult
import com.google.android.gms.location.DetectedActivity
import com.google.android.gms.location.Geofence
import com.google.android.gms.location.GeofencingEvent
import com.google.android.gms.location.GeofencingRequest
import com.google.android.gms.location.LocationServices
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry

/**
 * Native Low-Power Drive Detection (Android)
 *
 * Bridges Google Play Services Activity Recognition and a 150m low-power exit
 * wake geofence to Flutter without continuous GPS polling.
 */
class ActivityRecognitionPlugin : FlutterPlugin, MethodChannel.MethodCallHandler,
    EventChannel.StreamHandler, ActivityAware, PluginRegistry.RequestPermissionsResultListener {

    companion object {
        private const val TAG = "NativeActivityPlugin"
        private const val METHOD_CHANNEL = "com.trippulse.triprank/activity_detection"
        private const val EVENT_CHANNEL = "com.trippulse.triprank/activity_detection_events"
        private const val ACTION_ACTIVITY_RESULT =
            "com.trippulse.triprank.ACTIVITY_RECOGNITION_RESULT"
        private const val ACTION_WAKE_GEOFENCE =
            "com.trippulse.triprank.WAKE_GEOFENCE_TRANSITION"
        private const val WAKE_GEOFENCE_ID = "com.triprank.geofence.wake"
        private const val WAKE_GEOFENCE_RADIUS_METERS = 150f
        private const val CONFIDENCE_THRESHOLD = 75
        private const val DETECTION_INTERVAL_MS = 30_000L
        private const val REQ_CODE_ACTIVITY_PERMISSION = 0x4001
        private const val WAKE_NOTIFICATION_ID = 4401
        private const val WAKE_CHANNEL_ID = "trip_updates"
        private const val PREF_FILE = "FlutterSharedPreferences"
        private const val PREF_KEY_AUTO_DETECT = "flutter.auto_detect_drives"

        @Volatile
        var activeInstance: ActivityRecognitionPlugin? = null
            private set

        @Volatile
        private var pendingWakePayload: Map<String, Any>? = null

        fun isAutoDetectEnabled(context: Context): Boolean {
            return context.getSharedPreferences(PREF_FILE, Context.MODE_PRIVATE)
                .getBoolean(PREF_KEY_AUTO_DETECT, false)
        }

        fun activityPendingIntent(context: Context): PendingIntent {
            val intent = Intent(context, ActivityRecognitionReceiver::class.java).apply {
                action = ACTION_ACTIVITY_RESULT
            }
            val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
            return PendingIntent.getBroadcast(context, 0, intent, flags)
        }

        fun wakeGeofencePendingIntent(context: Context): PendingIntent {
            val intent = Intent(context, WakeGeofenceReceiver::class.java).apply {
                action = ACTION_WAKE_GEOFENCE
            }
            val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
            return PendingIntent.getBroadcast(context, 1, intent, flags)
        }

        @SuppressLint("MissingPermission")
        fun armRecognitionFromContext(context: Context) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q &&
                ContextCompat.checkSelfPermission(
                    context, Manifest.permission.ACTIVITY_RECOGNITION
                ) != PackageManager.PERMISSION_GRANTED
            ) {
                return
            }
            ActivityRecognition.getClient(context)
                .requestActivityUpdates(DETECTION_INTERVAL_MS, activityPendingIntent(context))
                .addOnFailureListener { e ->
                    Log.e(TAG, "Failed to start background activity recognition", e)
                }
        }

        @SuppressLint("MissingPermission")
        fun plantWakeGeofenceFromContext(context: Context) {
            val hasFine = ContextCompat.checkSelfPermission(
                context, Manifest.permission.ACCESS_FINE_LOCATION
            ) == PackageManager.PERMISSION_GRANTED
            val hasBg = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                ContextCompat.checkSelfPermission(
                    context, Manifest.permission.ACCESS_BACKGROUND_LOCATION
                ) == PackageManager.PERMISSION_GRANTED
            } else {
                true
            }
            if (!hasFine || !hasBg) return

            LocationServices.getFusedLocationProviderClient(context).lastLocation
                .addOnSuccessListener { location ->
                    if (location == null) return@addOnSuccessListener
                    val geofencingClient = LocationServices.getGeofencingClient(context)
                    geofencingClient.removeGeofences(listOf(WAKE_GEOFENCE_ID))
                        .addOnCompleteListener {
                            val geofence = Geofence.Builder()
                                .setRequestId(WAKE_GEOFENCE_ID)
                                .setCircularRegion(
                                    location.latitude,
                                    location.longitude,
                                    WAKE_GEOFENCE_RADIUS_METERS
                                )
                                .setExpirationDuration(Geofence.NEVER_EXPIRE)
                                .setTransitionTypes(Geofence.GEOFENCE_TRANSITION_EXIT)
                                .build()

                            val request = GeofencingRequest.Builder()
                                .setInitialTrigger(0)
                                .addGeofence(geofence)
                                .build()

                            geofencingClient.addGeofences(
                                request,
                                wakeGeofencePendingIntent(context)
                            ).addOnFailureListener { e ->
                                Log.w(TAG, "Failed to plant wake geofence", e)
                            }
                        }
                }
        }

        fun clearWakeGeofenceFromContext(context: Context) {
            LocationServices.getGeofencingClient(context)
                .removeGeofences(listOf(WAKE_GEOFENCE_ID))
        }

        fun onActivityResultFromReceiver(context: Context, intent: Intent) {
            if (!ActivityRecognitionResult.hasResult(intent)) return
            val result = ActivityRecognitionResult.extractResult(intent) ?: return
            val mostProbable = result.mostProbableActivity
            val confidence = mostProbable.confidence

            val type = when {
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

            val payload = mapOf<String, Any>(
                "type" to type,
                "confidence" to confidence,
                "timestamp" to System.currentTimeMillis()
            )
            deliverOrQueue(context, payload, notifyIfKilled = (type == "inVehicle"))
        }

        fun onWakeGeofenceExit(context: Context) {
            clearWakeGeofenceFromContext(context)
            armRecognitionFromContext(context)
            val payload = mapOf<String, Any>(
                "type" to "inVehicle",
                "confidence" to 85,
                "timestamp" to System.currentTimeMillis()
            )
            deliverOrQueue(context, payload, notifyIfKilled = true)
        }

        private fun deliverOrQueue(
            context: Context,
            payload: Map<String, Any>,
            notifyIfKilled: Boolean
        ) {
            val instance = activeInstance
            if (instance != null) {
                Handler(Looper.getMainLooper()).post {
                    val sink = instance.eventSink
                    if (sink != null) {
                        sink.success(payload)
                    } else if (notifyIfKilled && isAutoDetectEnabled(context)) {
                        pendingWakePayload = payload
                        showWakeNotification(context)
                    }
                }
                return
            }

            if (notifyIfKilled && isAutoDetectEnabled(context)) {
                pendingWakePayload = payload
                showWakeNotification(context)
            }
        }

        @SuppressLint("MissingPermission")
        private fun showWakeNotification(context: Context) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                ContextCompat.checkSelfPermission(
                    context, Manifest.permission.POST_NOTIFICATIONS
                ) != PackageManager.PERMISSION_GRANTED
            ) {
                return
            }

            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            if (manager != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val existing = manager.getNotificationChannel(WAKE_CHANNEL_ID)
                if (existing == null) {
                    val channel = NotificationChannel(
                        WAKE_CHANNEL_ID,
                        "Trip Scores & Analytics",
                        NotificationManager.IMPORTANCE_HIGH
                    )
                    manager.createNotificationChannel(channel)
                }
            }

            val launchIntent = context.packageManager.getLaunchIntentForPackage(context.packageName)
                ?.apply {
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
                } ?: return

            val pendingFlags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            val contentIntent = PendingIntent.getActivity(context, 4401, launchIntent, pendingFlags)

            val notification = NotificationCompat.Builder(context, WAKE_CHANNEL_ID)
                .setSmallIcon(R.mipmap.ic_launcher)
                .setContentTitle("Drive detected")
                .setContentText("Tap to open TripRank and record your trip.")
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setAutoCancel(true)
                .setContentIntent(contentIntent)
                .build()

            NotificationManagerCompat.from(context).notify(WAKE_NOTIFICATION_ID, notification)
        }
    }

    private lateinit var context: Context
    private var methodChannel: MethodChannel? = null
    private var eventChannel: EventChannel? = null
    private var activityPluginBinding: ActivityPluginBinding? = null
    private var eventSink: EventChannel.EventSink? = null
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var isRecognising = false

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        activeInstance = this

        methodChannel = MethodChannel(binding.binaryMessenger, METHOD_CHANNEL)
        methodChannel!!.setMethodCallHandler(this)

        eventChannel = EventChannel(binding.binaryMessenger, EVENT_CHANNEL)
        eventChannel!!.setStreamHandler(this)

        Log.d(TAG, "Plugin attached to Flutter engine")
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        if (activeInstance === this) {
            activeInstance = null
        }
        methodChannel?.setMethodCallHandler(null)
        eventChannel?.setStreamHandler(null)
        methodChannel = null
        eventChannel = null
        pendingPermissionResult = null
        Log.d(TAG, "Plugin detached from Flutter engine")
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activityPluginBinding = binding
        binding.addRequestPermissionsResultListener(this)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activityPluginBinding?.removeRequestPermissionsResultListener(this)
        activityPluginBinding = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        activityPluginBinding = binding
        binding.addRequestPermissionsResultListener(this)
    }

    override fun onDetachedFromActivity() {
        activityPluginBinding?.removeRequestPermissionsResultListener(this)
        activityPluginBinding = null
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ): Boolean {
        if (requestCode != REQ_CODE_ACTIVITY_PERMISSION) return false
        val pending = pendingPermissionResult
        pendingPermissionResult = null
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        pending?.success(granted)
        return true
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "requestActivityPermission" -> handleRequestPermission(result)
            "startActivityRecognition" -> handleStart(result)
            "stopActivityRecognition" -> handleStop(result)
            "plantWakeGeofence" -> {
                plantWakeGeofenceFromContext(context)
                result.success(null)
            }
            "clearWakeGeofence" -> {
                clearWakeGeofenceFromContext(context)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun handleRequestPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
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

        val activity = activityPluginBinding?.activity
        if (activity == null) {
            Log.w(TAG, "No activity available to request permission")
            result.success(false)
            return
        }

        pendingPermissionResult?.success(false)
        pendingPermissionResult = result
        activity.requestPermissions(
            arrayOf(Manifest.permission.ACTIVITY_RECOGNITION),
            REQ_CODE_ACTIVITY_PERMISSION
        )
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

        armRecognitionFromContext(context)
        plantWakeGeofenceFromContext(context)
        isRecognising = true
        result.success(null)
    }

    private fun handleStop(result: MethodChannel.Result) {
        if (isRecognising) {
            ActivityRecognition.getClient(context)
                .removeActivityUpdates(activityPendingIntent(context))
            isRecognising = false
        }
        clearWakeGeofenceFromContext(context)
        result.success(null)
    }

    override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
        eventSink = sink
        Log.d(TAG, "EventChannel: Dart subscribed to activity events")
        val queued = pendingWakePayload
        if (queued != null) {
            pendingWakePayload = null
            sink.success(queued)
        }
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
        Log.d(TAG, "EventChannel: Dart unsubscribed from activity events")
    }
}

/**
 * Manifest-registered receiver that processes OS Activity Recognition updates
 * while the app is foregrounded or backgrounded.
 */
class ActivityRecognitionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        ActivityRecognitionPlugin.onActivityResultFromReceiver(context, intent)
    }
}

/**
 * Manifest-registered receiver triggered when the user exits the 150m parked
 * wake geofence.
 */
class WakeGeofenceReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val event = GeofencingEvent.fromIntent(intent) ?: return
        if (event.hasError()) return
        if (event.geofenceTransition == Geofence.GEOFENCE_TRANSITION_EXIT) {
            ActivityRecognitionPlugin.onWakeGeofenceExit(context)
        }
    }
}

/**
 * Re-arms Activity Recognition and the 150m wake geofence after device reboot
 * or app update whenever the user previously enabled Auto-Detect Drives.
 */
class AutoDriveBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        if (action != Intent.ACTION_BOOT_COMPLETED &&
            action != Intent.ACTION_MY_PACKAGE_REPLACED &&
            action != "android.intent.action.QUICKBOOT_POWERON"
        ) {
            return
        }
        if (ActivityRecognitionPlugin.isAutoDetectEnabled(context)) {
            ActivityRecognitionPlugin.armRecognitionFromContext(context)
            ActivityRecognitionPlugin.plantWakeGeofenceFromContext(context)
        }
    }
}
