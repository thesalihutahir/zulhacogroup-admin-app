package com.zulhaco.zulhaco_admin

import android.content.Context
import android.os.Build
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricManager.Authenticators.BIOMETRIC_STRONG
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Keeps the key that lets the CEO or CFO confirm a transfer with a fingerprint. The phone's own secure chip opens it for
 * one fingerprint at a time, never for the phone's PIN, and destroys it when a fingerprint is added to the phone.
 */
class SendKey(private val activity: FragmentActivity) : MethodChannel.MethodCallHandler {
    private val alias = "zulhaco_send"
    private val store get() = activity.getSharedPreferences("zulhaco_send", Context.MODE_PRIVATE)
    private val keys get() = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "ready" -> result.success(
                    BiometricManager.from(activity).canAuthenticate(BIOMETRIC_STRONG) == BiometricManager.BIOMETRIC_SUCCESS
                )
                "save" -> save(call.arguments as String, result)
                "read" -> read(call.argument<String>("title")!!, call.argument<String>("text")!!, result)
                "clear" -> {
                    clear()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            // The key is gone (a fingerprint was added), or this phone's reader is not strong enough for it.
            clear()
            result.error("gone", e.javaClass.simpleName, null)
        }
    }

    private fun save(value: String, result: MethodChannel.Result) {
        clear()
        val spec = KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .setUserAuthenticationRequired(true)
            .setInvalidatedByBiometricEnrollment(true)
        if (Build.VERSION.SDK_INT >= 30) spec.setUserAuthenticationParameters(0, KeyProperties.AUTH_BIOMETRIC_STRONG)
        val key = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").run {
            init(spec.build())
            generateKey()
        }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.ENCRYPT_MODE, key) }
        ask("Use your fingerprint to send money", "Touch the reader to set it up.", "Not now", cipher, result) {
            val data = it.doFinal(value.toByteArray())
            store.edit().putString("iv", text(it.iv)).putString("data", text(data)).apply()
            null
        }
    }

    private fun read(title: String, about: String, result: MethodChannel.Result) {
        val iv = store.getString("iv", null)
        val data = store.getString("data", null)
        val key = keys.getKey(alias, null) as SecretKey?
        if (iv == null || data == null || key == null) {
            clear()
            return result.error("gone", null, null)
        }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply {
            init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, bytes(iv)))
        }
        ask(title, about, "Use my password", cipher, result) { String(it.doFinal(bytes(data))) }
    }

    private fun clear() {
        store.edit().clear().apply()
        try {
            keys.deleteEntry(alias)
        } catch (_: Exception) {
        }
    }

    private fun ask(
        title: String,
        about: String,
        no: String,
        cipher: Cipher,
        result: MethodChannel.Result,
        then: (Cipher) -> String?,
    ) {
        val answer = object : BiometricPrompt.AuthenticationCallback() {
            override fun onAuthenticationSucceeded(r: BiometricPrompt.AuthenticationResult) {
                try {
                    result.success(then(r.cryptoObject!!.cipher!!))
                } catch (e: Exception) {
                    clear()
                    result.error("gone", e.javaClass.simpleName, null)
                }
            }

            // Also called for Cancel and the back button. A finger that is not recognised keeps the prompt open.
            override fun onAuthenticationError(code: Int, text: CharSequence) {
                val locked = code == BiometricPrompt.ERROR_LOCKOUT || code == BiometricPrompt.ERROR_LOCKOUT_PERMANENT
                result.error(if (locked) "locked" else "cancelled", null, null)
            }
        }
        BiometricPrompt(activity, ContextCompat.getMainExecutor(activity), answer).authenticate(
            BiometricPrompt.PromptInfo.Builder()
                .setTitle(title)
                .setDescription(about)
                .setNegativeButtonText(no)
                .setAllowedAuthenticators(BIOMETRIC_STRONG)
                .build(),
            BiometricPrompt.CryptoObject(cipher),
        )
    }

    private fun text(b: ByteArray) = Base64.encodeToString(b, Base64.NO_WRAP)

    private fun bytes(s: String) = Base64.decode(s, Base64.NO_WRAP)
}
