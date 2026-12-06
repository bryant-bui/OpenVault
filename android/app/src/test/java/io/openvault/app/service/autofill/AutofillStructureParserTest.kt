package io.openvault.app.service.autofill

import android.text.InputType
import android.view.View
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class AutofillStructureParserTest {

    @Test
    fun detectsExplicitAutofillHints() {
        assertEquals(
            DetectedFieldKind.USERNAME,
            AutofillStructureParser.classifyFieldMetadata(
                autofillHints = listOf(View.AUTOFILL_HINT_EMAIL_ADDRESS),
                htmlTag = null,
                htmlType = null,
                htmlAutocomplete = null,
                htmlNameOrId = null,
                idEntry = null,
                hintText = null,
                inputType = InputType.TYPE_CLASS_TEXT,
                isEditable = true,
            ),
        )

        assertEquals(
            DetectedFieldKind.PASSWORD,
            AutofillStructureParser.classifyFieldMetadata(
                autofillHints = listOf(View.AUTOFILL_HINT_PASSWORD),
                htmlTag = null,
                htmlType = null,
                htmlAutocomplete = null,
                htmlNameOrId = null,
                idEntry = null,
                hintText = null,
                inputType = InputType.TYPE_CLASS_TEXT,
                isEditable = true,
            ),
        )

        assertEquals(
            DetectedFieldKind.OTP,
            AutofillStructureParser.classifyFieldMetadata(
                autofillHints = emptyList(),
                htmlTag = "input",
                htmlType = "text",
                htmlAutocomplete = "one-time-code",
                htmlNameOrId = "totp",
                idEntry = null,
                hintText = "6-digit code",
                inputType = InputType.TYPE_CLASS_NUMBER,
                isEditable = true,
            ),
        )
    }

    @Test
    fun ignoresSearchBarsAndDetectsVietnameseLoginFields() {
        assertEquals(
            DetectedFieldKind.NONE,
            AutofillStructureParser.classifyFieldMetadata(
                autofillHints = emptyList(),
                htmlTag = "input",
                htmlType = "text",
                htmlAutocomplete = null,
                htmlNameOrId = "search_user",
                idEntry = "search_bar",
                hintText = "Tìm kiếm tài khoản",
                inputType = InputType.TYPE_CLASS_TEXT,
                isEditable = true,
            ),
        )

        assertEquals(
            DetectedFieldKind.PASSWORD,
            AutofillStructureParser.classifyFieldMetadata(
                autofillHints = emptyList(),
                htmlTag = null,
                htmlType = null,
                htmlAutocomplete = null,
                htmlNameOrId = null,
                idEntry = "edt_pass",
                hintText = "Nhập mật khẩu",
                inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD,
                isEditable = true,
            ),
        )
    }

    @Test
    fun handlesNullAndBlankHintsAndMetadataSafely() {
        assertEquals(
            DetectedFieldKind.NONE,
            AutofillStructureParser.classifyFieldMetadata(
                autofillHints = listOf(null, "", "   "),
                htmlTag = null,
                htmlType = null,
                htmlAutocomplete = null,
                htmlNameOrId = null,
                idEntry = null,
                hintText = null,
                inputType = InputType.TYPE_CLASS_TEXT,
                isEditable = true,
                contentDescription = null,
            ),
        )

        assertEquals(
            DetectedFieldKind.PASSWORD,
            AutofillStructureParser.classifyFieldMetadata(
                autofillHints = listOf(null, "  ", View.AUTOFILL_HINT_PASSWORD),
                htmlTag = null,
                htmlType = null,
                htmlAutocomplete = null,
                htmlNameOrId = null,
                idEntry = null,
                hintText = null,
                inputType = InputType.TYPE_CLASS_TEXT,
                isEditable = true,
            ),
        )
    }

    @Test
    fun parseNullStructureReturnsEmptyRequest() {
        val parsed = AutofillStructureParser.parse(null)
        assertFalse(parsed.hasAnyTarget)
        assertTrue(parsed.usernameIds.isEmpty())
        assertTrue(parsed.passwordIds.isEmpty())
        assertTrue(parsed.otpIds.isEmpty())
    }

    @Test
    fun extractHtmlAttributesIgnoresNullPairsAndNullKeysOrValues() {
        assertTrue(AutofillStructureParser.extractHtmlAttributes(null).isEmpty())

        val extracted = AutofillStructureParser.extractHtmlAttributes(
            listOf(
                null,
                null to "value",
                "  " to "value",
                "Type" to null,
                "name" to "  ",
                "Autocomplete" to " current-password ",
                "TYPE" to "password",
            ),
        )
        assertEquals(
            mapOf(
                "autocomplete" to "current-password",
                "type" to "password",
            ),
            extracted,
        )
    }

    @Test
    fun detectsVietnamesePhoneAndIdentifierFieldsAndIgnoresBrowserUrlBars() {
        assertEquals(
            DetectedFieldKind.USERNAME,
            AutofillStructureParser.classifyFieldMetadata(
                autofillHints = emptyList(),
                htmlTag = null,
                htmlType = null,
                htmlAutocomplete = null,
                htmlNameOrId = "so_dien_thoai",
                idEntry = "edt_sdt",
                hintText = "Nhập số điện thoại",
                inputType = InputType.TYPE_CLASS_PHONE,
                isEditable = true,
            ),
        )

        assertEquals(
            DetectedFieldKind.NONE,
            AutofillStructureParser.classifyFieldMetadata(
                autofillHints = emptyList(),
                htmlTag = null,
                htmlType = null,
                htmlAutocomplete = null,
                htmlNameOrId = null,
                idEntry = "url_bar",
                hintText = "Search or type web address",
                inputType = InputType.TYPE_CLASS_TEXT,
                isEditable = true,
            ),
        )
    }
}
