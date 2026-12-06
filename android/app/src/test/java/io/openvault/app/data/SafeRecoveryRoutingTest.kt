package io.openvault.app.data

import io.openvault.app.core.network.ApiException
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

class SafeRecoveryRoutingTest {

    @Test
    fun routesDirectlyToPasscodeChangeWhenNotInRecoveryOrCooldown() = runTest {
        var recoverCalls = 0
        var passcodeCalls = 0

        val result = executeSafeRecoveryWithFallback(
            serverRecoveryRequired = false,
            serverLockedUntilMs = null,
            nowMs = { 1_000_000L },
            executeRecover = {
                recoverCalls++
                "recovered"
            },
            executePasscodeChange = {
                passcodeCalls++
                "changed"
            },
        )

        assertEquals("changed", result)
        assertEquals(0, recoverCalls)
        assertEquals(1, passcodeCalls)
    }

    @Test
    fun fallsBackToPasscodeChangeWhenRecoverReturns409() = runTest {
        var recoverCalls = 0
        var passcodeCalls = 0

        val result = executeSafeRecoveryWithFallback(
            serverRecoveryRequired = true,
            serverLockedUntilMs = null,
            nowMs = { 1_000_000L },
            executeRecover = {
                recoverCalls++
                throw ApiException(409, "Vault+ is not in recovery state. Use the passcode change endpoint instead.")
            },
            executePasscodeChange = {
                passcodeCalls++
                "changed"
            },
        )

        assertEquals("changed", result)
        assertEquals(1, recoverCalls)
        assertEquals(1, passcodeCalls)
    }

    @Test
    fun surfacesRemainingCooldownMinutesWhenCooldownBlocksBothRecover409AndPasscode429() = runTest {
        var recoverCalls = 0
        var passcodeCalls = 0

        try {
            executeSafeRecoveryWithFallback(
                serverRecoveryRequired = false,
                serverLockedUntilMs = 1_000_000L + 10 * 60_000L,
                nowMs = { 1_000_000L },
                executeRecover = {
                    recoverCalls++
                    throw ApiException(409, "Vault+ is not in recovery state. Use the passcode change endpoint instead.")
                },
                executePasscodeChange = {
                    passcodeCalls++
                    throw ApiException(429, "Too many failed PIN attempts. Cooldown active.")
                },
            )
            fail("Expected IllegalStateException for active cooldown")
        } catch (ex: IllegalStateException) {
            val msg = ex.message.orEmpty()
            assertTrue("Expected remaining minutes in cooldown message, got: $msg", msg.contains("10 phút"))
            assertFalse("Must not surface raw 409 message: $msg", msg.contains("not in recovery state"))
        }

        assertEquals(1, recoverCalls)
        assertEquals(1, passcodeCalls)
    }

    @Test
    fun fallsBackToRecoverOn423AndPreservesOriginal429WhenRecoverAlsoReturns409() = runTest {
        var recoverCalls = 0
        var passcodeCalls = 0

        val recovered = executeSafeRecoveryWithFallback(
            serverRecoveryRequired = false,
            serverLockedUntilMs = null,
            nowMs = { 1_000_000L },
            executeRecover = {
                recoverCalls++
                "recovered"
            },
            executePasscodeChange = {
                passcodeCalls++
                throw ApiException(423, "safe_recovery_required")
            },
        )
        assertEquals("recovered", recovered)
        assertEquals(1, recoverCalls)
        assertEquals(1, passcodeCalls)

        try {
            executeSafeRecoveryWithFallback(
                serverRecoveryRequired = false,
                serverLockedUntilMs = null,
                nowMs = { 1_000_000L },
                executeRecover = {
                    throw ApiException(409, "Vault+ is not in recovery state.")
                },
                executePasscodeChange = {
                    throw ApiException(429, "rate_limited")
                },
            )
            fail("Expected original 429 ApiException")
        } catch (ex: ApiException) {
            assertEquals(429, ex.statusCode)
            assertEquals("rate_limited", ex.message)
        }
    }
}
