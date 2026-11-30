package com.example.internship_deployment_reminder

import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.PBEKeySpec
import javax.crypto.spec.SecretKeySpec

/** Portable password encryption; no device key or private data is written to disk. */
internal object BackupCrypto {
    private val magic = "IDRBACKUP".toByteArray(Charsets.US_ASCII)
    private const val version: Byte = 1
    private const val saltSize = 16
    private const val nonceSize = 12
    private const val tagSize = 16
    private const val iterations = 600_000
    private const val maxPlaintext = 24 * 1024 * 1024
    private val headerSize = magic.size + 1 + saltSize + nonceSize

    private fun key(password: String, salt: ByteArray): SecretKeySpec {
        require(password.length in 10..1024) { "Invalid password length." }
        val chars = password.toCharArray()
        val spec = PBEKeySpec(chars, salt, iterations, 256)
        chars.fill('\u0000')
        try {
            val bytes = SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256")
                .generateSecret(spec).encoded
            try {
                return SecretKeySpec(bytes, "AES")
            } finally {
                bytes.fill(0)
            }
        } finally {
            spec.clearPassword()
        }
    }

    fun encrypt(plaintext: ByteArray, password: String): ByteArray {
        require(plaintext.isNotEmpty() && plaintext.size <= maxPlaintext)
        val random = SecureRandom()
        val salt = ByteArray(saltSize).also { random.nextBytes(it) }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        // Let the Android provider generate a fresh nonce on every encryption.
        cipher.init(Cipher.ENCRYPT_MODE, key(password, salt))
        val nonce = cipher.iv
        check(nonce.size == nonceSize)
        val header = magic + byteArrayOf(version) + salt + nonce
        cipher.updateAAD(header)
        return header + cipher.doFinal(plaintext)
    }

    fun decrypt(file: ByteArray, password: String): ByteArray {
        require(file.size in (headerSize + tagSize + 1)..(maxPlaintext + headerSize + tagSize))
        require(file.copyOfRange(0, magic.size).contentEquals(magic))
        require(file[magic.size] == version)
        val saltStart = magic.size + 1
        val salt = file.copyOfRange(saltStart, saltStart + saltSize)
        val nonce = file.copyOfRange(saltStart + saltSize, headerSize)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, key(password, salt), GCMParameterSpec(128, nonce))
        cipher.updateAAD(file.copyOfRange(0, headerSize))
        // GCM verifies authentication before returning any plaintext.
        return cipher.doFinal(file, headerSize, file.size - headerSize)
    }
}
