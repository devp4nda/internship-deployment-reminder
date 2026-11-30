package com.example.internship_deployment_reminder

import org.junit.Assert.*
import org.junit.Test

class BackupCryptoTest {
    private val password = "Fictional backup password 2026"
    private val plaintext = "{\"student\":\"Synthetic Intern\",\"reportedAt\":\"2026-10-18T00:00:00Z\"}"
        .toByteArray(Charsets.UTF_8)

    @Test fun portableRoundTripUsesFreshSaltAndNonce() {
        val first = BackupCrypto.encrypt(plaintext, password)
        val second = BackupCrypto.encrypt(plaintext, password)
        assertFalse(first.contentEquals(second))
        assertFalse(String(first, Charsets.ISO_8859_1).contains("Synthetic Intern"))
        assertArrayEquals(plaintext, BackupCrypto.decrypt(first, password))
        assertArrayEquals(plaintext, BackupCrypto.decrypt(second, password))
        assertEquals(plaintext.size + 54, first.size)
    }

    @Test fun wrongPasswordAndModifiedFileReleaseNoPlaintext() {
        val encrypted = BackupCrypto.encrypt(plaintext, password)
        rejects { BackupCrypto.decrypt(encrypted, "Incorrect backup password") }
        for (index in listOf(0, 9, 10, 26, encrypted.lastIndex)) {
            val changed = encrypted.copyOf()
            changed[index] = (changed[index].toInt() xor 1).toByte()
            rejects { BackupCrypto.decrypt(changed, password) }
        }
        rejects { BackupCrypto.decrypt(encrypted.copyOf(encrypted.size - 1), password) }
        rejects { BackupCrypto.decrypt(encrypted + byteArrayOf(1), password) }
    }

    @Test fun unicodePasswordsArePortableAndNotTrimmed() {
        val unicode = "  Sikolohiya 🔐 Password ñ  "
        val encrypted = BackupCrypto.encrypt(plaintext, unicode)
        assertArrayEquals(plaintext, BackupCrypto.decrypt(encrypted, unicode))
        rejects { BackupCrypto.decrypt(encrypted, unicode.trim()) }
    }

    @Test fun rejectsEmptyOversizedAndUnsupportedInput() {
        rejects { BackupCrypto.encrypt(plaintext, "short") }
        rejects { BackupCrypto.encrypt(byteArrayOf(), password) }
        rejects { BackupCrypto.encrypt(ByteArray(24 * 1024 * 1024 + 1), password) }
        rejects { BackupCrypto.decrypt(ByteArray(54), password) }
        rejects { BackupCrypto.decrypt(ByteArray(24 * 1024 * 1024 + 55), password) }
    }

    private fun rejects(action: () -> Unit) {
        try {
            action()
            fail("The invalid backup must be rejected.")
        } catch (_: java.security.GeneralSecurityException) {
            // Authentication failure is expected.
        } catch (_: IllegalArgumentException) {
            // Invalid format/password length is expected.
        }
    }
}
