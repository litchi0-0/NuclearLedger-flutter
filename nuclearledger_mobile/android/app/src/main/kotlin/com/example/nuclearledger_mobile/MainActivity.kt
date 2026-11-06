package com.example.nuclearledger_mobile

import android.content.Intent
import android.content.res.Configuration
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val settings by lazy { getSharedPreferences("walnut_overlay", MODE_PRIVATE) }
    private var awaitingPermission = false
    private var baseGrowth = 0
    private var activePet = false
    private var quickEntry = false
    private fun interactions() = settings.getInt("interactions", 0)
    private fun stage(): Int = when {
        baseGrowth + interactions() >= 60 -> 4
        baseGrowth + interactions() >= 40 -> 3
        baseGrowth + interactions() >= 20 -> 2
        baseGrowth + interactions() >= 5 -> 1
        else -> 0
    }
    private var overlay: WalnutSystemOverlay? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "nuclearledger/walnut_overlay")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "status" -> result.success(enabled() && canOverlay())
                    "snapshot" -> {
                        result.success(mapOf("interactions" to interactions(), "quickEntry" to quickEntry))
                        quickEntry = false
                    }
                    "setBaseGrowth" -> {
                        baseGrowth = call.argument<Int>("growth") ?: 0
                        activePet = call.argument<Boolean>("active") == true
                        result.success(null)
                    }
                    "enable" -> {
                        when {
                            Build.VERSION.SDK_INT < Build.VERSION_CODES.O -> result.success("unsupported")
                            canOverlay() -> {
                                setEnabled(true)
                                result.success("enabled")
                            }
                            else -> {
                                awaitingPermission = true
                                try {
                                    startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                                        Uri.parse("package:$packageName")))
                                    result.success("permission")
                                } catch (_: RuntimeException) {
                                    awaitingPermission = false
                                    result.success("unavailable")
                                }
                            }
                        }
                    }
                    "disable" -> {
                        awaitingPermission = false
                        setEnabled(false)
                        hideOverlay()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onStart() {
        super.onStart()
        hideOverlay()
    }

    override fun onResume() {
        super.onResume()
        if (awaitingPermission) {
            awaitingPermission = false
            setEnabled(canOverlay())
        }
    }

    override fun onStop() {
        super.onStop()
        if (!isChangingConfigurations && !isFinishing && !awaitingPermission && activePet && enabled() && canOverlay()) {
            overlay = try {
                WalnutSystemOverlay(
                    this, settings, ::stage,
                    interact = {
                        settings.edit().putInt("interactions", interactions() + 1).apply()
                    },
                    openLedger = {
                        quickEntry = true
                        startActivity(Intent(this, MainActivity::class.java)
                            .addFlags(Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or Intent.FLAG_ACTIVITY_NEW_TASK))
                    },
                ).takeIf { it.show() }
            } catch (error: RuntimeException) {
                Log.w("WalnutOverlay", "Could not create the floating pet", error)
                null
            }
        }
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        overlay?.reposition()
    }

    override fun onDestroy() {
        hideOverlay()
        super.onDestroy()
    }

    private fun canOverlay() = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
        Settings.canDrawOverlays(this)

    private fun enabled() = settings.getBoolean("enabled", false)

    private fun setEnabled(value: Boolean) = settings.edit().putBoolean("enabled", value).apply()

    private fun hideOverlay() {
        overlay?.close()
        overlay = null
    }
}
