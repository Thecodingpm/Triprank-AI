package com.trippulse.triprank

import android.content.Context
import com.android.billingclient.api.BillingClient
import com.android.billingclient.api.BillingClientStateListener
import com.android.billingclient.api.BillingResult
import com.android.billingclient.api.PendingPurchasesParams
import com.android.billingclient.api.PurchasesUpdatedListener
import com.android.billingclient.api.QueryPurchasesParams
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Read-only bridge to Android's Play Billing Library, used only to read the
 * purchase token of the subscription(s) this device currently owns, so the
 * backend can verify them directly with the Google Play Developer API
 * (purchases.subscriptionsv2.get). RevenueCat's SDK brokers every actual
 * purchase and never exposes this token itself — checked directly against
 * its Dart SDK source, neither `StoreTransaction` nor `CustomerInfo` carry
 * one (see PlayPurchaseTokenBridge in the Flutter app).
 *
 * This NEVER calls launchBillingFlow. It opens a short-lived, separate
 * BillingClient connection purely to call queryPurchasesAsync (Google's own
 * read-only purchase-query API), then closes that connection immediately —
 * it cannot create a purchase or interfere with RevenueCat's own billing
 * connection.
 */
class PlayBillingTokenPlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    companion object {
        private const val METHOD_CHANNEL = "com.trippulse.triprank/play_billing"
    }

    private lateinit var context: Context
    private var methodChannel: MethodChannel? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        methodChannel = MethodChannel(binding.binaryMessenger, METHOD_CHANNEL)
        methodChannel?.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        methodChannel?.setMethodCallHandler(null)
        methodChannel = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "queryActiveSubscriptionPurchaseTokens") {
            result.notImplemented()
            return
        }
        queryActiveSubscriptionPurchaseTokens(result)
    }

    private fun queryActiveSubscriptionPurchaseTokens(result: MethodChannel.Result) {
        // Required by BillingClient.newBuilder even though this client never
        // launches a purchase flow and so never receives an update here.
        val listener = PurchasesUpdatedListener { _, _ -> }
        val client = BillingClient.newBuilder(context)
            .setListener(listener)
            .enablePendingPurchases(
                PendingPurchasesParams.newBuilder().enableOneTimeProducts().build()
            )
            .build()

        client.startConnection(object : BillingClientStateListener {
            override fun onBillingSetupFinished(billingResult: BillingResult) {
                if (billingResult.responseCode != BillingClient.BillingResponseCode.OK) {
                    client.endConnection()
                    result.success(emptyList<String>())
                    return
                }
                val params = QueryPurchasesParams.newBuilder()
                    .setProductType(BillingClient.ProductType.SUBS)
                    .build()
                client.queryPurchasesAsync(params) { _, purchases ->
                    val tokens = purchases.map { it.purchaseToken }
                    client.endConnection()
                    result.success(tokens)
                }
            }

            override fun onBillingServiceDisconnected() {
                // No retry here — the caller (PremiumService) already retries
                // on its own schedule (sign-in, resume, entitlement changes).
            }
        })
    }
}
