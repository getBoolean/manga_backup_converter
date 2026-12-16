package mangabackup.tachi.extensions

import eu.kanade.tachiyomi.source.CatalogueSource
import eu.kanade.tachiyomi.source.Source
import eu.kanade.tachiyomi.source.model.SChapter
import eu.kanade.tachiyomi.source.model.SManga
import eu.kanade.tachiyomi.source.model.UpdateStrategy
import eu.kanade.tachiyomi.source.online.HttpSource
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.put
import mangabackup.tachi.protocol.ArtifactBinding
import mangabackup.tachi.protocol.DetailsRequest
import mangabackup.tachi.protocol.DetailsResponse
import mangabackup.tachi.protocol.DisposeRequest
import mangabackup.tachi.protocol.ErrorCode
import mangabackup.tachi.protocol.MangaMetadata
import mangabackup.tachi.protocol.NativeChapter
import mangabackup.tachi.protocol.NativeMangaRef
import mangabackup.tachi.protocol.SearchHit
import mangabackup.tachi.protocol.SearchRequest
import mangabackup.tachi.protocol.SearchResponse
import mangabackup.tachi.protocol.SourceIdentity
import mangabackup.tachi.protocol.WorkerError
import java.io.File
import java.math.BigDecimal
import java.time.Instant
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicLong
import java.util.zip.ZipFile

/**
 * Search, details and dispose for one loaded package, mapping Tachi models to
 * typed Protobuf protocol messages.
 */
class SourceOperations(private val pkg: ExtensionPackage, private val artifact: ArtifactBinding) {
    private class Handle(val sourceId: String, val manga: SManga)

    private val handles = ConcurrentHashMap<String, Handle>()
    private val handleIds = AtomicLong()

    fun handleCount(): Int = handles.size

    private fun resolveSource(identity: SourceIdentity, settingsRevision: String): Source {
        if (identity.packageId != pkg.packageId) throw WorkerError(ErrorCode.STALE_REFERENCE, "source belongs to ${identity.packageId}, not ${pkg.packageId}")
        if (identity.artifact != artifact) throw WorkerError(ErrorCode.STALE_REFERENCE, "source was bound to artifact ${identity.artifact.sha256}, loaded artifact is ${artifact.sha256}")
        if (settingsRevision != pkg.environment.settings.revision) {
            throw WorkerError(ErrorCode.STALE_REFERENCE, "settings revision $settingsRevision is not the package's current revision")
        }
        return pkg.source(identity.sourceId) ?: throw WorkerError(ErrorCode.STALE_REFERENCE, "package does not host source ${identity.sourceId}")
    }

    suspend fun search(request: SearchRequest): SearchResponse {
        val identity = request.source
        val revision = request.settingsRevision
        val source = resolveSource(identity, revision) as? CatalogueSource
            ?: throw WorkerError(ErrorCode.UNSUPPORTED_API, "source ${identity.sourceId} is not a catalogue source")
        val page = request.cursor?.let { it.toIntOrNull() ?: throw WorkerError(ErrorCode.STALE_REFERENCE, "unknown cursor $it") } ?: 1
        val result = source.getSearchManga(page, request.query, source.getFilterList())
        val hits = result.mangas.map { manga ->
            val handle = "h${handleIds.incrementAndGet()}"
            handles[handle] = Handle(identity.sourceId, manga)
            SearchHit(
                ref = NativeMangaRef(identity, manga.url, revision, mangaContext(manga).toString()),
                title = manga.safeTitle() ?: manga.url,
                coverUrl = manga.thumbnail_url,
                authors = splitNames(manga.author),
                handle = handle,
            )
        }
        return SearchResponse(
            hits = hits,
            nextCursor = if (result.hasNextPage) (page + 1).toString() else null,
            warnings = pkg.environment.currentOperation?.warnings.orEmpty(),
        )
    }

    suspend fun details(request: DetailsRequest): DetailsResponse {
        val identity = request.source
        val revision = request.settingsRevision
        val source = resolveSource(identity, revision)
        val ref = request.ref
        if (ref.settingsRevision != revision) throw WorkerError(ErrorCode.STALE_REFERENCE, "reference was confirmed under settings revision ${ref.settingsRevision}")
        if (ref.source != identity) throw WorkerError(ErrorCode.STALE_REFERENCE, "reference belongs to a different source identity")
        val handleId = request.handle
        val original = if (handleId != null) {
            val h = handles[handleId] ?: throw WorkerError(ErrorCode.STALE_REFERENCE, "handle $handleId was not issued by this worker")
            if (h.sourceId != identity.sourceId) throw WorkerError(ErrorCode.STALE_REFERENCE, "handle $handleId belongs to another source")
            h.manga
        } else {
            rehydrate(ref)
        }
        val update = source.getMangaUpdate(original.copy(), emptyList(), true, true)
        val manga = update.manga
        val http = source as? HttpSource
        val title = manga.safeTitle()?.takeIf { it.isNotBlank() } ?: original.safeTitle()
            ?: throw WorkerError(ErrorCode.SOURCE_ERROR, "source returned no title for ${ref.mangaId}")
        return DetailsResponse(
            metadata = MangaMetadata(
                title = title,
                altTitles = emptyList(),
                authors = splitNames(manga.author ?: original.author),
                artists = splitNames(manga.artist ?: original.artist),
                description = manga.description ?: original.description,
                tags = manga.getGenres() ?: original.getGenres() ?: emptyList(),
                status = status(manga.status),
                contentRating = "unknown",
                url = http?.let { runCatching { it.getMangaUrl(manga.withUrl(original.url)) }.getOrNull() },
                coverUrl = manga.thumbnail_url ?: original.thumbnail_url,
            ),
            chapters = update.chapters.mapIndexed { index, chapter -> toNativeChapter(chapter, index, http) },
        )
    }

    fun dispose(request: DisposeRequest) {
        val sourceId = request.source.sourceId
        val listed = request.handlesOrNull
        if (listed == null) {
            handles.entries.removeIf { it.value.sourceId == sourceId }
        } else {
            for (h in listed) if (handles[h]?.sourceId == sourceId) handles.remove(h)
        }
    }

    private fun SManga.withUrl(url: String): SManga = also { runCatching { this.url }.getOrNull() ?: run { this.url = url } }

    private fun toNativeChapter(chapter: SChapter, index: Int, http: HttpSource?): NativeChapter {
        val ctx = buildJsonObject {
            put("url", chapter.url)
            put("name", chapter.name)
            put("date_upload", chapter.date_upload)
            put("chapter_number", decimal(chapter.chapter_number))
            put("scanlator", chapter.scanlator)
            put("memo", chapter.memo)
        }
        return NativeChapter(
            chapterId = chapter.url,
            sourceOrder = index,
            contextJson = ctx.toString(),
            title = chapter.name,
            chapterNumber = chapter.chapter_number.takeIf { it >= 0f }?.let { BigDecimal(it.toString()).toDouble() },
            volumeNumber = null,
            scanlators = splitNames(chapter.scanlator),
            language = null,
            dateUploaded = chapter.date_upload.takeIf { it > 0 }?.let { Instant.ofEpochMilli(it).toString() },
            url = http?.let { runCatching { it.getChapterUrl(chapter) }.getOrNull() },
        )
    }

    companion object {
        fun decimal(f: Float): JsonPrimitive = JsonPrimitive(BigDecimal(f.toString()))

        fun splitNames(value: String?): List<String> =
            value?.split(",")?.map { it.trim() }?.filter { it.isNotEmpty() }?.distinct().orEmpty()

        fun status(s: Int): String = when (s) {
            SManga.ONGOING -> "ongoing"
            SManga.COMPLETED, SManga.PUBLISHING_FINISHED -> "completed"
            SManga.CANCELLED -> "cancelled"
            SManga.ON_HIATUS -> "hiatus"
            else -> "unknown"
        }

        fun SManga.safeTitle(): String? = try {
            title
        } catch (_: UninitializedPropertyAccessException) {
            null
        }

        fun mangaContext(m: SManga): JsonObject = buildJsonObject {
            put("url", m.url)
            put("title", m.safeTitle())
            put("artist", m.artist)
            put("author", m.author)
            put("description", m.description)
            put("genre", m.genre)
            put("status", m.status)
            put("thumbnail_url", m.thumbnail_url)
            put("update_strategy", m.update_strategy.name)
            put("initialized", m.initialized)
            put("memo", m.memo)
        }

        /** Rebuilds the source-returned SManga from a durable reference (KTD3). */
        fun rehydrate(ref: NativeMangaRef): SManga {
            val c = ref.contextObject()
            fun s(k: String) = (c[k] as? JsonPrimitive)?.takeIf { it.isString }?.contentOrNull
            return SManga.create().apply {
                url = s("url") ?: ref.mangaId
                s("title")?.let { title = it }
                artist = s("artist")
                author = s("author")
                description = s("description")
                genre = s("genre")
                status = (c["status"] as? JsonPrimitive)?.intOrNull ?: SManga.UNKNOWN
                thumbnail_url = s("thumbnail_url")
                update_strategy = s("update_strategy")?.let { runCatching { UpdateStrategy.valueOf(it) }.getOrNull() } ?: UpdateStrategy.ALWAYS_UPDATE
                initialized = (c["initialized"] as? JsonPrimitive)?.booleanOrNull ?: false
                (c["memo"] as? JsonObject)?.let { memo = it }
            }
        }

        private val DEX_ENTRY = Regex("""^classes\d*\.dex$""")

        fun referencesWebView(jar: File): Boolean {
            val needle = "android/webkit/WebView".toByteArray()
            ZipFile(jar).use { zip ->
                for (e in zip.entries()) {
                    if (!e.name.endsWith(".class") && !DEX_ENTRY.matches(e.name)) continue
                    val bytes = zip.getInputStream(e).use { it.readBytes() }
                    if (indexOf(bytes, needle) >= 0) return true
                }
            }
            return false
        }

        private fun indexOf(haystack: ByteArray, needle: ByteArray): Int {
            outer@ for (i in 0..haystack.size - needle.size) {
                for (j in needle.indices) if (haystack[i + j] != needle[j]) continue@outer
                return i
            }
            return -1
        }
    }
}
