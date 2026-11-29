package io.openvault.app.core.network

import io.openvault.app.core.security.AppPreferences
import okhttp3.CertificatePinner
import java.net.URI

/**
 * Certificate pinning (audit M-AN-1).
 *
 * What is implemented:
 * - A [CertificatePinner] is applied to the API [okhttp3.OkHttpClient] whenever pins are
 *   configured for the current server host AND pinning is enabled in settings (default ON).
 * - Pins are SHA-256 SPKI pins (`sha256/<base64>`), one or more per host, and can be set
 *   in code via [DEFAULT_PINS] (for the maintainer's own deployment) or at runtime from
 *   Settings → Advanced (stored in [AppPreferences]).
 * - Pinning is per-host and opt-out-able: users on a self-hosted server can disable it
 *   (with a warning in Settings) instead of being locked out by a rotation they did not
 *   expect.
 *
 * HONEST LIMITATION — read before claiming this "pins the server":
 * - No real pin values are shipped in this codebase. The default server URL is a
 *   placeholder (`https://your-openvault-api.workers.dev`) and the Cloudflare chain
 *   behind a Workers custom domain is not stable enough to hardcode blindly from here.
 *   Until the maintainer fills [DEFAULT_PINS] (or the user pastes pins in Settings) with
 *   the leaf/intermediate SPKI pins of their real deployment — plus at least one backup
 *   pin — pinning is configured but NOT active for that host, and TLS falls back to the
 *   system trust store. The vault content is still E2EE, so a MITM with a compromised CA
 *   cannot read vault plaintext; it could observe tokens/hashes, as before.
 * - Do NOT invent pin values: a wrong pin bricks the app for that host until the user
 *   disables pinning. Generate pins with e.g.
 *   `openssl s_client -connect <host>:443 -servername <host> | openssl x509 -pubkey -noout |
 *   openssl pkey -pubin -outform der | openssl dgst -sha256 -binary | openssl enc -base64`.
 */
object CertificatePinning {

    /**
     * Built-in pins per host. EMPTY by design — fill with the real SPKI pins of your
     * deployment (leaf + intermediate + at least one backup pin) before relying on this.
     * Example shape (DO NOT use these values — they are placeholders):
     *   mapOf("vault.example.com" to listOf("sha256/AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="))
     */
    val DEFAULT_PINS: Map<String, List<String>> = emptyMap()

    /** Pins that apply to [host]: user-configured pins win over built-in defaults. */
    fun effectivePins(preferences: AppPreferences, host: String?): List<String> {
        if (host.isNullOrBlank()) return emptyList()
        val cleanHost = host.lowercase().trimEnd('.')
        val userPins = preferences.getCertificatePins()[cleanHost]
        if (!userPins.isNullOrEmpty()) return userPins
        return DEFAULT_PINS[cleanHost].orEmpty()
    }

    fun buildPinner(host: String, pins: List<String>): CertificatePinner? {
        if (pins.isEmpty()) return null
        val builder = CertificatePinner.Builder()
        for (pin in pins) {
            val clean = pin.trim()
            if (clean.startsWith("sha256/") && clean.length > "sha256/".length) {
                builder.add(host, clean)
            }
        }
        return runCatching { builder.build() }.getOrNull()
    }

    fun hostOf(serverUrl: String): String? =
        runCatching { URI(serverUrl.trim()).host?.lowercase()?.trimEnd('.') }.getOrNull()

    /** Cache key for the OkHttpClient: rebuild the client when host / pins / toggle change. */
    fun clientCacheKey(preferences: AppPreferences): String {
        val host = hostOf(preferences.getServerUrl())
        val pins = effectivePins(preferences, host).sorted().joinToString(",")
        return "${preferences.isCertificatePinningEnabled()}|$host|$pins"
    }
}
