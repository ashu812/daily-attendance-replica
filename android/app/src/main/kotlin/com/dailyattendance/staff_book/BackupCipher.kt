package com.dailyattendance.staff_book

import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.PBEKeySpec
import javax.crypto.spec.SecretKeySpec

internal object BackupCipher {
    private val prefix = "DA-1".toByteArray(Charsets.US_ASCII)
    private const val saltSize = 16
    private const val ivSize = 12
    private const val iterations = 600_000
    private const val maxBytes = 64 * 1024 * 1024

    private fun cipher(mode: Int, password: String, salt: ByteArray, iv: ByteArray): Cipher {
        val spec = PBEKeySpec(password.toCharArray(), salt, iterations, 256)
        val key = try {
            SecretKeyFactory.getInstance("PBKDF2WithHmacSHA1").generateSecret(spec).encoded
        } finally {
            spec.clearPassword()
        }
        return try {
            Cipher.getInstance("AES/GCM/NoPadding").apply {
                init(mode, SecretKeySpec(key, "AES"), GCMParameterSpec(128, iv))
                updateAAD(prefix)
            }
        } finally {
            key.fill(0)
        }
    }

    fun encrypt(data: String, password: String): ByteArray {
        val random = SecureRandom()
        val salt = ByteArray(saltSize).also(random::nextBytes)
        val iv = ByteArray(ivSize).also(random::nextBytes)
        val bytes = data.toByteArray(Charsets.UTF_8)
        require(bytes.size < maxBytes - 128)
        return prefix + salt + iv + cipher(Cipher.ENCRYPT_MODE, password, salt, iv).doFinal(bytes)
    }

    fun decrypt(data: ByteArray, password: String): String {
        val saltEnd = prefix.size + saltSize
        val ivEnd = saltEnd + ivSize
        require(data.size > ivEnd + 16 && data.copyOfRange(0, prefix.size).contentEquals(prefix))
        return cipher(Cipher.DECRYPT_MODE, password, data.copyOfRange(prefix.size, saltEnd), data.copyOfRange(saltEnd, ivEnd))
            .doFinal(data, ivEnd, data.size - ivEnd).toString(Charsets.UTF_8)
    }

    fun read(input: InputStream): ByteArray {
        val buffer = ByteArray(16384)
        val output = ByteArrayOutputStream()
        while (true) {
            val size = input.read(buffer)
            if (size < 0) break
            require(output.size() <= maxBytes - size) { "Backup is too large." }
            output.write(buffer, 0, size)
        }
        return output.toByteArray()
    }
}
