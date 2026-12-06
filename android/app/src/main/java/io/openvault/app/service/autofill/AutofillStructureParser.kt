package io.openvault.app.service.autofill

import android.app.assist.AssistStructure
import android.text.InputType
import android.view.View
import android.view.autofill.AutofillId
import io.openvault.app.core.crypto.DomainMatcher
import java.util.Locale

enum class DetectedFieldKind {
    NONE,
    USERNAME,
    PASSWORD,
    OTP,
}

data class ParsedAutofillRequest(
    val packageName: String?,
    val webDomain: String?,
    val usernameIds: List<AutofillId>,
    val passwordIds: List<AutofillId>,
    val otpIds: List<AutofillId>,
    val capturedUsername: String? = null,
    val capturedPassword: String? = null,
) {
    val allTargetIds: List<AutofillId>
        get() = (usernameIds + passwordIds + otpIds).distinct()

    val hasAnyTarget: Boolean
        get() = usernameIds.isNotEmpty() || passwordIds.isNotEmpty() || otpIds.isNotEmpty()
}

/**
 * Pure, testable field classifier + AssistStructure tree parser for Android AutofillService.
 */
object AutofillStructureParser {

    private data class CandidateField(
        val id: AutofillId,
        val isFocused: Boolean,
        val isWebInput: Boolean,
        val isIgnored: Boolean,
        val text: String?,
    )

    private val PASSWORD_TOKENS = listOf(
        "password", "passwd", "passcode", "pass_word", "user_pass",
        "txtpass", "edt_pass", "pwd", "matkhau", "mat khau", "mật khẩu",
    )
    private val USERNAME_TOKENS = listOf(
        "email", "e-mail", "mail", "username", "user_name", "user-name",
        "userid", "user_id", "uname", "login", "account", "identifier",
        "identity", "handle", "member", "phone", "mobile", "tel",
        "số điện thoại", "điện thoại", "sđt", "sdt",
        "tài khoản", "tai khoan", "taikhoan",
        "đăng nhập", "dang nhap", "dangnhap", "tên đăng nhập",
    )
    private val OTP_TOKENS = listOf(
        "otp", "totp", "2fa", "mfa", "one-time-code", "verification", "authcode", "xác thực",
    )
    private val IGNORE_TOKENS = listOf(
        "search", "query", "find", "tìm kiếm", "filter", "comment",
        "url_bar", "omnibox", "location_bar", "address_bar", "mozac_browser_toolbar",
    )
    private val URL_BAR_TOKENS = listOf(
        "url_bar", "omnibox", "location_bar", "address_bar", "mozac_browser_toolbar",
    )

    fun classifyFieldMetadata(
        autofillHints: List<String?>,
        htmlTag: String?,
        htmlType: String?,
        htmlAutocomplete: String?,
        htmlNameOrId: String?,
        idEntry: String?,
        hintText: String?,
        inputType: Int,
        isEditable: Boolean,
        contentDescription: String? = null,
    ): DetectedFieldKind {
        // Explicit W3C / Android autofill hints have top priority.
        // Platform Java arrays/lists can carry null or blank elements, so sanitize first.
        val lowerHints = autofillHints.mapNotNull { hint ->
            hint?.trim()?.takeIf { it.isNotEmpty() }?.lowercase(Locale.ROOT)
        }
        val lowerAc = htmlAutocomplete
            ?.trim()
            ?.takeIf { it.isNotEmpty() }
            ?.lowercase(Locale.ROOT)
            .orEmpty()
        val cleanHtmlType = htmlType?.trim()?.takeIf { it.isNotEmpty() }
        val cleanHtmlTag = htmlTag?.trim()?.takeIf { it.isNotEmpty() }

        val combinedText = listOfNotNull(
            htmlNameOrId?.trim()?.takeIf { it.isNotEmpty() },
            idEntry?.trim()?.takeIf { it.isNotEmpty() },
            hintText?.trim()?.takeIf { it.isNotEmpty() },
            contentDescription?.trim()?.takeIf { it.isNotEmpty() },
        )
            .joinToString(" ")
            .lowercase(Locale.ROOT)
        if (isBrowserUrlBar(idEntry, htmlNameOrId)) return DetectedFieldKind.NONE

        if (lowerHints.any { it.contains("otp") || it == "smsotpcode" || it == "2facode" } ||
            lowerAc.contains("one-time-code")
        ) {
            return DetectedFieldKind.OTP
        }

        if (lowerHints.any { it == View.AUTOFILL_HINT_PASSWORD || it == "newpassword" || it.contains("password") } ||
            lowerAc.contains("current-password") ||
            lowerAc.contains("new-password") ||
            cleanHtmlType.equals("password", ignoreCase = true)
        ) {
            return DetectedFieldKind.PASSWORD
        }

        if (lowerHints.any {
                it == View.AUTOFILL_HINT_USERNAME ||
                    it == View.AUTOFILL_HINT_EMAIL_ADDRESS ||
                    it.contains("username") ||
                    it.contains("email")
            } ||
            lowerAc.contains("username") ||
            lowerAc == "email" ||
            cleanHtmlType.equals("email", ignoreCase = true)
        ) {
            return DetectedFieldKind.USERNAME
        }

        // Check Android InputType password variations
        val inputClass = inputType and InputType.TYPE_MASK_CLASS
        val variation = inputType and InputType.TYPE_MASK_VARIATION
        if (inputClass == InputType.TYPE_CLASS_TEXT) {
            if (variation == InputType.TYPE_TEXT_VARIATION_PASSWORD ||
                variation == InputType.TYPE_TEXT_VARIATION_WEB_PASSWORD ||
                variation == InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD
            ) {
                return DetectedFieldKind.PASSWORD
            }
            if (variation == InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS ||
                variation == InputType.TYPE_TEXT_VARIATION_WEB_EMAIL_ADDRESS
            ) {
                return DetectedFieldKind.USERNAME
            }
        } else if (inputClass == InputType.TYPE_CLASS_NUMBER &&
            variation == InputType.TYPE_NUMBER_VARIATION_PASSWORD
        ) {
            return DetectedFieldKind.PASSWORD
        }

        val isWebInput = cleanHtmlTag.equals("input", ignoreCase = true) && !isNonFillableWebType(cleanHtmlType)
        if (!isEditable && !isWebInput) return DetectedFieldKind.NONE
        if (combinedText.isBlank()) return DetectedFieldKind.NONE
        if (IGNORE_TOKENS.any { combinedText.contains(it) }) return DetectedFieldKind.NONE

        if (OTP_TOKENS.any { combinedText.contains(it) }) return DetectedFieldKind.OTP
        if (PASSWORD_TOKENS.any { combinedText.contains(it) }) return DetectedFieldKind.PASSWORD
        if (USERNAME_TOKENS.any { combinedText.contains(it) }) return DetectedFieldKind.USERNAME

        return DetectedFieldKind.NONE
    }

    private fun isBrowserUrlBar(idEntry: String?, htmlNameOrId: String?): Boolean {
        val raw = listOfNotNull(idEntry, htmlNameOrId)
            .joinToString(" ")
            .lowercase(Locale.ROOT)
        if (raw.isBlank()) return false
        return URL_BAR_TOKENS.any { raw.contains(it) }
    }

    private fun isNonFillableWebType(htmlType: String?): Boolean {
        val lower = htmlType?.trim()?.lowercase(Locale.ROOT) ?: return false
        return lower in setOf("hidden", "submit", "button", "reset", "image", "checkbox", "radio", "file")
    }

    internal fun extractHtmlAttributes(pairs: List<Pair<String?, String?>?>?): Map<String, String> {
        if (pairs.isNullOrEmpty()) return emptyMap()
        val result = HashMap<String, String>(pairs.size)
        for (pair in pairs) {
            val rawKey = pair?.first?.trim()?.takeIf { it.isNotEmpty() } ?: continue
            val rawVal = pair.second?.trim()?.takeIf { it.isNotEmpty() } ?: continue
            result[rawKey.lowercase(Locale.ROOT)] = rawVal
        }
        return result
    }

    fun parse(
        structure: AssistStructure?,
        isManualRequest: Boolean = false,
    ): ParsedAutofillRequest {
        if (structure == null) {
            return ParsedAutofillRequest(
                packageName = null,
                webDomain = null,
                usernameIds = emptyList(),
                passwordIds = emptyList(),
                otpIds = emptyList(),
            )
        }

        val packageName = structure.activityComponent?.packageName?.takeIf { it.isNotBlank() }
        var webDomain: String? = null
        val usernameIds = mutableListOf<AutofillId>()
        val passwordIds = mutableListOf<AutofillId>()
        val otpIds = mutableListOf<AutofillId>()
        val candidates = mutableListOf<CandidateField>()
        var capturedUsername: String? = null
        var capturedPassword: String? = null

        fun walk(node: AssistStructure.ViewNode?, depth: Int, parentHint: String?) {
            if (node == null || depth > MAX_NODE_DEPTH) return

            val nodeWebDomain = node.webDomain?.trim()?.takeIf { it.isNotEmpty() }
            if (webDomain.isNullOrBlank() && nodeWebDomain != null) {
                webDomain = nodeWebDomain
            }

            val htmlInfo = node.htmlInfo
            val rawAttrs = htmlInfo?.attributes?.mapNotNull { attr ->
                attr?.let { it.first as String? to it.second as String? }
            }
            val attrs = extractHtmlAttributes(rawAttrs)
            val htmlTag = htmlInfo?.tag?.trim()?.takeIf { it.isNotEmpty() }
            val htmlType = attrs["type"]
            val htmlAc = attrs["autocomplete"]
            val htmlNameOrId = listOfNotNull(attrs["name"], attrs["id"], attrs["placeholder"], attrs["aria-label"])
                .joinToString(" ")
                .takeIf { it.isNotBlank() }

            val className = node.className?.trim().orEmpty()
            val isWebInput = htmlTag.equals("input", ignoreCase = true) && !isNonFillableWebType(htmlType)
            val isEditable = className.contains("EditText", ignoreCase = true) ||
                node.autofillType == View.AUTOFILL_TYPE_TEXT ||
                isWebInput

            val ownHint = node.hint?.trim()?.takeIf { it.isNotEmpty() }
            val effectiveHint = ownHint ?: if (isEditable) parentHint else null
            val contentDesc = node.contentDescription?.toString()?.trim()?.takeIf { it.isNotEmpty() }
            val idEntry = node.idEntry?.trim()?.takeIf { it.isNotEmpty() }

            val autofillText = runCatching {
                node.autofillValue?.takeIf { it.isText }?.textValue?.toString()
            }.getOrNull()
            val nodeText = runCatching { node.text?.toString() }.getOrNull()
            val currentText = autofillText ?: nodeText

            val isUrlBar = isBrowserUrlBar(idEntry, htmlNameOrId)
            if (isUrlBar && webDomain.isNullOrBlank()) {
                val parsedHost = DomainMatcher.parseHostname(currentText)
                if (parsedHost != null && parsedHost.contains('.')) {
                    webDomain = parsedHost
                }
            }

            val autofillId = node.autofillId
            if (autofillId != null) {
                val hints: List<String?> = node.autofillHints?.let { arr ->
                    List(arr.size) { index -> arr[index] as String? }
                }.orEmpty()

                val kind = classifyFieldMetadata(
                    autofillHints = hints,
                    htmlTag = htmlTag,
                    htmlType = htmlType,
                    htmlAutocomplete = htmlAc,
                    htmlNameOrId = htmlNameOrId,
                    idEntry = idEntry,
                    hintText = effectiveHint,
                    inputType = node.inputType,
                    isEditable = isEditable,
                    contentDescription = contentDesc,
                )

                if (isEditable && node.visibility == View.VISIBLE) {
                    val combinedLower = listOfNotNull(htmlNameOrId, idEntry, effectiveHint, contentDesc)
                        .joinToString(" ")
                        .lowercase(Locale.ROOT)
                    val ignored = isUrlBar ||
                        htmlType.equals("search", ignoreCase = true) ||
                        IGNORE_TOKENS.any { combinedLower.contains(it) }
                    candidates += CandidateField(
                        id = autofillId,
                        isFocused = node.isFocused,
                        isWebInput = isWebInput,
                        isIgnored = ignored,
                        text = currentText?.trim()?.takeIf { it.isNotEmpty() },
                    )
                }

                when (kind) {
                    DetectedFieldKind.USERNAME -> {
                        usernameIds += autofillId
                        if (capturedUsername.isNullOrBlank() && !currentText.isNullOrBlank()) {
                            capturedUsername = currentText.trim()
                        }
                    }
                    DetectedFieldKind.PASSWORD -> {
                        passwordIds += autofillId
                        if (capturedPassword.isNullOrBlank() && !currentText.isNullOrBlank()) {
                            capturedPassword = currentText
                        }
                    }
                    DetectedFieldKind.OTP -> {
                        otpIds += autofillId
                    }
                    DetectedFieldKind.NONE -> Unit
                }
            }

            val nextParentHint = if (!isEditable && !ownHint.isNullOrBlank()) ownHint else parentHint
            val childCount = node.childCount
            for (i in 0 until childCount) {
                walk(node.getChildAt(i), depth + 1, nextParentHint)
            }
        }

        val windowCount = structure.windowNodeCount
        for (i in 0 until windowCount) {
            structure.getWindowNodeAt(i)?.rootViewNode?.let { walk(it, 0, null) }
        }

        // Preceding-field pairing: if a screen has an obvious password input but the preceding
        // username/email/phone field lacked standard hints (common in Compose/Flutter/React Native),
        // pair the last non-ignored editable field before the first password field.
        if (passwordIds.isNotEmpty() && usernameIds.isEmpty()) {
            val firstPwId = passwordIds.first()
            val firstPwIdx = candidates.indexOfFirst { it.id == firstPwId }
            val preceding = if (firstPwIdx > 0) {
                candidates.subList(0, firstPwIdx).lastOrNull {
                    !it.isIgnored && it.id !in passwordIds && it.id !in otpIds
                }
            } else {
                null
            }
            if (preceding != null) {
                usernameIds += preceding.id
                if (capturedUsername.isNullOrBlank() && !preceding.text.isNullOrBlank()) {
                    capturedUsername = preceding.text
                }
            }
        }

        // Single-step login / manual autofill fallback when hints were completely omitted
        if (usernameIds.isEmpty() && passwordIds.isEmpty() && otpIds.isEmpty()) {
            val focusedCandidate = candidates.firstOrNull { !it.isIgnored && it.isFocused }
            val fallback = when {
                focusedCandidate != null && (focusedCandidate.isWebInput || isManualRequest) -> focusedCandidate
                isManualRequest -> candidates.firstOrNull { !it.isIgnored && it.isWebInput }
                    ?: candidates.firstOrNull { !it.isIgnored }
                else -> null
            }
            if (fallback != null) {
                usernameIds += fallback.id
                if (capturedUsername.isNullOrBlank() && !fallback.text.isNullOrBlank()) {
                    capturedUsername = fallback.text
                }
            }
        }

        return ParsedAutofillRequest(
            packageName = packageName,
            webDomain = webDomain,
            usernameIds = usernameIds.distinct(),
            passwordIds = passwordIds.distinct(),
            otpIds = otpIds.distinct(),
            capturedUsername = capturedUsername,
            capturedPassword = capturedPassword,
        )
    }

    private const val MAX_NODE_DEPTH = 128
}
