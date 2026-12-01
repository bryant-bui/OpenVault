package io.openvault.app.ui.theme

import io.openvault.app.core.security.AppLanguage
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test

class StringsTest {

    @Test
    fun appStringsIsInterfaceAndBothLocalesLoadWithoutVerifyError() {
        assertTrue(AppStrings::class.java.isInterface)
        assertFalse(EnglishStrings.isVi)
        assertTrue(VietnameseStrings.isVi)
        assertSame(EnglishStrings, stringsFor(AppLanguage.ENGLISH))
        assertSame(VietnameseStrings, stringsFor(AppLanguage.VIETNAMESE))

        assertEquals("New Item", EnglishStrings.newItem)
        assertEquals("Mục Mới", VietnameseStrings.newItem)
        assertEquals("API Credential", EnglishStrings.categoryApiCredential)
        assertEquals("Số an sinh xã hội", VietnameseStrings.categorySsn)
        assertTrue(EnglishStrings.vaultPlusExportWarnMsg.isNotBlank())
        assertTrue(VietnameseStrings.vaultPlusExportWarnMsg.isNotBlank())
    }
}
