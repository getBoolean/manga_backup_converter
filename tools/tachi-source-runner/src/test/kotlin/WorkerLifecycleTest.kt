package mangabackup.tachi

import mangabackup.tachi.extensions.Digests
import mangabackup.tachi.protocol.ArtifactBinding
import mangabackup.tachi.protocol.DetailsRequest
import mangabackup.tachi.protocol.DetailsResponse
import mangabackup.tachi.protocol.ErrorCode
import mangabackup.tachi.protocol.PackageLoadRequest
import mangabackup.tachi.protocol.PackageLoadResponse
import mangabackup.tachi.protocol.SearchHit
import mangabackup.tachi.protocol.SearchRequest
import mangabackup.tachi.protocol.SearchResponse
import mangabackup.tachi.protocol.SettingsPayload
import mangabackup.tachi.protocol.SourceIdentity
import mangabackup.tachi.protocol.Wire
import mangabackup.tachi.protocol.WorkerClient
import mangabackup.tachi.protocol.WorkerError
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import java.io.File
import java.util.concurrent.TimeUnit
import java.util.concurrent.TimeoutException

class WorkerLifecycleTest {
    @Test
    fun `a blocking source is cancelled cooperatively within the grace period`() {
        WorkerHarness().use { h ->
            val pkg = h.loadFixture("busy")
            val (id, future) = h.client.send("search", pkg.packageId, h.searchPayload(pkg, "slow"))
            Thread.sleep(300)
            val start = System.nanoTime()
            h.client.cancel(id)
            val reply = future.get(TEST_LIMITS.getValue("cancelGraceMs"), TimeUnit.MILLISECONDS)
            assertEquals(ErrorCode.CANCELLED, reply.err!!.code)
            assertTrue((System.nanoTime() - start) / 1_000_000 < TEST_LIMITS.getValue("cancelGraceMs"))
            // The package is usable afterwards.
            assertEquals("ok", h.hits(h.search(pkg, "ok"))[0].title)
        }
    }

    @Test
    fun `a busy loop does not settle after cancel, so a restart reloads every package and rehydrates refs`() {
        val javaHome = File(System.getProperty("tachi.javaHome"))
        val classpath = System.getProperty("tachi.workerClasspath")
        val args = TEST_LIMITS.flatMap { (k, v) -> listOf("--limit", "$k=$v") }
        val busyJar = File(TestSupport.fixtureJars, "fixture-busy.jar")
        val multiJar = File(TestSupport.fixtureJars, "fixture-multi.jar")
        fun loadAll(client: WorkerClient): Map<String, WorkerHarness.Loaded> =
            listOf("fixture.busy" to busyJar, "fixture.multi" to multiJar).associate { (pkg, jar) ->
                val binding = ArtifactBinding(Digests.sha256(jar), "jar", "1")
                val ok = client.callDecoded<PackageLoadResponse>(
                    "package.load",
                    pkg,
                    Wire.encode(PackageLoadRequest(artifact = binding, path = jar.absolutePath, settings = SettingsPayload(revision = "rev-0"))),
                )
                pkg to WorkerHarness.Loaded(pkg, binding, ok.sources, "rev-0")
            }
        val (first, process) = WorkerClient.subprocess(javaHome, classpath, args, generation = 1)
        val handshake = first.handshake()
        assertEquals(2, handshake.limits!!.poolSize)
        val loaded = loadAll(first)
        val multiLoaded = loaded.getValue("fixture.multi")
        val busyLoaded = loaded.getValue("fixture.busy")
        val helper = PayloadHelper()
        val hit = first.callDecoded<SearchResponse>("search", "fixture.multi", helper.search(multiLoaded, "q")).hits[0]

        val (busyId, busyReply) = first.send("search", "fixture.busy", helper.search(busyLoaded, "busy"))
        Thread.sleep(300)
        first.cancel(busyId)
        val settled = try {
            busyReply.get(TEST_LIMITS.getValue("cancelGraceMs"), TimeUnit.MILLISECONDS)
            true
        } catch (_: TimeoutException) {
            false
        }
        assertFalse(settled, "a non-cooperative busy loop cannot settle; the supervisor must restart the worker")
        val start = System.nanoTime()
        process.destroyForcibly().waitFor(10, TimeUnit.SECONDS)
        first.close()

        val (second, process2) = WorkerClient.subprocess(javaHome, classpath, args, generation = 2)
        try {
            second.handshake()
            loadAll(second)
            // KTD3: the confirmation is rehydrated from its durable reference, without the old handle.
            val details = second.callDecoded<DetailsResponse>("details", "fixture.multi", helper.detailsWithoutHandle(multiLoaded, hit))
            val restartMs = (System.nanoTime() - start) / 1_000_000
            assertEquals("One:q", details.metadata.title)
            System.err.println("[test] restart-and-rehydrate took $restartMs ms")
            second.call("shutdown")
            assertTrue(process2.waitFor(10, TimeUnit.SECONDS))
        } finally {
            second.close()
            process2.destroyForcibly()
        }
    }

    @Test
    fun `the worker refuses a JRE below the security floor`() {
        assertFalse(jreMeetsFloor(Runtime.Version.parse("21.0.12")))
        assertFalse(jreMeetsFloor(Runtime.Version.parse("17.0.20")))
        assertFalse(jreMeetsFloor(Runtime.Version.parse("21.0.13")), "21.0.13 without the .1 patch is below the floor")
        assertTrue(jreMeetsFloor(Runtime.Version.parse("21.0.13.1")))
        assertTrue(jreMeetsFloor(Runtime.Version.parse("21.0.14")))
        assertTrue(jreMeetsFloor(Runtime.Version.parse("25")))
        assertTrue(jreMeetsFloor(), "tests must run on the Corretto floor or later")
    }

    @Test
    fun `shutdown replies and ends the worker`() {
        val h = WorkerHarness()
        h.client.call("shutdown")
        assertTrue(h.client.awaitExit(5_000))
        val e = runCatching { h.client.call("handshake", timeoutMs = 2_000) }.exceptionOrNull()
        assertTrue(e != null)
        h.client.close()
    }

    @Suppress("unused")
    private val unused: WorkerError? = null
}

class PayloadHelper {
    private fun identity(l: WorkerHarness.Loaded, sourceId: String) = SourceIdentity(
        ecosystem = "tachi",
        packageId = l.packageId,
        sourceId = sourceId,
        artifact = l.artifact,
    )

    fun search(l: WorkerHarness.Loaded, query: String): ByteArray = Wire.encode(
        SearchRequest(
            source = identity(l, l.sources.first().sourceId),
            settingsRevision = l.revision,
            query = query,
        ),
    )

    fun detailsWithoutHandle(l: WorkerHarness.Loaded, hit: SearchHit): ByteArray = Wire.encode(
        DetailsRequest(
            source = hit.ref.source,
            settingsRevision = l.revision,
            ref = hit.ref,
        ),
    )
}
