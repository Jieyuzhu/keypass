package io.github.jieyuzhu.keypass

import android.os.Build
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import android.util.Base64
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricManager.Authenticators.BIOMETRIC_STRONG
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class BiometricKeystoreBridge(private val activity: FragmentActivity) {
    private val keyAlias = "vaultpass_biometric_wrapping_key_v1"
    private val androidKeyStore = "AndroidKeyStore"

    fun isBiometricAvailable(): Boolean {
        val manager = BiometricManager.from(activity)
        return manager.canAuthenticate(BIOMETRIC_STRONG) == BiometricManager.BIOMETRIC_SUCCESS
    }

    fun clearBiometricKey() {
        val ks = KeyStore.getInstance(androidKeyStore).apply { load(null) }
        if (ks.containsAlias(keyAlias)) {
            ks.deleteEntry(keyAlias)
        }
    }

    private fun getOrCreateKey(): SecretKey {
        val ks = KeyStore.getInstance(androidKeyStore).apply { load(null) }
        val existing = ks.getKey(keyAlias, null) as? SecretKey
        if (existing != null) return existing

        val keyGen = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, androidKeyStore)
        val builder = KeyGenParameterSpec.Builder(
            keyAlias,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .setUserAuthenticationRequired(true)
            .setInvalidatedByBiometricEnrollment(true)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            builder.setUserAuthenticationParameters(0, KeyProperties.AUTH_BIOMETRIC_STRONG)
        } else {
            @Suppress("DEPRECATION")
            builder.setUserAuthenticationValidityDurationSeconds(-1)
        }

        keyGen.init(builder.build())
        return keyGen.generateKey()
    }

    fun wrapVaultKeyWithBiometrics(
        vaultKeyB64: String,
        onSuccess: (wrappedKeyB64: String, nonceB64: String) -> Unit,
        onError: (code: String, message: String) -> Unit
    ) {
        try {
            clearBiometricKey()
            val secretKey = getOrCreateKey()
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.ENCRYPT_MODE, secretKey)

            val promptInfo = BiometricPrompt.PromptInfo.Builder()
                .setTitle("绑定生物识别解锁")
                .setSubtitle("请验证指纹或人脸以保护主密钥")
                .setNegativeButtonText("取消")
                .setAllowedAuthenticators(BIOMETRIC_STRONG)
                .build()

            val executor = ContextCompat.getMainExecutor(activity)
            val prompt = BiometricPrompt(
                activity,
                executor,
                object : BiometricPrompt.AuthenticationCallback() {
                    override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) {
                        try {
                            val unlockedCipher = result.cryptoObject?.cipher
                                ?: return onError("CIPHER_NULL", "CryptoObject cipher unavailable")
                            val plainBytes = Base64.decode(vaultKeyB64, Base64.NO_WRAP)
                            val cipherBytes = unlockedCipher.doFinal(plainBytes)
                            val ivBytes = unlockedCipher.iv
                            plainBytes.fill(0)
                            onSuccess(
                                Base64.encodeToString(cipherBytes, Base64.NO_WRAP),
                                Base64.encodeToString(ivBytes, Base64.NO_WRAP)
                            )
                        } catch (e: Exception) {
                            onError("WRAP_FAILED", e.message ?: "Failed to wrap key")
                        }
                    }

                    override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                        onError("BIOMETRIC_ERROR_$errorCode", errString.toString())
                    }
                }
            )
            prompt.authenticate(promptInfo, BiometricPrompt.CryptoObject(cipher))
        } catch (e: Exception) {
            onError("WRAP_INIT_FAILED", e.message ?: "Failed to initialize biometric wrap")
        }
    }

    fun unlockVaultKeyWithBiometrics(
        wrappedKeyB64: String,
        nonceB64: String,
        onSuccess: (vaultKeyB64: String) -> Unit,
        onError: (code: String, message: String) -> Unit
    ) {
        try {
            val ks = KeyStore.getInstance(androidKeyStore).apply { load(null) }
            val secretKey = ks.getKey(keyAlias, null) as? SecretKey
                ?: return onError("KEY_INVALIDATED", "Biometric key not found or invalidated")

            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            val iv = Base64.decode(nonceB64, Base64.NO_WRAP)
            cipher.init(Cipher.DECRYPT_MODE, secretKey, GCMParameterSpec(128, iv))

            val promptInfo = BiometricPrompt.PromptInfo.Builder()
                .setTitle("验证身份以解锁密码库")
                .setSubtitle("请验证指纹或人脸")
                .setNegativeButtonText("改用主密码")
                .setAllowedAuthenticators(BIOMETRIC_STRONG)
                .build()

            val executor = ContextCompat.getMainExecutor(activity)
            val prompt = BiometricPrompt(
                activity,
                executor,
                object : BiometricPrompt.AuthenticationCallback() {
                    override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) {
                        try {
                            val unlockedCipher = result.cryptoObject?.cipher
                                ?: return onError("CIPHER_NULL", "CryptoObject cipher unavailable")
                            val wrappedBytes = Base64.decode(wrappedKeyB64, Base64.NO_WRAP)
                            val vaultKeyBytes = unlockedCipher.doFinal(wrappedBytes)
                            val b64 = Base64.encodeToString(vaultKeyBytes, Base64.NO_WRAP)
                            vaultKeyBytes.fill(0)
                            onSuccess(b64)
                        } catch (e: Exception) {
                            onError("UNLOCK_FAILED", e.message ?: "Failed to decrypt vault key")
                        }
                    }

                    override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                        onError("BIOMETRIC_ERROR_$errorCode", errString.toString())
                    }
                }
            )
            prompt.authenticate(promptInfo, BiometricPrompt.CryptoObject(cipher))
        } catch (e: KeyPermanentlyInvalidatedException) {
            clearBiometricKey()
            onError("KEY_INVALIDATED", "Biometric enrollment changed; key permanently invalidated")
        } catch (e: Exception) {
            onError("UNLOCK_INIT_FAILED", e.message ?: "Failed to initialize biometric unlock")
        }
    }
}
