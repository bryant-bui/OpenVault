package io.openvault.app.core.network

import io.openvault.app.core.security.AppPreferences
import okhttp3.CertificatePinner
import java.net.URI
import java.util.Base64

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
 * - Rotation needs TWO pins per host (current + backup): the Settings dialog warns
 *   when a host has only one pin. See `android/docs/certificate-pinning.md` for the
 *   openssl commands to obtain real pins and the rotation procedure.
 *
 * HONEST LIMITATION — read before claiming this "pins the server":
 * - No real pin values are shipped in this codebase. The default server URL is a
 *   placeholder (`https://your-openvault-api.workers.dev`) and OpenVault is
 *   SELF-HOSTED: the server URL is typed in by the user, so there is no fixed
 *   production domain to hardcode a pin for. Until the maintainer fills
 *   [DEFAULT_PINS] (or the user pastes pins in Settings) with the leaf/intermediate
 *   SPKI pins of their real deployment — plus at least one backup pin — pinning
 *   is configured but NOT active for that host, and TLS falls back to the
 *   system trust store. The vault content is still E2EE, so a MITM with a
 *   compromised CA cannot read vault plaintext; it could observe tokens/hashes,
 *   as before.
 * - Do NOT invent pin values: a wrong pin bricks the app for that host until the user
 *   disables pinning. Generate pins with [opensslPinCommand] / the doc above.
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
        val cleanHost = host.trim().lowercase().trimEnd('.')
        val userPins = preferences.getCertificatePins()[cleanHost]
        if (!userPins.isNullOrEmpty()) return userPins
        return DEFAULT_PINS[cleanHost].orEmpty()
    }

    /** Merged pin map across all configured hosts: user-configured pins override defaults per host. */
    fun effectivePinsByHost(preferences: AppPreferences): Map<String, List<String>> {
        val merged = linkedMapOf<String, List<String>>()
        for ((rawHost, pins) in DEFAULT_PINS) {
            val cleanHost = rawHost.trim().lowercase().trimEnd('.')
            if (cleanHost.isNotBlank() && pins.isNotEmpty()) {
                merged[cleanHost] = pins
            }
        }
        for ((rawHost, pins) in preferences.getCertificatePins()) {
            val cleanHost = rawHost.trim().lowercase().trimEnd('.')
            if (cleanHost.isNotBlank() && pins.isNotEmpty()) {
                merged[cleanHost] = pins
            }
        }
        return merged
    }

    fun buildPinner(host: String, pins: List<String>): CertificatePinner? {
        val valid = pins.map { it.trim() }.filter { validatePin(it) }.distinct()
        if (valid.isEmpty()) return null
        val builder = CertificatePinner.Builder()
        for (pin in valid) {
            builder.add(host, pin)
        }
        return runCatching { builder.build() }.getOrNull()
    }

    /**
     * Builds an OkHttp [CertificatePinner] covering every configured host so
     * pinning also enforces pins during initial login/prelogin when a server URL
     * is supplied before it is persisted. Returns `null` when no valid pin exists.
     */
    fun buildMultiHostPinner(pinsByHost: Map<String, List<String>>): CertificatePinner? {
        val builder = CertificatePinner.Builder()
        var added = 0
        for ((rawHost, pins) in pinsByHost) {
            val cleanHost = rawHost.trim().lowercase().trimEnd('.')
            if (cleanHost.isBlank()) continue
            val valid = pins.map { it.trim() }.filter { validatePin(it) }.distinct()
            for (pin in valid) {
                builder.add(cleanHost, pin)
                added++
            }
        }
        if (added == 0) return null
        return runCatching { builder.build() }.getOrNull()
    }

    fun hostOf(serverUrl: String): String? =
        runCatching { URI(serverUrl.trim()).host?.lowercase()?.trimEnd('.') }.getOrNull()

    /** Cache key for the OkHttpClient: rebuild the client when any host's pins or toggle change. */
    fun clientCacheKey(preferences: AppPreferences): String {
        val serialized = effectivePinsByHost(preferences).entries
            .sortedBy { it.key }
            .joinToString(";") { (host, pins) ->
                "$host=${pins.map { it.trim() }.sorted().joinToString(",")}"
            }
        return "${preferences.isCertificatePinningEnabled()}|$serialized"
    }

    /**
     * Full SPKI pin validation: `sha256/` prefix + 44-char base64 that decodes
     * to exactly 32 bytes (a SHA-256 digest). The old prefix-only check would
     * have stored (and then enforced) garbage pins.
     */
    fun validatePin(pin: String): Boolean {
        val clean = pin.trim()
        if (!clean.startsWith("sha256/")) return false
        val b64 = clean.removePrefix("sha256/")
        if (b64.length != 44) return false
        val bytes = runCatching { Base64.getDecoder().decode(b64) }.getOrNull() ?: return false
        return bytes.size == 32
    }

    /** True when a host has fewer than 2 pins — rotation without a backup pin is unsafe. */
    fun needsBackupPin(pins: List<String>): Boolean = pins.size < 2

    /**
     * Parses the Settings pin-config text: one host per line,
     * `host sha256/<base64>, sha256/<base64>`. Blank lines and `#` comments are
     * skipped; duplicate pins are de-duplicated. Throws [IllegalArgumentException]
     * with a human-readable message on the first bad line (shown in the dialog).
     * Pure function — covered by unit tests.
     */
    fun parsePinConfigText(text: String): Map<String, List<String>> {
        val out = mutableMapOf<String, MutableList<String>>()
        for (rawLine in text.lines()) {
            val line = rawLine.trim()
            if (line.isEmpty() || line.startsWith("#")) continue
            val parts = line.split(Regex("\\s+"), limit = 2)
            require(parts.size == 2) { "Dòng không hợp lệ: $line" }
            val host = parts[0].trim().lowercase().trimEnd('.')
            require(host.isNotBlank()) { "Thiếu host: $line" }
            val pins = parts[1].split(",").map { it.trim() }.filter { it.isNotEmpty() }
            require(pins.isNotEmpty() && pins.all { validatePin(it) }) {
                "Pin phải có dạng sha256/<base64 44 ký tự> (SHA-256 SPKI). Dòng: $line"
            }
            out.getOrPut(host) { mutableListOf() }.addAll(pins)
        }
        return out.mapValues { it.value.distinct() }
    }

    /**
     * Shell command that prints the leaf SPKI pin for [host]. For the
     * intermediate pin, re-run with `-showcerts` and hash the second
     * certificate's public key instead of the first. A backup pin comes from
     * the standby certificate/key the server operator keeps for rotation.
     */
    fun opensslPinCommand(host: String): String =
        "echo | openssl s_client -connect $host:443 -servername $host 2>/dev/null " +
            "| openssl x509 -pubkey -noout " +
            "| openssl pkey -pubin -outform der " +
            "| openssl dgst -sha256 -binary | openssl enc -base64"
}
