package com.flowconsent.reactnative

import com.facebook.react.bridge.Arguments
import com.facebook.react.bridge.Promise
import com.facebook.react.bridge.ReactApplicationContext
import com.facebook.react.bridge.ReadableMap
import com.facebook.react.bridge.WritableArray
import com.facebook.react.bridge.WritableMap
import com.flowconsent.android.FlowConsent
import java.util.concurrent.Executors
import org.json.JSONObject

class FlowConsentModule(context: ReactApplicationContext) : NativeFlowConsentSpec(context) {
    private val io = Executors.newSingleThreadExecutor()

    override fun getName() = NAME

    override fun invalidate() {
        io.shutdown()
        super.invalidate()
    }

    override fun configure(licenseCode: String, workerUrl: String, promise: Promise) = answer(promise) {
        FlowConsent.configure(reactApplicationContext, licenseCode, workerUrl)
        null
    }

    override fun fetchRemoteConfig(debugCountry: String?, promise: Promise) {
        io.execute {
            runCatching { FlowConsentBridge.map(FlowConsent.fetchRemoteConfig(debugCountry)) }.fold(
                { promise.resolve(toWritable(it)) },
                { promise.reject("config_unavailable", it.message ?: "GET /config failed", it) },
            )
        }
    }

    override fun readConsent(promise: Promise) = answer(promise) { FlowConsentBridge.map(FlowConsent.readConsent()) }

    override fun setConsent(
        analytics: Boolean,
        marketing: Boolean,
        preferences: Boolean,
        services: ReadableMap,
        promise: Promise,
    ) = answer(promise) {
        val choices = services.toHashMap().mapValues { it.value == true }
        FlowConsentBridge.map(FlowConsent.setConsent(analytics, marketing, preferences, choices))
    }

    override fun withdrawConsent(promise: Promise) = answer(promise) { FlowConsentBridge.map(FlowConsent.withdrawConsent()) }

    override fun clearConsent(promise: Promise) = answer(promise) {
        FlowConsent.clearConsent()
        FlowConsentBridge.map(FlowConsent.readConsent())
    }

    override fun shouldShowConsentScreen(promise: Promise) = answer(promise) { FlowConsent.shouldShowConsentScreen() }

    override fun googleConsentMap(promise: Promise) = answer(promise) { FlowConsent.googleConsentMap() }

    override fun webViewBootstrapScript(promise: Promise) = answer(promise) { FlowConsent.webViewBootstrapScript() }

    override fun screenContent(promise: Promise) = answer(promise) { FlowConsentBridge.screen(JSONObject()) }

    // App Tracking Transparency exists on iOS only.
    override fun shouldRequestATT(promise: Promise) = answer(promise) { false }

    override fun applyATTDenial(promise: Promise) = readConsent(promise)

    private fun answer(promise: Promise, block: () -> Any?) {
        try {
            promise.resolve(toWritable(block()))
        } catch (e: UninitializedPropertyAccessException) {
            promise.reject("not_configured", "Call FlowConsent.configure() first.", e)
        }
    }

    private fun toWritable(value: Any?): Any? = when (value) {
        is Map<*, *> -> Arguments.createMap().also { map -> value.forEach { (k, v) -> put(map, k as String, v) } }
        is List<*> -> Arguments.createArray().also { array -> value.forEach { add(array, it) } }
        else -> value
    }

    private fun put(map: WritableMap, key: String, value: Any?) = when (val v = toWritable(value)) {
        null -> map.putNull(key)
        is Boolean -> map.putBoolean(key, v)
        is Number -> map.putDouble(key, v.toDouble())
        is WritableMap -> map.putMap(key, v)
        is WritableArray -> map.putArray(key, v)
        else -> map.putString(key, v.toString())
    }

    private fun add(array: WritableArray, value: Any?) = when (val v = toWritable(value)) {
        null -> array.pushNull()
        is Boolean -> array.pushBoolean(v)
        is Number -> array.pushDouble(v.toDouble())
        is WritableMap -> array.pushMap(v)
        is WritableArray -> array.pushArray(v)
        else -> array.pushString(v.toString())
    }

    companion object {
        const val NAME = "FlowConsent"
    }
}
