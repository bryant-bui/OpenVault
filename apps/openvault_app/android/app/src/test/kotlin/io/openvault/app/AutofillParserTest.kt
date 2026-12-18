package io.openvault.app

import io.openvault.app.autofill.AutofillFieldKind
import io.openvault.app.autofill.NodeSignal
import io.openvault.app.autofill.SmartAutofillClassifier
import org.junit.Assert.assertEquals
import org.junit.Test

class AutofillParserTest {

    @Test
    fun classifiesFromHtmlIdPlaceholderAndAriaLabel() {
        assertEquals(
            AutofillFieldKind.EMAIL,
            SmartAutofillClassifier.classify(
                NodeSignal(htmlTag = "input", htmlType = "text",
                    htmlId = "login-email"),
            ),
        )
        assertEquals(
            AutofillFieldKind.USERNAME,
            SmartAutofillClassifier.classify(
                NodeSignal(htmlTag = "input", htmlType = "text",
                    htmlPlaceholder = "Tên đăng nhập"),
            ),
        )
        assertEquals(
            AutofillFieldKind.PASSWORD,
            SmartAutofillClassifier.classify(
                NodeSignal(htmlTag = "input", htmlType = "text",
                    htmlAriaLabel = "Password"),
            ),
        )
        assertEquals(
            AutofillFieldKind.USERNAME,
            SmartAutofillClassifier.classify(
                NodeSignal(htmlTag = "input", htmlType = "text",
                    htmlId = "user_id"),
            ),
        )
        assertEquals(
            AutofillFieldKind.NONE,
            SmartAutofillClassifier.classify(
                NodeSignal(htmlTag = "input", htmlType = "text",
                    htmlPlaceholder = "Search products",
                    htmlAriaLabel = "Search"),
            ),
        )
    }
}
