package io.openvault.app

import io.openvault.app.autofill.AutofillFieldKind
import io.openvault.app.autofill.NodeSignal
import io.openvault.app.autofill.SmartAutofillClassifier
import io.openvault.app.passkey.PasskeyOriginResolver
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.security.MessageDigest

class SmartAutofillClassifierTest {

    @Test
    fun classifiesBilingualLoginAndOtpAndCardSignals() {
        assertEquals(
            AutofillFieldKind.PASSWORD,
            SmartAutofillClassifier.classify(
                NodeSignal(hint = "Nhập Mật khẩu của bạn"),
            ),
        )
        assertEquals(
            AutofillFieldKind.NEW_PASSWORD,
            SmartAutofillClassifier.classify(
                NodeSignal(htmlAutocomplete = "new-password"),
            ),
        )
        assertEquals(
            AutofillFieldKind.OTP,
            SmartAutofillClassifier.classify(
                NodeSignal(hint = "Mã xác thực OTP 6 số"),
            ),
        )
        assertEquals(
            AutofillFieldKind.EMAIL,
            SmartAutofillClassifier.classify(
                NodeSignal(htmlType = "email", idEntry = "user_email"),
            ),
        )
        assertEquals(
            AutofillFieldKind.CARD_CVV,
            SmartAutofillClassifier.classify(
                NodeSignal(htmlAutocomplete = "cc-csc"),
            ),
        )
    }

    @Test
    fun detectsTyposquattingAndBrandInSubdomainAndSkipsExact() {
        val saved = listOf("github.com", "vietcombank.com.vn")

        // Exact & legitimate subdomain must pass safely
        assertNull(SmartAutofillClassifier.detectLookalikeDomain("github.com", saved))
        assertNull(SmartAutofillClassifier.detectLookalikeDomain("gist.github.com", saved))

        // Typosquatting (1-edit distance: glthub.com)
        assertEquals(
            "github.com",
            SmartAutofillClassifier.detectLookalikeDomain("glthub.com", saved),
        )

        // Brand-in-subdomain spoofing (github.com.evil.xyz)
        assertEquals(
            "github.com",
            SmartAutofillClassifier.detectLookalikeDomain("github.com.evil.xyz", saved),
        )

        // Punycode homograph
        assertEquals(
            "github.com",
            SmartAutofillClassifier.detectLookalikeDomain("xn--gthub-1sa.com", saved),
        )
    }

    @Test
    fun preservesSuppliedClientDataHashOverReconstructedJson() {
        val browserHash = ByteArray(32) { it.toByte() }
        val fallbackJson = """{"type":"webauthn.get"}""".toByteArray()
        assertArrayEquals(
            browserHash,
            PasskeyOriginResolver.selectClientDataDigestInput(browserHash, fallbackJson),
        )

        val expectedFallbackDigest = MessageDigest.getInstance("SHA-256").digest(fallbackJson)
        assertArrayEquals(
            expectedFallbackDigest,
            PasskeyOriginResolver.selectClientDataDigestInput(null, fallbackJson),
        )
    }
}
