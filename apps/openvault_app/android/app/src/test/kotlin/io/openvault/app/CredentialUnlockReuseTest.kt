package io.openvault.app

import io.openvault.app.passkey.CredentialUnlockReuse
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class CredentialUnlockReuseTest {
    @Test
    fun grantIsOneTimeAndEntryBound() {
        val token = CredentialUnlockReuse.issue("cred-1", nowMs = 1_000)
        assertFalse(
            CredentialUnlockReuse.consume(token, "cred-2", nowMs = 2_000),
        )
        // Wrong-entry attempt consumes the grant: no retry.
        assertFalse(
            CredentialUnlockReuse.consume(token, "cred-1", nowMs = 2_000),
        )
        val token2 = CredentialUnlockReuse.issue("cred-1", nowMs = 1_000)
        assertTrue(
            CredentialUnlockReuse.consume(token2, "cred-1", nowMs = 2_000),
        )
        assertFalse(
            CredentialUnlockReuse.consume(token2, "cred-1", nowMs = 2_000),
        )
    }

    @Test
    fun grantExpires() {
        val token = CredentialUnlockReuse.issue(
            "cred-1",
            nowMs = 1_000,
            ttlMs = 90_000,
        )
        assertFalse(
            CredentialUnlockReuse.consume(token, "cred-1", nowMs = 91_001),
        )
        assertFalse(CredentialUnlockReuse.consume(null, "cred-1"))
        assertFalse(CredentialUnlockReuse.consume("", "cred-1"))
    }
}
