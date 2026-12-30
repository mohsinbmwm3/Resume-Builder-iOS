package com.resumebuilder.app.ats

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import kotlin.test.Test

class KeywordsTest {
    @Test fun tokensKeepTechnicalWords() {
        val t = ATSAnalyzer.tokens("We use C++, C# and Node.js daily.")
        assertTrue(t.containsAll(listOf("C++", "C#", "Node.js", "daily")))
    }

    @Test fun normalizeFoldsEndings() {
        assertEquals(ATSAnalyzer.normalize("services"), ATSAnalyzer.normalize("service"))
    }

    @Test fun mostFrequentWordsComeFirstAndWeightsAreCapped() {
        val kw = ATSAnalyzer.extractKeywords("python python python python python python sql sql dashboards", 5)
        assertEquals("python", kw.first().first)
        assertEquals(5, kw.first().second)
        assertTrue(kw.map { it.first }.containsAll(listOf("sql", "dashboards")))
    }
}
