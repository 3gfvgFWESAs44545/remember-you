package app.rememberyou.remember_you

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import org.json.JSONObject
import java.security.KeyStore
import java.security.NoSuchAlgorithmException
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.Mac
import javax.crypto.SecretKey
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.PBEKeySpec
import javax.crypto.spec.SecretKeySpec

internal object BackupCrypto {
    const val maxBytes = 32 * 1024 * 1024
    private const val format = "remember-you-personal-backup-1"
    private const val keyAlias = "remember-you-scheduled-backup"
    private val random = SecureRandom()

    fun encode(bytes: ByteArray) = Base64.encodeToString(bytes, Base64.NO_WRAP)
    fun decode(value: String) = Base64.decode(value, Base64.DEFAULT)

    private fun backupKey(password: String, salt: ByteArray): SecretKey {
        val spec = PBEKeySpec(password.toCharArray(), salt, 600000, 256)
        return try {
            SecretKeySpec(SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256").generateSecret(spec).encoded, "AES")
        } catch (_: NoSuchAlgorithmException) {
            // SHA-256 produces a full 256-bit key in a single PBKDF2 block.
            val mac = Mac.getInstance("HmacSHA256")
            mac.init(SecretKeySpec(password.toByteArray(Charsets.UTF_8), "HmacSHA256"))
            var block = mac.doFinal(salt + byteArrayOf(0, 0, 0, 1))
            val derived = block.copyOf()
            repeat(599999) {
                block = mac.doFinal(block)
                for (index in derived.indices) derived[index] = (derived[index].toInt() xor block[index].toInt()).toByte()
            }
            SecretKeySpec(derived, "AES")
        } finally {
            spec.clearPassword()
        }
    }

    private fun backupCipher(mode: Int, password: String, salt: ByteArray, nonce: ByteArray): Cipher {
        return Cipher.getInstance("AES/GCM/NoPadding").apply {
            init(mode, backupKey(password, salt), GCMParameterSpec(128, nonce))
            updateAAD(format.toByteArray(Charsets.UTF_8))
        }
    }

    fun encrypt(data: String, password: String): String {
        val salt = ByteArray(16).also(random::nextBytes)
        val nonce = ByteArray(12).also(random::nextBytes)
        val encrypted = backupCipher(Cipher.ENCRYPT_MODE, password, salt, nonce)
            .doFinal(data.toByteArray(Charsets.UTF_8))
        return JSONObject().put("format", format).put("salt", encode(salt))
            .put("nonce", encode(nonce)).put("data", encode(encrypted)).toString()
            .also { require(it.length <= maxBytes) }
    }

    fun decrypt(file: String, password: String): String {
        require(file.length <= maxBytes)
        val envelope = JSONObject(file)
        require(envelope.getString("format") == format)
        val salt = decode(envelope.getString("salt"))
        val nonce = decode(envelope.getString("nonce"))
        val data = decode(envelope.getString("data"))
        require(salt.size == 16 && nonce.size == 12 && data.size >= 16)
        return backupCipher(Cipher.DECRYPT_MODE, password, salt, nonce).doFinal(data).toString(Charsets.UTF_8)
    }

    @Synchronized
    private fun deviceKey(create: Boolean): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(keyAlias, null) as? SecretKey)?.let { return it }
        check(create) { "The backup key is unavailable" }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").run {
            init(KeyGenParameterSpec.Builder(keyAlias,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .build())
            generateKey()
        }
    }

    fun sealPassword(password: String): String {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply {
            init(Cipher.ENCRYPT_MODE, deviceKey(create = true))
        }
        return encode(cipher.iv) + "." + encode(cipher.doFinal(password.toByteArray(Charsets.UTF_8)))
    }

    fun unsealPassword(sealed: String): String {
        val parts = sealed.split('.', limit = 2)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply {
            init(Cipher.DECRYPT_MODE, deviceKey(create = false), GCMParameterSpec(128, decode(parts[0])))
        }
        return cipher.doFinal(decode(parts[1])).toString(Charsets.UTF_8)
    }
}
