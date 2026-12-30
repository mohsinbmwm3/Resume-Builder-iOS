package com.resumebuilder.app.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import kotlin.test.Test

class ContactValidationTest {
    @Test fun emails() {
        assertTrue(ContactValidation.isValidEmail("name@example.com"))
        assertTrue(ContactValidation.isValidEmail("first.last+tag@sub.example.co"))
        assertFalse(ContactValidation.isValidEmail("name@example"))
        assertFalse(ContactValidation.isValidEmail("name example.com"))
        assertNull(ContactValidation.emailError(""))
        assertEquals("namea@b.co", ContactValidation.sanitizeEmail("name a@b.co".replace("e a", "ea")))
    }

    @Test fun phones() {
        assertEquals("+1 (555) 123-4567", ContactValidation.sanitizePhone("+1 (555) 123-4567abc"))
        assertEquals("12", ContactValidation.sanitizePhone("1+2"))
        assertTrue(ContactValidation.isValidPhone("555 123 4567"))
        assertFalse(ContactValidation.isValidPhone("12345"))
        assertEquals("Phone numbers need at least 7 digits.", ContactValidation.phoneError("12345"))
    }

    @Test fun urls() {
        assertEquals("https://example.com", ContactValidation.normalizedUrl("example.com"))
        assertEquals("http://example.com/a", ContactValidation.normalizedUrl("http://example.com/a"))
        assertNull(ContactValidation.normalizedUrl("not a url"))
        assertNull(ContactValidation.normalizedUrl("ftp://example.com"))
        assertNull(ContactValidation.normalizedUrl("localhost"))
        assertNull(ContactValidation.urlError("https://github.com/"))
    }
}
