package io.openvault.app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class VersionConfigTest {

    private fun findRepoVersionFile(): File {
        var dir: File? = File(".").canonicalFile
        while (dir != null) {
            val candidate = File(dir, "VERSION")
            if (candidate.isFile) return candidate
            dir = dir.parentFile
        }
        error("Could not locate repo-root VERSION file from ${File(".").canonicalPath}")
    }

    @Test
    fun buildConfigMatchesRepoVersionAndManualVersionCode() {
        val rawVersion = findRepoVersionFile().readText().trim()
        val numericParts = rawVersion.substringBefore("-").substringBefore("+").split(".")
        assertEquals(3, numericParts.size)

        val expectedVersionName = when {
            rawVersion.contains("-") -> rawVersion
            numericParts[0].toInt() == 0 -> "$rawVersion-alpha"
            else -> rawVersion
        }
        val expectedChannel = if (expectedVersionName.contains("-")) {
            expectedVersionName.substringAfter("-").uppercase()
        } else {
            "PRODUCTION"
        }

        assertEquals(expectedVersionName, BuildConfig.VERSION_NAME)
        assertEquals(expectedChannel, BuildConfig.RELEASE_CHANNEL)
        assertTrue(
            "Expected manual versionCode in 1..999999, got ${BuildConfig.VERSION_CODE}",
            BuildConfig.VERSION_CODE in 1..999_999,
        )
    }
}
