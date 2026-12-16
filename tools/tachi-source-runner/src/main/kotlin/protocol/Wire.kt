@file:OptIn(kotlinx.serialization.ExperimentalSerializationApi::class)

package mangabackup.tachi.protocol

import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.protobuf.ProtoBuf
import kotlinx.serialization.protobuf.ProtoNumber
import kotlinx.serialization.serializer
import java.io.EOFException
import java.io.InputStream
import java.io.OutputStream

/**
 * Worker protocol v1 (`proto/worker_rpc.proto`): 4-byte big-endian length-prefixed
 * binary Protobuf frames, at most [MAX_FRAME_BYTES] serialized bytes per frame.
 */
object Wire {
    const val VERSION = 1
    const val MAX_FRAME_BYTES = 16 * 1024 * 1024
    val EMPTY_BYTES = ByteArray(0)

    /** Proto3-compatible binary codec (Kotlin defaults MUST be proto3 zero values). */
    val proto: ProtoBuf = ProtoBuf

    fun <T> decode(serializer: KSerializer<T>, bytes: ByteArray, what: String): T = try {
        proto.decodeFromByteArray(serializer, bytes)
    } catch (e: Exception) {
        throw ProtocolViolation("$what: ${e.message}")
    }

    inline fun <reified T> decode(bytes: ByteArray, what: String = T::class.simpleName ?: "payload"): T =
        decode(serializer<T>(), bytes, what)

    inline fun <reified T> decodeOrNull(bytes: ByteArray): T? = try {
        proto.decodeFromByteArray(serializer<T>(), bytes)
    } catch (_: Exception) {
        null
    }

    fun <T> encode(serializer: KSerializer<T>, value: T): ByteArray = proto.encodeToByteArray(serializer, value)

    inline fun <reified T> encode(value: T): ByteArray = encode(serializer<T>(), value)

    /** Reads one length-prefixed [Frame] from [input], or `null` at clean EOF. */
    fun readFrame(input: InputStream, maxFrameBytes: Int = MAX_FRAME_BYTES): Frame? {
        val header = ByteArray(4)
        val first = input.read()
        if (first < 0) return null
        header[0] = first.toByte()
        readExact(input, header, 1, 3)
        val length = ((header[0].toInt() and 0xFF) shl 24) or
            ((header[1].toInt() and 0xFF) shl 16) or
            ((header[2].toInt() and 0xFF) shl 8) or
            (header[3].toInt() and 0xFF)
        if (length <= 0) throw ProtocolViolation("empty frame (length $length)")
        if (length > maxFrameBytes) throw ProtocolViolation("incoming frame of $length bytes exceeds the $maxFrameBytes-byte limit")
        val body = ByteArray(length)
        readExact(input, body, 0, length)
        return Frame.parse(body)
    }

    /** Writes [body] with its 4-byte big-endian length prefix and flushes. */
    fun writeLengthPrefixed(output: OutputStream, body: ByteArray) {
        val len = body.size
        output.write(
            byteArrayOf(
                ((len ushr 24) and 0xFF).toByte(),
                ((len ushr 16) and 0xFF).toByte(),
                ((len ushr 8) and 0xFF).toByte(),
                (len and 0xFF).toByte(),
            ),
        )
        output.write(body)
        output.flush()
    }

    private fun readExact(input: InputStream, buf: ByteArray, off: Int, len: Int) {
        var offset = off
        var remaining = len
        while (remaining > 0) {
            val n = input.read(buf, offset, remaining)
            if (n < 0) throw EOFException("stream ended inside an incomplete frame")
            offset += n
            remaining -= n
        }
    }
}

/** Protocol error codes (`err.code`). */
object ErrorCode {
    const val TIMEOUT = "timeout"
    const val CANCELLED = "cancelled"
    const val UNSUPPORTED_API = "unsupported-api"
    const val INTERACTION_REQUIRED = "interaction-required"
    const val STALE_REFERENCE = "stale-reference"
    const val ARTIFACT_INCOMPATIBLE = "artifact-incompatible"
    const val WORKER_RESTARTED = "worker-restarted"
    const val SOURCE_ERROR = "source-error"
    const val CAPABILITY_UNAVAILABLE = "capability-unavailable"
    const val PROTOCOL_VIOLATION = "protocol-violation"
    const val RUNTIME_UNAVAILABLE = "runtime-unavailable"

    val ALL = setOf(
        TIMEOUT, CANCELLED, UNSUPPORTED_API, INTERACTION_REQUIRED, STALE_REFERENCE, ARTIFACT_INCOMPATIBLE,
        WORKER_RESTARTED, SOURCE_ERROR, CAPABILITY_UNAVAILABLE, PROTOCOL_VIOLATION, RUNTIME_UNAVAILABLE,
    )
}

@Serializable
data class RpcError(
    @ProtoNumber(1) val code: String = "",
    @ProtoNumber(2) val message: String = "",
    @ProtoNumber(3) val operation: String? = null,
    @ProtoNumber(4) val trust: String? = null,
)

/** A failure that becomes an [RpcError]. */
class WorkerError(val code: String, message: String, val operation: String? = null, cause: Throwable? = null) :
    Exception(message, cause) {
    fun toProto(): RpcError = RpcError(code = code, message = message ?: code, operation = operation)

    companion object {
        fun fromProto(e: RpcError): WorkerError {
            val code = if (e.code in ErrorCode.ALL) e.code else ErrorCode.SOURCE_ERROR
            return WorkerError(code, e.message.ifEmpty { code }, e.operation)
        }
    }
}

class ProtocolViolation(message: String) : Exception(message)

@Serializable
enum class FrameType {
    @ProtoNumber(0) UNSPECIFIED,
    @ProtoNumber(1) REQ,
    @ProtoNumber(2) RES,
    @ProtoNumber(3) CANCEL,
    @ProtoNumber(4) RREQ,
    @ProtoNumber(5) RRES,
    @ProtoNumber(6) EVENT,
}

/** One protocol frame (`mangabackup.rpc.v1.RpcFrame`). */
@Serializable
data class Frame(
    @ProtoNumber(1) val v: Int = 0,
    @ProtoNumber(2) val t: FrameType = FrameType.UNSPECIFIED,
    @ProtoNumber(3) val id: String = "",
    @ProtoNumber(4) val gen: Long = 0L,
    @ProtoNumber(5) val op: String? = null,
    @ProtoNumber(6) val pkg: String? = null,
    @ProtoNumber(7) val of: String? = null,
    @ProtoNumber(8) val payload: ByteArray? = null,
    @ProtoNumber(9) val ok: ByteArray? = null,
    @ProtoNumber(10) val err: RpcError? = null,
) {
    fun encode(): ByteArray = Wire.encode(serializer(), this)

    override fun equals(other: Any?): Boolean {
        if (this === other) return true
        if (other !is Frame) return false
        return v == other.v &&
            t == other.t &&
            id == other.id &&
            gen == other.gen &&
            op == other.op &&
            pkg == other.pkg &&
            of == other.of &&
            payload.contentEquals(other.payload) &&
            ok.contentEquals(other.ok) &&
            err == other.err
    }

    override fun hashCode(): Int {
        var result = v
        result = 31 * result + t.hashCode()
        result = 31 * result + id.hashCode()
        result = 31 * result + gen.hashCode()
        result = 31 * result + (op?.hashCode() ?: 0)
        result = 31 * result + (pkg?.hashCode() ?: 0)
        result = 31 * result + (of?.hashCode() ?: 0)
        result = 31 * result + (payload?.contentHashCode() ?: 0)
        result = 31 * result + (ok?.contentHashCode() ?: 0)
        result = 31 * result + (err?.hashCode() ?: 0)
        return result
    }

    companion object {
        fun parse(bytes: ByteArray): Frame {
            val frame = try {
                Wire.proto.decodeFromByteArray(serializer(), bytes)
            } catch (e: Exception) {
                throw ProtocolViolation("invalid protobuf frame: ${e.message}")
            }
            if (frame.v != Wire.VERSION) throw ProtocolViolation("unsupported protocol version ${frame.v}")
            if (frame.t == FrameType.UNSPECIFIED || frame.id.isEmpty()) {
                throw ProtocolViolation("frame is missing type or id")
            }
            return frame
        }
    }
}
