@file:OptIn(kotlinx.serialization.ExperimentalSerializationApi::class)

package mangabackup.tachi.protocol

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.protobuf.ProtoNumber
import kotlinx.serialization.serializer
import mangabackup.tachi.host.HostSettings

// Typed Protobuf payloads matching `proto/worker_rpc.proto` 1:1.
// All properties use proto3 zero defaults so `ProtoBuf` (`encodeDefaults = false`)
// is byte-for-byte wire-compatible with `protoc --dart_out`.

/** Operations the supervisor sends in `req` frames. */
enum class WorkerOp(
    val wire: String,
    val perPackage: Boolean = true,
    val requiresLoaded: Boolean = true,
) {
    HANDSHAKE("handshake", perPackage = false, requiresLoaded = false),
    ARTIFACT_PREPARE("artifact.prepare", requiresLoaded = false),
    PACKAGE_LOAD("package.load", requiresLoaded = false),
    PACKAGE_UNLOAD("package.unload"),
    SETTINGS_UPDATE("settings.update"),
    SEARCH("search"),
    DETAILS("details"),
    DISPOSE("dispose"),
    SHUTDOWN("shutdown", perPackage = false, requiresLoaded = false),
    ;

    companion object {
        fun fromWire(wire: String?): WorkerOp? = entries.firstOrNull { it.wire == wire }
    }
}

/** Reverse operations the worker sends in `rreq` frames. */
enum class HostBrowserOp(val wire: String) {
    OPEN("host.browser.open"),
    LOAD("host.browser.load"),
    LOAD_DATA("host.browser.loadData"),
    EVALUATE("host.browser.evaluate"),
    SET_MESSAGE_HANDLER("host.browser.setMessageHandler"),
    GET_COOKIES("host.browser.getCookies"),
    SET_COOKIE("host.browser.setCookie"),
    SET_USER_AGENT("host.browser.setUserAgent"),
    SHOW("host.browser.show"),
    CLOSE("host.browser.close"),
    END_INTERACTION("host.browser.endInteraction"),
}

/** Events the supervisor sends (`event` frames). */
object WorkerEvent {
    const val BROWSER_MESSAGE = "host.browser.message"
    const val INTERACTION_STARTED = "interaction.started"
    const val INTERACTION_ENDED = "interaction.ended"
}

// --- Shared contract types ---------------------------------------------------

@Serializable
data class ArtifactBinding(
    @ProtoNumber(1) val sha256: String = "",
    @ProtoNumber(2) val kind: String = "",
    @ProtoNumber(3) val version: String = "",
)

@Serializable
data class SourceIdentity(
    @ProtoNumber(1) val ecosystem: String = "",
    @ProtoNumber(2) val packageId: String = "",
    @ProtoNumber(3) val sourceId: String = "",
    @ProtoNumber(4) val artifact: ArtifactBinding = ArtifactBinding(),
)

@Serializable
data class NativeMangaRef(
    @ProtoNumber(1) val source: SourceIdentity = SourceIdentity(),
    @ProtoNumber(2) val mangaId: String = "",
    @ProtoNumber(3) val settingsRevision: String = "",
    @ProtoNumber(4) val contextJson: String = "",
) {
    fun contextObject(): JsonObject = if (contextJson.isEmpty()) {
        JsonObject(emptyMap())
    } else {
        Json.parseToJsonElement(contextJson) as? JsonObject ?: JsonObject(emptyMap())
    }
}

@Serializable
data class StringList(
    @ProtoNumber(1) val values: List<String> = emptyList(),
)

@Serializable
data class SettingValue(
    @ProtoNumber(1) val stringVal: String? = null,
    @ProtoNumber(2) val boolVal: Boolean? = null,
    @ProtoNumber(3) val intVal: Long? = null,
    @ProtoNumber(4) val stringList: StringList? = null,
) {
    fun toHostValue(key: String): Any = when {
        stringVal != null -> stringVal
        boolVal != null -> boolVal
        intVal != null -> intVal
        stringList != null -> stringList.values.toSortedSet()
        else -> throw ProtocolViolation("settings value '$key' has no value set")
    }
}

@Serializable
data class SourceSettingsScope(
    @ProtoNumber(1) val values: Map<String, SettingValue> = emptyMap(),
    @ProtoNumber(2) val secrets: Map<String, String> = emptyMap(),
)

@Serializable
data class SettingsPayload(
    @ProtoNumber(1) val values: Map<String, SettingValue> = emptyMap(),
    @ProtoNumber(2) val secrets: Map<String, String> = emptyMap(),
    @ProtoNumber(3) val revision: String = "",
    @ProtoNumber(4) val sources: Map<String, SourceSettingsScope> = emptyMap(),
) {
    fun toHostSettings(): HostSettings = HostSettings(
        values.mapValues { (k, v) -> v.toHostValue(k) },
        secrets,
        revision,
        sources.mapValues { (id, scope) ->
            HostSettings.SourceScope(
                scope.values.mapValues { (k, v) -> v.toHostValue("sources.$id.$k") },
                scope.secrets,
            )
        },
    )
}

@Serializable
data class SourceCapabilities(
    @ProtoNumber(1) val operations: List<String> = emptyList(),
    @ProtoNumber(2) val apiFamilies: List<String> = emptyList(),
    @ProtoNumber(3) val requiresBrowser: Boolean = false,
)

// --- Supervisor -> worker requests and replies -------------------------------

@Serializable
data class HandshakeRequest(
    @ProtoNumber(1) val protocolVersions: List<Int> = emptyList(),
    @ProtoNumber(2) val maxFrameBytes: Long = 0L,
)

@Serializable
data class WorkerCapabilities(
    @ProtoNumber(1) val apiFamilies: List<String> = emptyList(),
    @ProtoNumber(2) val browser: Boolean = false,
)

@Serializable
data class WorkerReportedLimits(
    @ProtoNumber(1) val poolSize: Int? = null,
    @ProtoNumber(2) val operationDeadlineMs: Long? = null,
    @ProtoNumber(3) val cancelGraceMs: Long? = null,
    @ProtoNumber(4) val interactionTimeoutMs: Long? = null,
    @ProtoNumber(5) val shutdownGraceMs: Long? = null,
)

@Serializable
data class HandshakeResponse(
    @ProtoNumber(1) val protocolVersion: Int = 0,
    @ProtoNumber(2) val worker: String = "",
    @ProtoNumber(3) val workerVersion: String? = null,
    @ProtoNumber(4) val pid: Long? = null,
    @ProtoNumber(5) val capabilities: WorkerCapabilities = WorkerCapabilities(),
    @ProtoNumber(6) val limits: WorkerReportedLimits? = null,
    @ProtoNumber(7) val hostCompatibility: String? = null,
    @ProtoNumber(8) val platform: String? = null,
    @ProtoNumber(9) val networkMode: String? = null,
)

@Serializable
data class ArtifactPrepareRequest(
    @ProtoNumber(1) val artifact: ArtifactBinding = ArtifactBinding(),
    @ProtoNumber(2) val inputPath: String = "",
    @ProtoNumber(3) val outputPath: String = "",
    @ProtoNumber(4) val trustedSigners: List<String> = emptyList(),
)

@Serializable
data class ArtifactPrepareResponse(
    @ProtoNumber(1) val artifact: ArtifactBinding = ArtifactBinding(),
    @ProtoNumber(2) val producer: String = "",
    @ProtoNumber(3) val converterVersion: String = "",
)

@Serializable
data class PackageLoadRequest(
    @ProtoNumber(1) val artifact: ArtifactBinding = ArtifactBinding(),
    @ProtoNumber(2) val path: String = "",
    @ProtoNumber(3) val settings: SettingsPayload = SettingsPayload(),
)

@Serializable
data class LoadedSource(
    @ProtoNumber(1) val sourceId: String = "",
    @ProtoNumber(2) val name: String = "",
    @ProtoNumber(3) val language: String? = null,
    @ProtoNumber(4) val capabilities: SourceCapabilities = SourceCapabilities(),
)

@Serializable
data class PackageLoadResponse(
    @ProtoNumber(1) val sources: List<LoadedSource> = emptyList(),
)

@Serializable
data class SettingsUpdateRequest(
    @ProtoNumber(1) val settings: SettingsPayload = SettingsPayload(),
)

@Serializable
data class SearchRequest(
    @ProtoNumber(1) val source: SourceIdentity = SourceIdentity(),
    @ProtoNumber(2) val settingsRevision: String = "",
    @ProtoNumber(3) val query: String = "",
    @ProtoNumber(4) val cursor: String? = null,
)

@Serializable
data class SearchHit(
    @ProtoNumber(1) val ref: NativeMangaRef = NativeMangaRef(),
    @ProtoNumber(2) val title: String = "",
    @ProtoNumber(3) val coverUrl: String? = null,
    @ProtoNumber(4) val authors: List<String> = emptyList(),
    @ProtoNumber(5) val handle: String? = null,
)

@Serializable
data class SearchResponse(
    @ProtoNumber(1) val hits: List<SearchHit> = emptyList(),
    @ProtoNumber(2) val nextCursor: String? = null,
    @ProtoNumber(3) val warnings: List<String> = emptyList(),
)

@Serializable
data class DetailsRequest(
    @ProtoNumber(1) val source: SourceIdentity = SourceIdentity(),
    @ProtoNumber(2) val settingsRevision: String = "",
    @ProtoNumber(3) val ref: NativeMangaRef = NativeMangaRef(),
    @ProtoNumber(4) val handle: String? = null,
)

@Serializable
data class MangaTag(
    @ProtoNumber(1) val id: String = "",
    @ProtoNumber(2) val title: String = "",
)

@Serializable
data class MangaTagGroup(
    @ProtoNumber(1) val id: String = "",
    @ProtoNumber(2) val title: String = "",
    @ProtoNumber(3) val tags: List<MangaTag> = emptyList(),
)

@Serializable
data class MangaMetadata(
    @ProtoNumber(1) val title: String = "",
    @ProtoNumber(2) val altTitles: List<String> = emptyList(),
    @ProtoNumber(3) val authors: List<String> = emptyList(),
    @ProtoNumber(4) val artists: List<String> = emptyList(),
    @ProtoNumber(5) val description: String? = null,
    @ProtoNumber(6) val tags: List<String> = emptyList(),
    @ProtoNumber(7) val tagGroups: List<MangaTagGroup> = emptyList(),
    @ProtoNumber(8) val status: String = "",
    @ProtoNumber(9) val contentRating: String = "",
    @ProtoNumber(10) val url: String? = null,
    @ProtoNumber(11) val coverUrl: String? = null,
)

@Serializable
data class NativeChapter(
    @ProtoNumber(1) val chapterId: String = "",
    @ProtoNumber(2) val sourceOrder: Int = 0,
    @ProtoNumber(3) val contextJson: String = "",
    @ProtoNumber(4) val title: String? = null,
    @ProtoNumber(5) val chapterNumber: Double? = null,
    @ProtoNumber(6) val volumeNumber: Double? = null,
    @ProtoNumber(7) val scanlators: List<String> = emptyList(),
    @ProtoNumber(8) val language: String? = null,
    @ProtoNumber(9) val dateUploaded: String? = null,
    @ProtoNumber(10) val url: String? = null,
)

@Serializable
data class DetailsResponse(
    @ProtoNumber(1) val metadata: MangaMetadata = MangaMetadata(),
    @ProtoNumber(2) val chapters: List<NativeChapter> = emptyList(),
)

@Serializable
data class DisposeRequest(
    @ProtoNumber(1) val source: SourceIdentity = SourceIdentity(),
    @ProtoNumber(2) val handles: List<String> = emptyList(),
    @ProtoNumber(3) val hasHandles: Boolean = false,
) {
    val handlesOrNull: List<String>? get() = if (hasHandles) handles else null
}

// --- Events ------------------------------------------------------------------

@Serializable
data class HostBrowserMessage(
    @ProtoNumber(1) val session: String = "",
    @ProtoNumber(2) val name: String = "",
    @ProtoNumber(3) val message: String = "",
)

@Serializable
data class InteractionStarted(
    @ProtoNumber(1) val of: String = "",
    @ProtoNumber(2) val timeoutMs: Long? = null,
)

@Serializable
data class InteractionEnded(
    @ProtoNumber(1) val of: String = "",
    @ProtoNumber(2) val pausedMs: Long? = null,
)

// --- Worker -> supervisor reverse requests (host.browser.*) ------------------

sealed interface HostBrowserRequest {
    val op: HostBrowserOp
}

fun HostBrowserRequest.toPayload(): ByteArray = Wire.encode(serializer(this::class.java), this)

@Serializable
data class HostBrowserOpen(
    @ProtoNumber(1) val sourceId: String = "",
    @ProtoNumber(2) val userAgent: String? = null,
) : HostBrowserRequest {
    override val op get() = HostBrowserOp.OPEN
}

@Serializable
data class HostBrowserLoad(
    @ProtoNumber(1) val session: String = "",
    @ProtoNumber(2) val url: String = "",
    @ProtoNumber(3) val headers: Map<String, String> = emptyMap(),
) : HostBrowserRequest {
    override val op get() = HostBrowserOp.LOAD
}

@Serializable
data class HostBrowserLoadData(
    @ProtoNumber(1) val session: String = "",
    @ProtoNumber(2) val html: String = "",
    @ProtoNumber(3) val baseUrl: String = "",
) : HostBrowserRequest {
    override val op get() = HostBrowserOp.LOAD_DATA
}

@Serializable
data class HostBrowserEvaluate(
    @ProtoNumber(1) val session: String = "",
    @ProtoNumber(2) val script: String = "",
) : HostBrowserRequest {
    override val op get() = HostBrowserOp.EVALUATE
}

@Serializable
data class HostBrowserSetMessageHandler(
    @ProtoNumber(1) val session: String = "",
    @ProtoNumber(2) val name: String = "",
    @ProtoNumber(3) val enabled: Boolean = false,
) : HostBrowserRequest {
    override val op get() = HostBrowserOp.SET_MESSAGE_HANDLER
}

@Serializable
data class HostBrowserGetCookies(
    @ProtoNumber(1) val session: String = "",
    @ProtoNumber(2) val url: String = "",
) : HostBrowserRequest {
    override val op get() = HostBrowserOp.GET_COOKIES
}

@Serializable
data class BrowserCookieJson(
    @ProtoNumber(1) val name: String = "",
    @ProtoNumber(2) val value: String = "",
    @ProtoNumber(3) val domain: String? = null,
    @ProtoNumber(4) val path: String? = null,
    @ProtoNumber(5) val expires: String? = null,
    @ProtoNumber(6) val secure: Boolean = false,
    @ProtoNumber(7) val httpOnly: Boolean = false,
)

@Serializable
data class HostBrowserSetCookie(
    @ProtoNumber(1) val session: String = "",
    @ProtoNumber(2) val url: String = "",
    @ProtoNumber(3) val cookie: BrowserCookieJson = BrowserCookieJson(),
) : HostBrowserRequest {
    override val op get() = HostBrowserOp.SET_COOKIE
}

@Serializable
data class HostBrowserSetUserAgent(
    @ProtoNumber(1) val session: String = "",
    @ProtoNumber(2) val userAgent: String = "",
) : HostBrowserRequest {
    override val op get() = HostBrowserOp.SET_USER_AGENT
}

@Serializable
data class HostBrowserShow(
    @ProtoNumber(1) val session: String = "",
) : HostBrowserRequest {
    override val op get() = HostBrowserOp.SHOW
}

@Serializable
data class HostBrowserClose(
    @ProtoNumber(1) val session: String = "",
) : HostBrowserRequest {
    override val op get() = HostBrowserOp.CLOSE
}

@Serializable
data class HostBrowserEndInteraction(
    @ProtoNumber(1) val session: String = "",
) : HostBrowserRequest {
    override val op get() = HostBrowserOp.END_INTERACTION
}

// --- Reverse replies ---------------------------------------------------------

@Serializable
data class HostBrowserOpened(
    @ProtoNumber(1) val session: String? = null,
)

@Serializable
data class HostBrowserPage(
    @ProtoNumber(1) val finalUrl: String? = null,
    @ProtoNumber(2) val status: Int? = null,
)

@Serializable
data class HostBrowserEvaluated(
    @ProtoNumber(1) val result: String? = null,
    @ProtoNumber(2) val scriptError: String? = null,
)

@Serializable
data class HostBrowserCookies(
    @ProtoNumber(1) val cookies: List<BrowserCookieReply> = emptyList(),
)

@Serializable
data class BrowserCookieReply(
    @ProtoNumber(1) val name: String? = null,
    @ProtoNumber(2) val value: String? = null,
    @ProtoNumber(3) val domain: String? = null,
    @ProtoNumber(4) val path: String? = null,
    @ProtoNumber(5) val expires: String? = null,
    @ProtoNumber(6) val secure: Boolean = false,
    @ProtoNumber(7) val httpOnly: Boolean = false,
)

@Serializable
data class HostBrowserShown(
    @ProtoNumber(1) val outcome: String? = null,
)
