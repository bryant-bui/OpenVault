package io.openvault.app.passkey

import java.io.ByteArrayOutputStream
import java.math.BigInteger
import java.security.KeyFactory
import java.security.KeyPair
import java.security.KeyPairGenerator
import java.security.MessageDigest
import java.security.SecureRandom
import java.security.Signature
import java.security.interfaces.ECPrivateKey
import java.security.interfaces.ECPublicKey
import java.security.spec.ECGenParameterSpec
import java.security.spec.PKCS8EncodedKeySpec
import java.util.Base64

/**
 * WebAuthn/FIDO2 ES256 primitives for the Credential Manager
 * provider. Pure JVM (no Android APIs) so unit tests can verify
 * attestation/assertion bytes and signatures.
 *
 * Attestation format is "none" with a zero AAGUID: OpenVault is a
 * synced software authenticator and makes no attestation claim.
 * Flags always carry UP+UV (the provider activity requires an
 * explicit confirm + biometric/device-credential when available,
 * and the vault must be unlocked) plus BE+BS (credential is synced
 * through the encrypted vault).
 */
object PasskeyCrypto {

    private val b64UrlEncoder: Base64.Encoder =
        Base64.getUrlEncoder().withoutPadding()
    private val b64UrlDecoder: Base64.Decoder = Base64.getUrlDecoder()

    fun b64Url(bytes: ByteArray): String = b64UrlEncoder.encodeToString(bytes)

    /** Canonical base64url credential id: standard base64 from
     *  another client (`+`/`/`/padding) is the same bytes. */
    fun normalizeCredentialId(value: String): String =
        value.trim().replace('+', '-').replace('/', '_').trimEnd('=')

    fun b64UrlDecode(value: String): ByteArray {
        val clean = normalizeCredentialId(value)
        val padded = clean + "=".repeat((4 - clean.length % 4) % 4)
        return b64UrlDecoder.decode(padded)
    }

    fun sha256(bytes: ByteArray): ByteArray =
        MessageDigest.getInstance("SHA-256").digest(bytes)

    fun newCredentialId(): ByteArray =
        ByteArray(32).also { SecureRandom().nextBytes(it) }

    fun generateKeyPair(): KeyPair {
        val gen = KeyPairGenerator.getInstance("EC")
        gen.initialize(ECGenParameterSpec("secp256r1"), SecureRandom())
        return gen.genKeyPair()
    }

    /** Private key as base64url PKCS#8, the Bitwarden keyValue form. */
    fun privateKeyValue(keyPair: KeyPair): String =
        b64Url((keyPair.private as ECPrivateKey).encoded)

    fun loadPrivateKey(keyValue: String): ECPrivateKey {
        val spec = PKCS8EncodedKeySpec(b64UrlDecode(keyValue))
        return KeyFactory.getInstance("EC").generatePrivate(spec) as ECPrivateKey
    }

    /**
     * clientDataJSON in the exact key order browsers serialize
     * (type, challenge, origin, crossOrigin) so its SHA-256 matches
     * a browser-supplied clientDataHash for the same ceremony.
     * [challenge] is the base64url string from the request options,
     * reused verbatim.
     */
    fun clientDataJson(
        type: String,
        challenge: String,
        origin: String,
        androidPackageName: String? = null,
    ): ByteArray {
        // Native Android callers: Google Password Manager's
        // clientDataJSON carries androidPackageName after
        // crossOrigin; RPs that check it reject assertions without
        // it. Web origins pass null and keep the browser shape
        // byte-for-byte. Package names are validated before this
        // point, but escape anyway so a hostile value can never
        // break out of the JSON string.
        val packageField = if (androidPackageName.isNullOrEmpty()) {
            ""
        } else {
            ",\"androidPackageName\":\"" +
                escapeJsonString(androidPackageName) + "\""
        }
        val json = "{\"type\":\"$type\",\"challenge\":\"$challenge\"," +
            "\"origin\":\"$origin\",\"crossOrigin\":false" +
            packageField + "}"
        return json.toByteArray(Charsets.UTF_8)
    }

    private fun escapeJsonString(value: String): String =
        value.replace("\\", "\\\\").replace("\"", "\\\"")

    private fun fixed32(value: BigInteger): ByteArray {
        val raw = value.toByteArray()
        return when {
            raw.size == 32 -> raw
            raw.size > 32 -> raw.copyOfRange(raw.size - 32, raw.size)
            else -> ByteArray(32 - raw.size) + raw
        }
    }

    /** COSE_Key for ES256: {1:2, 3:-7, -1:1, -2:x, -3:y}. */
    fun cosePublicKey(publicKey: ECPublicKey): ByteArray {
        val out = ByteArrayOutputStream()
        out.write(0xa5) // map(5)
        out.write(0x01); out.write(0x02) // kty: EC2
        out.write(0x03); out.write(0x26) // alg: -7 (ES256)
        out.write(0x20); out.write(0x01) // crv: P-256 (key -1)
        out.write(0x21); writeCborBytes(out, fixed32(publicKey.w.affineX)) // -2: x
        out.write(0x22); writeCborBytes(out, fixed32(publicKey.w.affineY)) // -3: y
        return out.toByteArray()
    }

    private fun writeCborBytes(out: ByteArrayOutputStream, bytes: ByteArray) {
        when {
            bytes.size < 24 -> out.write(0x40 + bytes.size)
            bytes.size < 256 -> { out.write(0x58); out.write(bytes.size) }
            else -> {
                out.write(0x59)
                out.write(bytes.size shr 8); out.write(bytes.size and 0xff)
            }
        }
        out.write(bytes)
    }

    private fun writeCborText(out: ByteArrayOutputStream, text: String) {
        val bytes = text.toByteArray(Charsets.UTF_8)
        when {
            bytes.size < 24 -> out.write(0x60 + bytes.size)
            bytes.size < 256 -> { out.write(0x78); out.write(bytes.size) }
            else -> {
                out.write(0x79)
                out.write(bytes.size shr 8); out.write(bytes.size and 0xff)
            }
        }
        out.write(bytes)
    }

    /**
     * authenticatorData. Create: UP|UV|BE|BS|AT with attested
     * credential data (zero AAGUID). Get: UP|UV|BE|BS.
     */
    fun authenticatorData(
        rpId: String,
        signCount: Int,
        attestedCredentialId: ByteArray? = null,
        attestedPublicKey: ECPublicKey? = null,
    ): ByteArray {
        val out = ByteArrayOutputStream()
        out.write(sha256(rpId.toByteArray(Charsets.UTF_8)))
        val flags = if (attestedCredentialId != null) 0x5d else 0x1d
        out.write(flags)
        out.write(signCount shr 24); out.write(signCount shr 16)
        out.write(signCount shr 8); out.write(signCount)
        if (attestedCredentialId != null && attestedPublicKey != null) {
            out.write(ByteArray(16)) // AAGUID: none claimed
            out.write(attestedCredentialId.size shr 8)
            out.write(attestedCredentialId.size and 0xff)
            out.write(attestedCredentialId)
            out.write(cosePublicKey(attestedPublicKey))
        }
        return out.toByteArray()
    }

    /** CBOR attestationObject: {"fmt":"none","attStmt":{},"authData":...}. */
    fun attestationObject(authData: ByteArray): ByteArray {
        val out = ByteArrayOutputStream()
        out.write(0xa3) // map(3), keys in canonical CBOR order
        writeCborText(out, "fmt"); writeCborText(out, "none")
        writeCborText(out, "attStmt"); out.write(0xa0) // empty map
        writeCborText(out, "authData"); writeCborBytes(out, authData)
        return out.toByteArray()
    }

    fun signAssertion(
        privateKey: ECPrivateKey,
        authData: ByteArray,
        clientDataHash: ByteArray,
    ): ByteArray {
        val sig = Signature.getInstance("SHA256withECDSA")
        sig.initSign(privateKey)
        sig.update(authData)
        sig.update(clientDataHash)
        return sig.sign() // ASN.1 DER, as WebAuthn expects for ES256
    }
}
