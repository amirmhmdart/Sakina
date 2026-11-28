package app.sakina.app

import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

/** The watch must give the same minute as the phone (test/prayer_times_test.dart: AlMosaly, Badrashin, 28 Nov 2026). */
class TimesTest {
    @Test fun egyptianMatchesThePhone() {
        val t = Store.compute(LocalDate.of(2026, 11, 28), 29.852, 31.277)
        val z = ZoneId.of("Africa/Cairo")
        fun hm(ms: Long) = Instant.ofEpochMilli(ms).atZone(z).let { "${it.hour}:${it.minute.toString().padStart(2, '0')}" }
        assertEquals(listOf("4:57", "11:43", "14:36", "16:55", "18:17"), t.map { hm(it.at) })
    }
}
