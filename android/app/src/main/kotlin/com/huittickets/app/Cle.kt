package com.huittickets.app

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import java.math.BigInteger
import java.security.KeyPairGenerator
import java.security.KeyStore
import java.security.PrivateKey
import java.security.Signature
import java.security.interfaces.ECPublicKey
import java.security.spec.ECGenParameterSpec

/** La clé de ce téléphone. Elle naît dans le coffre d'Android et n'en sort jamais. */
object Cle {
    private const val NOM = "cle-billets"

    @Synchronized
    private fun coffre(): KeyStore {
        val c = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        if (!c.containsAlias(NOM)) {
            KeyPairGenerator.getInstance(KeyProperties.KEY_ALGORITHM_EC, "AndroidKeyStore").run {
                initialize(
                    KeyGenParameterSpec.Builder(NOM, KeyProperties.PURPOSE_SIGN)
                        .setAlgorithmParameterSpec(ECGenParameterSpec("secp256r1"))
                        .setDigests(KeyProperties.DIGEST_SHA256)
                        .build()
                )
                generateKeyPair()
            }
        }
        return c
    }

    /** Point non compressé : 4, puis x et y sur 32 octets. */
    fun publique(): String {
        val p = (coffre().getCertificate(NOM).publicKey as ECPublicKey).w
        val point = byteArrayOf(4) + sur32(p.affineX) + sur32(p.affineY)
        return Base64.encodeToString(
            point, Base64.URL_SAFE or Base64.NO_PADDING or Base64.NO_WRAP
        )
    }

    /** r et s, sur 32 octets chacun. */
    fun signer(message: String): ByteArray {
        val der = Signature.getInstance("SHA256withECDSA").run {
            initSign(coffre().getKey(NOM, null) as PrivateKey)
            update(message.toByteArray())
            sign()
        }
        // Android rend 30 .. 02 <long> r 02 <long> s.
        val r = der.copyOfRange(4, 4 + der[3])
        val s = der.copyOfRange(6 + der[3], der.size)
        return sur32(BigInteger(1, r)) + sur32(BigInteger(1, s))
    }

    private fun sur32(n: BigInteger): ByteArray {
        val o = n.toByteArray().dropWhile { it == 0.toByte() }.toByteArray()
        return ByteArray(32 - o.size) + o
    }
}
