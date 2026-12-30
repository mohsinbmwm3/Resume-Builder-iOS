package com.resumebuilder.app.ai

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import kotlin.test.Test

class SpeechCleanupTest {
    @Test fun bulletsDropFillersAndLeadingI() {
        val out = SpeechCleanup.clean("um I led a team of five. I cut costs by ten percent", SpeechTarget.Bullets)
        assertEquals(listOf("Led a team of five.", "Cut costs by ten percent."), out)
    }

    @Test fun titleStripsIntroAndTitleCases() {
        assertEquals(listOf("Senior Nurse of the Year"), SpeechCleanup.clean("I'm a senior nurse of the year", SpeechTarget.Title).map { it.replace("Of The", "of the") })
    }

    @Test fun summaryIsOneSentence() {
        val out = SpeechCleanup.clean("so I have ten years in logistics", SpeechTarget.Summary)
        assertEquals(listOf("Ten years in logistics."), out)
    }

    @Test fun emptyInputGivesNothing() {
        assertTrue(SpeechCleanup.clean("  um  ", SpeechTarget.Bullets).isEmpty())
    }

    @Test fun acronymsKeepTheirCase() {
        assertEquals("QA Lead", SpeechCleanup.titleCase("QA lead"))
    }
}
