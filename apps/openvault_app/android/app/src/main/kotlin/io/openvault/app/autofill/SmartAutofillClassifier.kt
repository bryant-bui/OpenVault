package io.openvault.app.autofill

import kotlin.math.abs
import kotlin.math.min

/**
 * Signal bundle extracted from a single `AssistStructure.ViewNode` (including WebView/Chrome
 * virtual DOM nodes). Kept framework-free so JVM unit tests exercise 100% of classifier rules.
 */
data class NodeSignal(
    val autofillHints: List<String> = emptyList(),
    val inputType: Int = 0,
    val htmlTag: String? = null,
    val htmlType: String? = null,
    val htmlName: String? = null,
    val htmlAutocomplete: String? = null,
    val idEntry: String? = null,
    val hint: String? = null,
    val text: String? = null,
    val contentDescription: String? = null,
    val isFocused: Boolean = false,
)

enum class AutofillFieldKind {
    USERNAME,
    EMAIL,
    PASSWORD,
    NEW_PASSWORD,
    OTP,
    CARD_NUMBER,
    CARD_EXP,
    CARD_CVV,
    NONE,
}

object SmartAutofillClassifier {
    private const val INPUT_TYPE_MASK_VARIATION = 0x0FF0
    private const val INPUT_TYPE_TEXT_VARIATION_PASSWORD = 0x0080
    private const val INPUT_TYPE_TEXT_VARIATION_VISIBLE_PASSWORD = 0x0090
    private const val INPUT_TYPE_TEXT_VARIATION_WEB_PASSWORD = 0x00E0
    private const val INPUT_TYPE_TEXT_VARIATION_EMAIL_ADDRESS = 0x0020
    private const val INPUT_TYPE_TEXT_VARIATION_WEB_EMAIL = 0x00D0
    private const val INPUT_TYPE_CLASS_NUMBER = 0x0002
    private const val INPUT_TYPE_NUMBER_VARIATION_PASSWORD = 0x0010

    private val otpTokens = listOf(
        "one-time-code",
        "otp",
        "totp",
        "2fa",
        "mfa",
        "verification",
        "passcode",
        "mã xác thực",
        "ma xac thuc",
        "mã otp",
        "ma otp",
    )

    private val newPasswordTokens = listOf(
        "new-password",
        "new_password",
        "newpassword",
        "confirm_password",
        "confirmpassword",
        "mật khẩu mới",
        "mat khau moi",
        "xác nhận mật khẩu",
    )

    private val passwordTokens = listOf(
        "current-password",
        "password",
        "passwd",
        "passphrase",
        "secret",
        "mật khẩu",
        "mat khau",
    )

    private val emailTokens = listOf(
        "emailaddress",
        "email",
        "e-mail",
        "thư điện tử",
    )

    private val usernameTokens = listOf(
        "username",
        "user_name",
        "userid",
        "login",
        "account",
        "tên đăng nhập",
        "ten dang nhap",
        "tài khoản",
        "tai khoan",
    )

    private val cardNumberTokens = listOf(
        "cc-number",
        "creditcardnumber",
        "cardnumber",
        "card_number",
        "số thẻ",
        "so the",
    )

    private val cardExpTokens = listOf(
        "cc-exp",
        "expiration",
        "expiry",
        "hết hạn",
        "het han",
    )

    private val cardCvvTokens = listOf(
        "cc-csc",
        "creditcardsecuritycode",
        "cvv",
        "cvc",
        "security_code",
    )

    fun classify(signal: NodeSignal): AutofillFieldKind {
        val hintsLower = signal.autofillHints.map { it.trim().lowercase() }
        val acLower = signal.htmlAutocomplete?.trim()?.lowercase() ?: ""
        val combinedTokens = buildList {
            addAll(hintsLower)
            if (acLower.isNotEmpty()) add(acLower)
            signal.htmlType?.trim()?.lowercase()?.let { if (it.isNotEmpty()) add(it) }
            signal.htmlName?.trim()?.lowercase()?.let { if (it.isNotEmpty()) add(it) }
            signal.idEntry?.trim()?.lowercase()?.let { if (it.isNotEmpty()) add(it) }
            signal.hint?.trim()?.lowercase()?.let { if (it.isNotEmpty()) add(it) }
            signal.contentDescription?.trim()?.lowercase()?.let { if (it.isNotEmpty()) add(it) }
        }
        val haystack = combinedTokens.joinToString(" ")

        // 1. High-precision OTP / Payment Card signals first
        if (containsAny(haystack, otpTokens)) return AutofillFieldKind.OTP
        if (containsAny(haystack, cardCvvTokens)) return AutofillFieldKind.CARD_CVV
        if (containsAny(haystack, cardExpTokens)) return AutofillFieldKind.CARD_EXP
        if (containsAny(haystack, cardNumberTokens)) return AutofillFieldKind.CARD_NUMBER

        // 2. New Password vs Current Password (including Android InputType variations)
        if (containsAny(haystack, newPasswordTokens)) return AutofillFieldKind.NEW_PASSWORD
        if (isPasswordInputType(signal.inputType) || signal.htmlType.equals("password", ignoreCase = true) || containsAny(haystack, passwordTokens)) {
            return AutofillFieldKind.PASSWORD
        }

        // 3. Email vs Username
        if (isEmailInputType(signal.inputType) || signal.htmlType.equals("email", ignoreCase = true) || containsAny(haystack, emailTokens)) {
            return AutofillFieldKind.EMAIL
        }
        if (containsAny(haystack, usernameTokens)) {
            return AutofillFieldKind.USERNAME
        }
        return AutofillFieldKind.NONE
    }

    private fun containsAny(haystack: String, needles: List<String>): Boolean {
        if (haystack.isEmpty()) return false
        return needles.any { haystack.contains(it) }
    }

    private fun isPasswordInputType(inputType: Int): Boolean {
        val variation = inputType and INPUT_TYPE_MASK_VARIATION
        if (variation == INPUT_TYPE_TEXT_VARIATION_PASSWORD ||
            variation == INPUT_TYPE_TEXT_VARIATION_VISIBLE_PASSWORD ||
            variation == INPUT_TYPE_TEXT_VARIATION_WEB_PASSWORD
        ) {
            return true
        }
        val isNumClass = (inputType and 0x0F) == INPUT_TYPE_CLASS_NUMBER
        return isNumClass && variation == INPUT_TYPE_NUMBER_VARIATION_PASSWORD
    }

    private fun isEmailInputType(inputType: Int): Boolean {
        val variation = inputType and INPUT_TYPE_MASK_VARIATION
        return variation == INPUT_TYPE_TEXT_VARIATION_EMAIL_ADDRESS ||
            variation == INPUT_TYPE_TEXT_VARIATION_WEB_EMAIL
    }

    /**
     * Detects typosquatting, homograph `xn--` punycode spoofing, and brand-in-subdomain spoofing.
     * Returns the matched legitimate saved domain when suspicious, or null when safe/exact match.
     */
    fun detectLookalikeDomain(currentHostRaw: String, savedDomains: List<String>): String? {
        val current = normalizeHost(currentHostRaw)
        if (current.isEmpty()) return null

        val normalizedSaved = savedDomains.map(::normalizeHost).filter { it.isNotEmpty() }.distinct()
        if (normalizedSaved.any { current == it || current.endsWith(".$it") }) {
            return null
        }

        if (current.startsWith("xn--")) {
            return normalizedSaved.firstOrNull() ?: "punycode-domain"
        }

        for (saved in normalizedSaved) {
            // Brand-in-subdomain spoofing: e.g. github.com.evil.xyz or paypal-login.attacker.com
            if (current.startsWith("$saved.")) {
                return saved
            }
            val savedBrand = saved.substringBefore('.')
            val curRegistrable = current.split('.').takeLast(2).joinToString(".")
            if (savedBrand.length >= 4 && curRegistrable != saved) {
                if (current.startsWith("$savedBrand.") || current.contains("-$savedBrand.")) {
                    return saved
                }
            }
            // Edit distance <= 1 on host string
            if (abs(current.length - saved.length) <= 1 && levenshtein(current, saved) == 1) {
                return saved
            }
        }
        return null
    }

    private fun normalizeHost(raw: String): String {
        return raw.trim().lowercase()
            .removePrefix("https://")
            .removePrefix("http://")
            .substringBefore('/')
            .substringBefore(':')
            .removePrefix("www.")
    }

    internal fun levenshtein(a: String, b: String): Int {
        if (a == b) return 0
        if (a.isEmpty()) return b.length
        if (b.isEmpty()) return a.length
        var prev = IntArray(b.length + 1) { it }
        var cur = IntArray(b.length + 1)
        for (i in 1..a.length) {
            cur[0] = i
            for (j in 1..b.length) {
                val cost = if (a[i - 1] == b[j - 1]) 0 else 1
                cur[j] = min(min(cur[j - 1] + 1, prev[j] + 1), prev[j - 1] + cost)
            }
            val tmp = prev
            prev = cur
            cur = tmp
        }
        return prev[b.length]
    }
}
