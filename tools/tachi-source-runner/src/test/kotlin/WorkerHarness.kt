package mangabackup.tachi

import mangabackup.tachi.extensions.Digests
import mangabackup.tachi.host.HostTransport
import mangabackup.tachi.host.SizingReport
import mangabackup.tachi.host.replay.ExchangeHandler
import mangabackup.tachi.host.replay.LoopbackTransport
import mangabackup.tachi.protocol.ArtifactBinding
import mangabackup.tachi.protocol.ArtifactPrepareRequest
import mangabackup.tachi.protocol.ArtifactPrepareResponse
import mangabackup.tachi.protocol.DetailsRequest
import mangabackup.tachi.protocol.DetailsResponse
import mangabackup.tachi.protocol.HandshakeResponse
import mangabackup.tachi.protocol.LoadedSource
import mangabackup.tachi.protocol.PackageLoadRequest
import mangabackup.tachi.protocol.PackageLoadResponse
import mangabackup.tachi.protocol.SearchHit
import mangabackup.tachi.protocol.SearchRequest
import mangabackup.tachi.protocol.SearchResponse
import mangabackup.tachi.protocol.SettingValue
import mangabackup.tachi.protocol.SettingsPayload
import mangabackup.tachi.protocol.SourceIdentity
import mangabackup.tachi.protocol.SourceSettingsScope
import mangabackup.tachi.protocol.StringList
import mangabackup.tachi.protocol.Wire
import mangabackup.tachi.protocol.WorkerClient
import mangabackup.tachi.protocol.WorkerOptions
import mockwebserver3.MockResponse
import java.io.File

/** Small, explicit limits for contract tests (KTD25: tests use override values). */
val TEST_LIMITS = mapOf(
    "poolSize" to 2L,
    "operationDeadlineMs" to 30_000L,
    "cancelGraceMs" to 2_000L,
    "interactionTimeoutMs" to 10_000L,
    "shutdownGraceMs" to 2_000L,
)

/** An in-process worker plus helpers that speak the protocol the way the supervisor does. */
class WorkerHarness(
    transport: HostTransport = HostTransport.LIVE,
    limits: Map<String, Long> = TEST_LIMITS,
    browser: Boolean = true,
    val stateRoot: File = TestSupport.tempDir("worker"),
    /** Platform hooks; a test platform supplies operation deadlines (the desktop has none of its own). */
    platform: mangabackup.tachi.protocol.WorkerPlatform = mangabackup.tachi.protocol.DesktopPlatform,
) : AutoCloseable {
    val options = options(transport, limits, browser, stateRoot, platform)
    val client: WorkerClient
    private val thread: Thread
    val handshake: HandshakeResponse

    init {
        val (c, t) = WorkerClient.inProcess(options)
        client = c
        thread = t
        handshake = client.handshake()
    }

    data class Loaded(val packageId: String, val artifact: ArtifactBinding, val sources: List<LoadedSource>, val revision: String)

    /** A [SettingsPayload]; [sources] maps a source ID to its own (values, secrets) overrides. */
    fun settings(
        values: Map<String, Any> = emptyMap(),
        secrets: Map<String, String> = emptyMap(),
        revision: String = "rev-1",
        sources: Map<String, Pair<Map<String, Any>, Map<String, String>>> = emptyMap(),
    ): SettingsPayload = SettingsPayload(
        values = settingValues(values),
        secrets = secrets,
        revision = revision,
        sources = sources.mapValues { (_, scope) ->
            SourceSettingsScope(
                values = settingValues(scope.first),
                secrets = scope.second,
            )
        },
    )

    private fun settingValues(values: Map<String, Any>): Map<String, SettingValue> = values.mapValues { (_, v) ->
        when (v) {
            is String -> SettingValue(stringVal = v)
            is Boolean -> SettingValue(boolVal = v)
            is Number -> SettingValue(intVal = v.toLong())
            is Collection<*> -> SettingValue(stringList = StringList(v.map { it as String }))
            else -> error("bad settings value $v")
        }
    }

    fun prepare(
        packageId: String,
        input: File,
        kind: String,
        version: String,
        trustedSigners: List<String> = listOf(TestSupport.KEIYOUSHI_SIGNER),
    ): Pair<ArtifactBinding, File> {
        val out = File(TestSupport.tempDir("staged"), "staged.jar")
        val ok = client.callDecoded<ArtifactPrepareResponse>(
            "artifact.prepare",
            packageId,
            Wire.encode(prepareRequest(input, kind, version, out, trustedSigners)),
        )
        check(Digests.sha256(out) == ok.artifact.sha256) { "reported digest does not match the staged output" }
        return ok.artifact to out
    }

    fun prepareRequest(input: File, kind: String, version: String, out: File, trustedSigners: List<String>?) = ArtifactPrepareRequest(
        artifact = ArtifactBinding(Digests.sha256(input), kind, version),
        inputPath = input.absolutePath,
        outputPath = out.absolutePath,
        trustedSigners = trustedSigners.orEmpty(),
    )

    fun load(
        packageId: String,
        staged: File,
        binding: ArtifactBinding = ArtifactBinding(Digests.sha256(staged), "jar", "1"),
        settings: SettingsPayload = settings(),
    ): Loaded {
        val ok = client.callDecoded<PackageLoadResponse>(
            "package.load",
            packageId,
            Wire.encode(PackageLoadRequest(artifact = binding, path = staged.absolutePath, settings = settings)),
        )
        return Loaded(packageId, binding, ok.sources, settings.revision)
    }

    fun loadFixture(name: String, packageId: String = "fixture.$name", settings: SettingsPayload = settings()): Loaded =
        load(packageId, File(TestSupport.fixtureJars, "fixture-$name.jar"), settings = settings)

    fun identity(loaded: Loaded, sourceId: String = loaded.sources.first().sourceId) = SourceIdentity(
        ecosystem = "tachi",
        packageId = loaded.packageId,
        sourceId = sourceId,
        artifact = loaded.artifact,
    )

    fun searchPayload(loaded: Loaded, query: String, sourceId: String? = null, cursor: String? = null): ByteArray = Wire.encode(
        SearchRequest(
            source = sourceId?.let { identity(loaded, it) } ?: identity(loaded),
            settingsRevision = loaded.revision,
            query = query,
            cursor = cursor,
        ),
    )

    fun search(loaded: Loaded, query: String, sourceId: String? = null): SearchResponse =
        client.callDecoded("search", loaded.packageId, searchPayload(loaded, query, sourceId))

    fun details(loaded: Loaded, hit: SearchHit, useHandle: Boolean = true, sourceId: String? = null): DetailsResponse =
        client.callDecoded(
            "details",
            loaded.packageId,
            Wire.encode(
                DetailsRequest(
                    source = sourceId?.let { identity(loaded, it) } ?: identity(loaded),
                    settingsRevision = loaded.revision,
                    ref = hit.ref,
                    handle = if (useHandle) hit.handle else null,
                ),
            ),
        )

    fun hits(result: SearchResponse): List<SearchHit> = result.hits

    companion object {
        /** The options a harness worker runs with. */
        fun options(
            transport: HostTransport = HostTransport.LIVE,
            limits: Map<String, Long> = TEST_LIMITS,
            browser: Boolean = true,
            stateRoot: File,
            platform: mangabackup.tachi.protocol.WorkerPlatform = mangabackup.tachi.protocol.DesktopPlatform,
        ) = WorkerOptions(
            sizing = SizingReport.resolve(limits, rule = null)!!,
            transport = transport,
            networkMode = "test",
            stateRoot = stateRoot,
            browser = browser,
            platform = platform,
        )
    }

    override fun close() {
        try {
            client.call("shutdown", timeoutMs = 10_000)
        } catch (_: Exception) {
        }
        client.close()
        thread.join(5_000)
        stateRoot.deleteRecursively()
    }
}

/**
 * Fake plain-text site for [fixture.common.SimpleSite]. `/search` echoes the
 * query, mark and class tag; `/m/<id>` returns details with two chapters.
 */
class FakeSite(private val searchDelayMs: Long = 0) : ExchangeHandler {
    val requests = java.util.concurrent.CopyOnWriteArrayList<String>()

    override fun handle(method: String, url: okhttp3.HttpUrl, headers: okhttp3.Headers, body: ByteArray): MockResponse {
        requests += "${url.host}${url.encodedPath}?${url.encodedQuery.orEmpty()} cookie=${headers["Cookie"].orEmpty()}"
        val cookieOut = "visited-${url.host}=${url.queryParameter("mark") ?: "x"}; Path=/"
        return when {
            url.encodedPath == "/search" -> {
                if (searchDelayMs > 0) Thread.sleep(searchDelayMs)
                val q = url.queryParameter("q").orEmpty()
                val tag = url.queryParameter("tag")
                val mark = url.queryParameter("mark")
                MockResponse.Builder().code(200).setHeader("Set-Cookie", cookieOut)
                    .body("/m/1|Result $q [$tag/$mark]|Author One, Author Two\n/m/2|Second $q|Author Three").build()
            }
            url.encodedPath.startsWith("/m/") ->
                MockResponse.Builder().code(200).body("Details ${url.encodedPath}|Author One|2|/c/1;Chapter 1;1.1,/c/2;Chapter 2;-1").build()
            else -> MockResponse.Builder().code(404).body("not found").build()
        }
    }

    fun transport() = LoopbackTransport(this)
}
