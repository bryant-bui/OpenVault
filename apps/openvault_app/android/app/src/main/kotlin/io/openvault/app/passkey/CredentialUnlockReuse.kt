package io.openvault.app.passkey

import java.util.UUID

/**
 * One-time proof that the user just unlocked OpenVault inside the
 * same Credential Manager flow (AuthenticationAction -> entry tap).
 *
 * The unlock fingerprint already verified the user for this exact
 * sign-in, so tapping the passkey entry moments later must not ask
 * for a second scan. The grant is RAM-only, bound to one credential
 * entry, expires quickly, and is consumed on first use. If the flow
 * is interrupted or the grant expires, signing requires a fresh
 * fingerprint again. Never persisted, never logged.
 */
object CredentialUnlockReuse {
    private data class Grant(val entryId: String, val expiresAtMs: Long)

    private val grants = mutableMapOf<String, Grant>()

    @Synchronized
    fun issue(
        entryId: String,
        nowMs: Long = System.currentTimeMillis(),
        ttlMs: Long = 90_000,
    ): String {
        clearExpired(nowMs)
        val token = UUID.randomUUID().toString()
        grants[token] = Grant(
            PasskeyCrypto.normalizeCredentialId(entryId),
            nowMs + ttlMs,
        )
        return token
    }

    @Synchronized
    fun consume(
        token: String?,
        entryId: String,
        nowMs: Long = System.currentTimeMillis(),
    ): Boolean {
        if (token.isNullOrEmpty()) return false
        val grant = grants.remove(token) ?: return false
        return nowMs <= grant.expiresAtMs &&
            grant.entryId == PasskeyCrypto.normalizeCredentialId(entryId)
    }

    @Synchronized
    private fun clearExpired(nowMs: Long) {
        grants.entries.removeAll { it.value.expiresAtMs < nowMs }
    }
}
