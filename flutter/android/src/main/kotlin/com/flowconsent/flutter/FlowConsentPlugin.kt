package com.flowconsent.flutter

import android.content.Context
import android.os.Handler
import android.os.Looper
import com.flowconsent.android.FlowConsent
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors
import org.json.JSONObject

class FlowConsentPlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    private lateinit var channel: MethodChannel
    private lateinit var context: Context
    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "com.flowconsent/sdk")
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        io.shutdown()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "configure" -> {
                    FlowConsent.configure(context, call.argument<String>("licenseCode")!!, call.argument<String>("workerUrl")!!)
                    result.success(null)
                }
                "fetchRemoteConfig" -> fetch(call.argument<String>("debugCountry"), result)
                "readConsent" -> result.success(FlowConsentBridge.map(FlowConsent.readConsent()))
                "setConsent" -> result.success(
                    FlowConsentBridge.map(
                        FlowConsent.setConsent(
                            analytics = call.argument<Boolean>("analytics") ?: false,
                            marketing = call.argument<Boolean>("marketing") ?: false,
                            preferences = call.argument<Boolean>("preferences") ?: false,
                            services = call.argument<Map<String, Boolean>>("services") ?: emptyMap(),
                        ),
                    ),
                )
                "withdrawConsent" -> result.success(FlowConsentBridge.map(FlowConsent.withdrawConsent()))
                "clearConsent" -> {
                    FlowConsent.clearConsent()
                    result.success(FlowConsentBridge.map(FlowConsent.readConsent()))
                }
                "shouldShowConsentScreen" -> result.success(FlowConsent.shouldShowConsentScreen())
                "googleConsentMap" -> result.success(FlowConsent.googleConsentMap())
                "webViewBootstrapScript" -> result.success(FlowConsent.webViewBootstrapScript())
                "screenContent" -> result.success(FlowConsentBridge.screen(JSONObject()))
                // App Tracking Transparency exists on iOS only.
                "shouldRequestATT" -> result.success(false)
                "applyATTDenial" -> result.success(FlowConsentBridge.map(FlowConsent.readConsent()))
                else -> result.notImplemented()
            }
        } catch (e: UninitializedPropertyAccessException) {
            result.error("not_configured", "Call FlowConsent.configure() first.", null)
        }
    }

    private fun fetch(debugCountry: String?, result: MethodChannel.Result) {
        io.execute {
            val outcome = runCatching { FlowConsentBridge.map(FlowConsent.fetchRemoteConfig(debugCountry)) }
            main.post {
                outcome.fold(
                    { result.success(it) },
                    { result.error("config_unavailable", it.message ?: "GET /config failed", null) },
                )
            }
        }
    }
}
