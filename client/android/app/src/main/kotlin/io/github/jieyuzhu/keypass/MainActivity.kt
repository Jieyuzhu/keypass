package io.github.jieyuzhu.keypass

import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private val channelName = "com.vaultpass/security"

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Prevent screenshots, screen recording, and recent-apps thumbnail leaks
        window.setFlags(
            WindowManager.LayoutParams.FLAG_SECURE,
            WindowManager.LayoutParams.FLAG_SECURE
        )
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val biometricBridge = BiometricKeystoreBridge(this)
        val clipboardHelper = SensitiveClipboardHelper(this)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isBiometricAvailable" -> {
                        result.success(biometricBridge.isBiometricAvailable())
                    }
                    "wrapVaultKey" -> {
                        val vaultKeyB64 = call.argument<String>("vaultKey")
                        if (vaultKeyB64 == null) {
                            result.error("INVALID_ARGS", "vaultKey is required", null)
                            return@setMethodCallHandler
                        }
                        biometricBridge.wrapVaultKeyWithBiometrics(
                            vaultKeyB64 = vaultKeyB64,
                            onSuccess = { wrapped, nonce ->
                                result.success(mapOf("wrappedKey" to wrapped, "nonce" to nonce))
                            },
                            onError = { code, message ->
                                result.error(code, message, null)
                            }
                        )
                    }
                    "unlockVaultKey" -> {
                        val wrapped = call.argument<String>("wrappedKey")
                        val nonce = call.argument<String>("nonce")
                        if (wrapped == null || nonce == null) {
                            result.error("INVALID_ARGS", "wrappedKey and nonce are required", null)
                            return@setMethodCallHandler
                        }
                        biometricBridge.unlockVaultKeyWithBiometrics(
                            wrappedKeyB64 = wrapped,
                            nonceB64 = nonce,
                            onSuccess = { vaultKeyB64 ->
                                result.success(vaultKeyB64)
                            },
                            onError = { code, message ->
                                result.error(code, message, null)
                            }
                        )
                    }
                    "clearBiometricKey" -> {
                        biometricBridge.clearBiometricKey()
                        result.success(null)
                    }
                    "copySensitive" -> {
                        val text = call.argument<String>("text") ?: ""
                        clipboardHelper.copySensitive(text)
                        result.success(null)
                    }
                    "clearClipboard" -> {
                        clipboardHelper.clearClipboard()
                        result.success(null)
                    }
                    "setScreenProtection" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: true
                        if (enabled) {
                            window.setFlags(
                                WindowManager.LayoutParams.FLAG_SECURE,
                                WindowManager.LayoutParams.FLAG_SECURE
                            )
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
