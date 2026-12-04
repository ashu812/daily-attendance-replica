package com.dailyattendance.staff_book

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

internal class PilotSessionVault(context: Context) {
    private val preferences = context.getSharedPreferences("pilot_session", Context.MODE_PRIVATE)
    private val alias = "daily_attendance_pilot_session"
    private val transformation = "AES/GCM/NoPadding"

    private fun key(): SecretKey {
        val keys = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (keys.getKey(alias, null) as? SecretKey)?.let { return it }
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        generator.init(
            KeyGenParameterSpec.Builder(
                alias,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
            ).setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .build(),
        )
        return generator.generateKey()
    }

    fun read(): String? {
        val stored = preferences.getString("encrypted", null) ?: return null
        return try {
            val data = Base64.decode(stored, Base64.NO_WRAP)
            require(data.size > 12)
            val cipher = Cipher.getInstance(transformation)
            cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, data.copyOfRange(0, 12)))
            cipher.doFinal(data.copyOfRange(12, data.size)).decodeToString()
        } catch (_: Exception) {
            clear()
            null
        }
    }

    fun write(value: String) {
        val cipher = Cipher.getInstance(transformation)
        cipher.init(Cipher.ENCRYPT_MODE, key())
        check(cipher.iv.size == 12)
        val stored = cipher.iv + cipher.doFinal(value.encodeToByteArray())
        check(preferences.edit().putString("encrypted", Base64.encodeToString(stored, Base64.NO_WRAP)).commit())
    }

    fun clear() {
        check(preferences.edit().remove("encrypted").commit())
    }
}
