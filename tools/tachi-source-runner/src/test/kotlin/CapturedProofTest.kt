package mangabackup.tachi

import mangabackup.tachi.host.replay.CaptureFormat
import mangabackup.tachi.host.replay.LoopbackTransport
import mangabackup.tachi.host.replay.ReplayLog
import mangabackup.tachi.host.replay.ReplayTransport
import mangabackup.tachi.protocol.ErrorCode
import mangabackup.tachi.protocol.Frame
import mangabackup.tachi.protocol.HostBrowserCookies
import mangabackup.tachi.protocol.HostBrowserLoadData
import mangabackup.tachi.protocol.HostBrowserMessage
import mangabackup.tachi.protocol.HostBrowserOpened
import mangabackup.tachi.protocol.HostBrowserPage
import mangabackup.tachi.protocol.HostBrowserSetMessageHandler
import mangabackup.tachi.protocol.SettingsPayload
import mangabackup.tachi.protocol.Wire
import mangabackup.tachi.protocol.WorkerError
import mockwebserver3.MockResponse
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.assertThrows
import java.io.File
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicBoolean

/**
 * U3 step 5: the qualification sources' original code runs against committed
 * captures only. Any uncaptured request gets a 599 and fails the test.
 */
class CapturedProofTest {
    data class Case(val q: TestSupport.Qualification, val sourceId: String, val query: String)

    private val cases = listOf(
        Case(TestSupport.MANGADEX, "2499283573021220255", "Onimai"),
        Case(TestSupport.WEEBCENTRAL, "2131019126180322627", "Onimai"),
        Case(TestSupport.MANGAFIRE, "6084907896154116083", "Onimai"),
    )

    private fun captureDir(q: TestSupport.Qualification) = File(TestSupport.fixtures, q.dir)

    private fun runFlow(h: WorkerHarness, c: Case, kind: String, settings: SettingsPayload = h.settings()): String {
        val input = if (kind == "jar") TestSupport.jar(c.q) else TestSupport.apk(c.q)
        val (binding, staged) = h.prepare(c.q.packageId, input, kind, c.q.version)
        val loaded = h.load(c.q.packageId, staged, binding, settings)
        val hits = h.hits(h.search(loaded, c.query, c.sourceId))
        assertTrue(hits.isNotEmpty(), "${c.q.dir} $kind: no hits")
        val hit = hits.firstOrNull { it.title.contains(c.query, ignoreCase = true) } ?: hits.first()
        val details = h.details(loaded, hit, sourceId = c.sourceId)
        val rehydrated = h.details(loaded, hit, useHandle = false, sourceId = c.sourceId)
        assertEquals(details, rehydrated, "durable-ref details differ from handle details")
        val chapters = details.chapters
        assertTrue(chapters.isNotEmpty(), "${c.q.dir} $kind: ${chapters.size} chapters")
        assertTrue(chapters.all { it.chapterId.isNotEmpty() })
        return "${hits.map { it.title }}|${details.metadata}|${chapters.map { listOf(it.chapterId, it.title, it.chapterNumber, it.dateUploaded, it.scanlators) }}"
    }

    @Test
    fun `MangaDex, WeebCentral and MangaFire run from captures on both artifact paths with equivalent results`() {
        for (c in cases) {
            val transport = ReplayTransport.start(listOf(captureDir(c.q)))
            WorkerHarness(transport).use { h ->
                val jar = runFlow(h, c, "jar")
                val apk = runFlow(h, c, "apk")
                assertEquals(jar, apk, "${c.q.dir}: JAR and converted APK disagree")
                assertEquals(emptyList<CaptureFormat.Key>(), transport.log.misses, "${c.q.dir} made uncaptured requests")
            }
            transport.close()
        }
    }

    /** MangaFire answers its first API call with the shape-selecting captcha, then serves the capture. */
    private fun challengeTransport(log: ReplayLog, served403: AtomicBoolean): LoopbackTransport {
        val captures = listOf(CaptureFormat.load(captureDir(TestSupport.MANGAFIRE)))
        return LoopbackTransport { method, url, _, body ->
            if (url.encodedPath == "/api/titles" && served403.compareAndSet(false, true)) {
                MockResponse.Builder().code(403).setHeader("content-type", "application/json").body("{\"error\":\"captcha_required\"}").build()
            } else {
                ReplayTransport.respond(captures, log, method, url, body)
            }
        }
    }

    private class SolvingPort(private val h: () -> WorkerHarness, private val failOpen: String? = null) : (Frame) -> ByteArray {
        val ops = CopyOnWriteArrayList<Frame>()
        private val channels = CopyOnWriteArrayList<String>()

        override fun invoke(f: Frame): ByteArray {
            ops += f
            val p = f.payload ?: Wire.EMPTY_BYTES
            return when (f.op) {
                "host.browser.open" -> {
                    failOpen?.let { throw WorkerError(it, "fake port: $it", "host.browser.open") }
                    Wire.encode(HostBrowserOpened(session = "s-mf"))
                }
                "host.browser.setMessageHandler" -> {
                    channels += Wire.decode<HostBrowserSetMessageHandler>(p).name
                    Wire.EMPTY_BYTES
                }
                "host.browser.loadData" -> {
                    val req = Wire.decode<HostBrowserLoadData>(p)
                    Thread {
                        Thread.sleep(100)
                        for (name in channels) {
                            h().client.event(
                                "host.browser.message",
                                Wire.encode(HostBrowserMessage(session = "s-mf", name = name, message = "true")),
                            )
                        }
                    }.start()
                    Wire.encode(HostBrowserPage(finalUrl = req.baseUrl))
                }
                "host.browser.getCookies" -> Wire.encode(HostBrowserCookies())
                else -> Wire.EMPTY_BYTES
            }
        }
    }

    private fun solveSettings(h: WorkerHarness) = h.settings(values = mapOf("solve_captcha" to true))

    @Test
    fun `MangaFire's challenge runs the real helper through the shim's addJavascriptInterface fallback and completes`() {
        val log = ReplayLog()
        val served = AtomicBoolean(false)
        lateinit var h: WorkerHarness
        val port = SolvingPort({ h })
        h = WorkerHarness(challengeTransport(log, served))
        h.use {
            h.client.reverseHandler = port
            runFlow(h, cases[2], "jar", solveSettings(h))
            assertTrue(served.get(), "the challenge did not fire")
            val ops = port.ops.map { it.op }
            assertTrue("host.browser.setMessageHandler" in ops, "no JavascriptInterface fallback: $ops")
            val load = Wire.decode<HostBrowserLoadData>(port.ops.first { it.op == "host.browser.loadData" }.payload!!)
            assertEquals("https://mangafire.to/@waf/solver", load.baseUrl)
            assertTrue(load.html.isNotEmpty(), "solver.html resource reached the browser")
            assertEquals(emptyList<CaptureFormat.Key>(), log.misses)
        }
    }

    @Test
    fun `a MangaFire challenge reports interaction-required or capability-unavailable against the fake port`() {
        for (code in listOf(ErrorCode.INTERACTION_REQUIRED, ErrorCode.CAPABILITY_UNAVAILABLE)) {
            lateinit var h: WorkerHarness
            val port = SolvingPort({ h }, failOpen = code)
            h = WorkerHarness(challengeTransport(ReplayLog(), AtomicBoolean(false)))
            h.use {
                h.client.reverseHandler = port
                val c = cases[2]
                val (binding, staged) = h.prepare(c.q.packageId, TestSupport.jar(c.q), "jar", c.q.version)
                val loaded = h.load(c.q.packageId, staged, binding, solveSettings(h))
                val e = assertThrows<WorkerError> { h.search(loaded, c.query, c.sourceId) }
                assertEquals(code, e.code, e.message)
            }
        }
    }
}
