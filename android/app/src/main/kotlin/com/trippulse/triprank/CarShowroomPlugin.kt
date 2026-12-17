package com.trippulse.triprank

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Color
import android.os.Handler
import android.os.Looper
import android.util.Base64
import android.view.MotionEvent
import android.view.View
import android.webkit.JavascriptInterface
import android.webkit.WebSettings
import android.webkit.WebView
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

/**
 * Registers the Android 360-degree 3D GLB car showroom view (`triprank/car_showroom_3d`).
 */
class CarShowroomPlugin : FlutterPlugin {
    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        binding.platformViewRegistry.registerViewFactory(
            "triprank/car_showroom_3d",
            CarShowroomViewFactory(binding.binaryMessenger)
        )
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) = Unit
}

private class CarShowroomViewFactory(
    private val messenger: BinaryMessenger
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {

    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        @Suppress("UNCHECKED_CAST")
        val params = args as? Map<String, Any?>
        val initialAssetPath = params?.get("assetPath") as? String
        return CarShowroomPlatformView(context, messenger, viewId, initialAssetPath)
    }
}

@SuppressLint("SetJavaScriptEnabled", "ClickableViewAccessibility")
private class CarShowroomPlatformView(
    private val context: Context,
    messenger: BinaryMessenger,
    viewId: Int,
    initialAssetPath: String?
) : PlatformView {

    private val webView: WebView = WebView(context)
    private val channel = MethodChannel(messenger, "triprank/car_showroom_3d_$viewId")
    private val mainHandler = Handler(Looper.getMainLooper())
    private var isHtmlLoaded = false
    private var pendingDataUri: String? = null

    init {
        webView.setBackgroundColor(Color.TRANSPARENT)
        webView.isVerticalScrollBarEnabled = false
        webView.isHorizontalScrollBarEnabled = false
        webView.overScrollMode = View.OVER_SCROLL_NEVER

        webView.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            cacheMode = WebSettings.LOAD_DEFAULT
            allowFileAccess = false
        }

        // Prevent parent BottomSheet / ScrollView from stealing horizontal 360 drag gestures.
        webView.setOnTouchListener { view, event ->
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN, MotionEvent.ACTION_MOVE -> {
                    view.parent?.requestDisallowInterceptTouchEvent(true)
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                    view.parent?.requestDisallowInterceptTouchEvent(false)
                }
            }
            false
        }

        webView.addJavascriptInterface(ShowroomBridge(), "AndroidShowroom")

        channel.setMethodCallHandler { call, result ->
            if (call.method == "setModel") {
                val assetPath = call.argument<String>("assetPath")
                if (assetPath != null) {
                    loadAssetModel(assetPath)
                }
                result.success(null)
            } else {
                result.notImplemented()
            }
        }

        loadViewerShell(initialDataUri = initialAssetPath?.let { glbDataUri(it) })
    }

    override fun getView(): View = webView

    override fun dispose() {
        channel.setMethodCallHandler(null)
        webView.removeJavascriptInterface("AndroidShowroom")
        webView.destroy()
    }

    private fun glbDataUri(assetPath: String): String? {
        return try {
            val key = FlutterInjector.instance().flutterLoader().getLookupKeyForAsset(assetPath)
            val bytes = context.assets.open(key).use { it.readBytes() }
            val b64 = Base64.encodeToString(bytes, Base64.NO_WRAP)
            "data:model/gltf-binary;base64,$b64"
        } catch (_: Exception) {
            null
        }
    }

    private fun loadAssetModel(assetPath: String) {
        val dataUri = glbDataUri(assetPath)
        if (dataUri == null) {
            channel.invokeMethod("onError", null)
            return
        }
        if (!isHtmlLoaded) {
            pendingDataUri = dataUri
            return
        }
        applyModelDataUri(dataUri)
    }

    private fun applyModelDataUri(dataUri: String) {
        val escaped = dataUri
            .replace("\\", "\\\\")
            .replace("'", "\\'")
        val script = "if (window.__setCarModel) { window.__setCarModel('$escaped'); }"
        webView.evaluateJavascript(script, null)
    }

    private fun loadViewerShell(initialDataUri: String?) {
        val srcAttr = if (initialDataUri != null) "src=\"$initialDataUri\"" else ""
        val html = """
            <!DOCTYPE html>
            <html>
            <head>
              <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no">
              <style>
                html, body {
                  margin: 0;
                  padding: 0;
                  width: 100%;
                  height: 100%;
                  overflow: hidden;
                  background: transparent;
                }
                model-viewer {
                  width: 100%;
                  height: 100%;
                  background: transparent;
                  --poster-color: transparent;
                }
              </style>
              <script type="module" src="https://ajax.googleapis.com/ajax/libs/model-viewer/3.5.0/model-viewer.min.js"
                onerror="if (window.AndroidShowroom) AndroidShowroom.postMessage('error')"></script>
            </head>
            <body>
              <model-viewer
                id="mv"
                $srcAttr
                auto-rotate
                auto-rotate-delay="0"
                rotation-per-second="26deg"
                camera-controls
                disable-zoom
                interaction-prompt="none"
                camera-orbit="35deg 70deg 108%"
                min-camera-orbit="auto 45deg auto"
                max-camera-orbit="auto 88deg auto"
                shadow-intensity="0.7"
                shadow-softness="0.9"
                exposure="1.15"
                environment-image="neutral">
              </model-viewer>
              <script>
                const mv = document.getElementById('mv');
                mv.addEventListener('load', () => {
                  if (window.AndroidShowroom) AndroidShowroom.postMessage('ready');
                });
                mv.addEventListener('error', () => {
                  if (window.AndroidShowroom) AndroidShowroom.postMessage('error');
                });
                window.__setCarModel = (uri) => {
                  mv.src = uri;
                };
              </script>
            </body>
            </html>
        """.trimIndent()
        webView.loadDataWithBaseURL("https://localhost/", html, "text/html", "utf-8", null)
    }

    private inner class ShowroomBridge {
        @JavascriptInterface
        fun postMessage(status: String) {
            mainHandler.post {
                if (status == "ready") {
                    isHtmlLoaded = true
                    val queued = pendingDataUri
                    if (queued != null) {
                        pendingDataUri = null
                        applyModelDataUri(queued)
                    }
                    channel.invokeMethod("onReady", null)
                } else if (status == "error") {
                    channel.invokeMethod("onError", null)
                }
            }
        }
    }
}
