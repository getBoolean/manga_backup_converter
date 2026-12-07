package mangabackup.tachi

import mangabackup.tachi.extensions.Digests
import mangabackup.tachi.protocol.ArtifactBinding
import mangabackup.tachi.protocol.ArtifactPrepareRequest
import mangabackup.tachi.protocol.DetailsRequest
import mangabackup.tachi.protocol.ErrorCode
import mangabackup.tachi.protocol.NativeMangaRef
import mangabackup.tachi.protocol.PackageLoadRequest
import mangabackup.tachi.protocol.SearchRequest
import mangabackup.tachi.protocol.SettingValue
import mangabackup.tachi.protocol.SettingsPayload
import mangabackup.tachi.protocol.SourceIdentity
import mangabackup.tachi.protocol.SourceSettingsScope
import mangabackup.tachi.protocol.StringList
import mangabackup.tachi.protocol.Wire
import mangabackup.tachi.protocol.WorkerError
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.assertThrows
import java.io.File

/**
 * How strictly the worker decodes Protobuf supervisor payloads, through the protocol only:
 * malformed bytes, missing required fields, and unset SettingValues are rejected as `protocol-violation`.
 */
class WireStrictnessTest {
    private val badProto = byteArrayOf(0xFF.toByte(), 0xFF.toByte(), 0xFF.toByte())

    private fun violation(block: () -> Unit): WorkerError {
        val e = assertThrows<WorkerError> { block() }
        assertEquals(ErrorCode.PROTOCOL_VIOLATION, e.code, e.message)
        return e
    }

    @Test
    fun `artifact prepare rejects malformed and missing fields`() {
        WorkerHarness().use { h ->
            val input = File(TestSupport.fixtureJars, "fixture-multi.jar")
            val out = File(TestSupport.tempDir("staged"), "staged.jar")
            val good = h.prepareRequest(input, "jar", "1", out, listOf(TestSupport.KEIYOUSHI_SIGNER))
            fun prepare(bytes: ByteArray) = h.client.call("artifact.prepare", "strict.pkg", bytes)
            violation { prepare(badProto) }
            violation { prepare(Wire.encode(good.copy(artifact = good.artifact.copy(sha256 = "")))) }
            violation { prepare(Wire.encode(good.copy(artifact = good.artifact.copy(kind = "")))) }
            violation { prepare(Wire.encode(good.copy(inputPath = ""))) }
            violation { prepare(Wire.encode(good.copy(outputPath = ""))) }
        }
    }

    @Test
    fun `package load rejects malformed payloads and unset settings values, and accepts valid edge cases`() {
        WorkerHarness().use { h ->
            val staged = File(TestSupport.fixtureJars, "fixture-prefs.jar")
            val binding = ArtifactBinding(Digests.sha256(staged), "jar", "1")
            violation { h.client.call("package.load", "fixture.prefs", badProto) }
            violation {
                h.client.call(
                    "package.load",
                    "fixture.prefs",
                    Wire.encode(
                        PackageLoadRequest(
                            artifact = binding,
                            path = staged.absolutePath,
                            settings = SettingsPayload(values = mapOf("empty" to SettingValue()), revision = "r"),
                        ),
                    ),
                )
            }
            val ok = h.load(
                "fixture.prefs",
                staged,
                binding,
                SettingsPayload(
                    values = mapOf(
                        "max" to SettingValue(intVal = 9007199254740991L),
                        "min" to SettingValue(intVal = -9007199254740991L),
                        "flag" to SettingValue(boolVal = true),
                        "set" to SettingValue(stringList = StringList(listOf("b", "a"))),
                    ),
                    revision = "r",
                    sources = mapOf("1" to SourceSettingsScope(values = mapOf("x" to SettingValue(stringVal = "y")))),
                ),
            )
            assertEquals(true, ok.sources.isNotEmpty())
        }
    }

    @Test
    fun `source operations reject malformed payloads and missing required fields`() {
        WorkerHarness().use { h ->
            val pkg = h.loadFixture("multi")
            val id = h.identity(pkg)
            violation { h.client.call("search", pkg.packageId, badProto) }
            violation { h.client.call("search", pkg.packageId, Wire.encode(SearchRequest(source = SourceIdentity(), settingsRevision = pkg.revision, query = "q"))) }
            violation { h.client.call("details", pkg.packageId, badProto) }
            violation {
                h.client.call(
                    "details",
                    pkg.packageId,
                    Wire.encode(DetailsRequest(source = id, settingsRevision = pkg.revision, ref = NativeMangaRef(mangaId = ""))),
                )
            }
            violation { h.client.call("settings.update", pkg.packageId, badProto) }
        }
    }
}
