package dev.getboolean.sourceruntime.tachi

import android.os.Parcel
import android.os.Parcelable
import android.os.SharedMemory
import android.system.OsConstants
import java.io.Closeable
import java.security.MessageDigest
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong

/**
 * Carries one protocol frame across AIDL Binder (KTD18).
 *
 * Frames of at most [INLINE_LIMIT] bytes travel inline; larger ones travel as
 * a read-only [SharedMemory] descriptor with length and SHA-256 verified on
 * [open]. Both sender ([close]) and receiver ([open]) release their descriptor
 * handle on every path.
 */
class FramePayload private constructor(
    private val inlineBytes: ByteArray?,
    private val memory: SharedMemory?,
    private val length: Int,
    private val digest: String?,
) : Parcelable, Closeable {
    private val closed = AtomicBoolean(false)

    /** Validates and returns the frame bytes, always releasing any descriptor. */
    fun open(): ByteArray {
        inlineBytes?.let { return it }
        val mem = memory ?: throw FrameException("missing shared-memory descriptor")
        try {
            if (mem.size != length) throw FrameException("descriptor holds ${mem.size} bytes, expected $length")
            val buffer = mem.mapReadOnly()
            val bytes = try {
                ByteArray(length).also { buffer.get(it) }
            } finally {
                SharedMemory.unmap(buffer)
            }
            val actual = sha256(bytes)
            if (actual != digest) throw FrameException("descriptor digest $actual does not match $digest")
            descriptorFramesReceived.incrementAndGet()
            descriptorBytesReceived.addAndGet(length.toLong())
            return bytes
        } finally {
            close()
        }
    }

    override fun close() {
        val mem = memory ?: return
        if (closed.compareAndSet(false, true)) {
            mem.close()
            descriptorsClosed.incrementAndGet()
        }
    }

    override fun describeContents(): Int =
        if (memory != null) Parcelable.CONTENTS_FILE_DESCRIPTOR else 0

    override fun writeToParcel(dest: Parcel, flags: Int) {
        if (inlineBytes != null) {
            dest.writeInt(INLINE)
            dest.writeByteArray(inlineBytes)
            return
        }
        dest.writeInt(DESCRIPTOR)
        dest.writeInt(length)
        dest.writeString(digest)
        memory!!.writeToParcel(dest, 0)
    }

    class FrameException(message: String) : RuntimeException(message)

    companion object {
        /** Inline frame bound in bytes, well under the shared 1 MiB Binder buffer. */
        const val INLINE_LIMIT = 32 * 1024

        /** Protocol frame limit (16 MiB) plus framing slack. */
        const val MAX_FRAME_BYTES = 16 * 1024 * 1024 + 1024

        private const val INLINE = 0
        private const val DESCRIPTOR = 1

        val descriptorFramesSent = AtomicLong()
        val descriptorFramesReceived = AtomicLong()
        val descriptorBytesReceived = AtomicLong()
        val descriptorsClosed = AtomicLong()

        fun fromBytes(frame: ByteArray): FramePayload {
            require(frame.size <= MAX_FRAME_BYTES) { "frame of ${frame.size} bytes exceeds $MAX_FRAME_BYTES" }
            if (frame.size <= INLINE_LIMIT) {
                return FramePayload(frame, null, frame.size, null)
            }
            val memory = SharedMemory.create("source-runtime-frame", frame.size)
            try {
                val buffer = memory.mapReadWrite()
                try {
                    buffer.put(frame)
                } finally {
                    SharedMemory.unmap(buffer)
                }
                check(memory.setProtect(OsConstants.PROT_READ)) { "could not make the frame descriptor read-only" }
                descriptorFramesSent.incrementAndGet()
                return FramePayload(null, memory, frame.size, sha256(frame))
            } catch (t: Throwable) {
                memory.close()
                throw t
            }
        }

        fun sha256(bytes: ByteArray): String =
            MessageDigest.getInstance("SHA-256").digest(bytes).joinToString("") { "%02x".format(it) }

        @JvmField
        val CREATOR: Parcelable.Creator<FramePayload> = object : Parcelable.Creator<FramePayload> {
            override fun createFromParcel(source: Parcel): FramePayload = when (val mode = source.readInt()) {
                INLINE -> {
                    val bytes = source.createByteArray() ?: ByteArray(0)
                    FramePayload(bytes, null, bytes.size, null)
                }
                DESCRIPTOR -> {
                    val length = source.readInt()
                    val digest = source.readString() ?: ""
                    val memory = SharedMemory.CREATOR.createFromParcel(source)
                    if (length < 0 || length > MAX_FRAME_BYTES) {
                        memory.close()
                        throw FrameException("descriptor frame length $length out of range")
                    }
                    FramePayload(null, memory, length, digest)
                }
                else -> throw FrameException("unknown frame mode $mode")
            }

            override fun newArray(size: Int): Array<FramePayload?> = arrayOfNulls(size)
        }
    }
}
