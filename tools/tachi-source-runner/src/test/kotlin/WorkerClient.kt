package mangabackup.tachi.protocol

import java.io.BufferedInputStream
import java.io.File
import java.io.InputStream
import java.io.OutputStream
import java.util.concurrent.CompletableFuture
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicLong

/**
 * A minimal supervisor-side peer for the worker protocol, used by the JVM
 * tests. Frames requests as length-prefixed Protobuf, correlates replies,
 * serves reverse requests through [reverseHandler], and keeps a transcript of
 * decoded frames for conformance checks.
 */
class WorkerClient(
    private val toWorker: OutputStream,
    fromWorker: InputStream,
    val generation: Long = 1,
    @Volatile var reverseHandler: (Frame) -> ByteArray = { throw WorkerError(ErrorCode.CAPABILITY_UNAVAILABLE, "no browser port", it.op) },
    private val onExit: () -> Unit = {},
) : AutoCloseable {
    private val ids = AtomicLong()
    private val pending = ConcurrentHashMap<String, CompletableFuture<Frame>>()
    private val reverseExecutor = Executors.newCachedThreadPool { r -> Thread(r, "client-rreq").apply { isDaemon = true } }
    val sentFrames = CopyOnWriteArrayList<Frame>()
    val receivedFrames = CopyOnWriteArrayList<Frame>()
    val reverseRequests = CopyOnWriteArrayList<Frame>()
    private val closed = CompletableFuture<Unit>()

    private val readerThread = Thread({
        val reader = BufferedInputStream(fromWorker)
        try {
            while (true) {
                val frame = Wire.readFrame(reader) ?: break
                receivedFrames += frame
                when (frame.t) {
                    FrameType.RES -> pending.remove(frame.id)?.complete(frame)
                    FrameType.RREQ -> {
                        reverseRequests += frame
                        reverseExecutor.execute { serveReverse(frame) }
                    }
                    else -> {}
                }
            }
        } catch (e: Exception) {
            System.err.println("[client] reader stopped: $e")
        } finally {
            closed.complete(Unit)
            pending.values.forEach { it.completeExceptionally(WorkerError(ErrorCode.RUNTIME_UNAVAILABLE, "worker closed its output")) }
        }
    }, "client-reader").apply {
        isDaemon = true
        start()
    }

    private fun serveReverse(frame: Frame) {
        val reply = try {
            Frame(v = Wire.VERSION, t = FrameType.RRES, id = frame.id, gen = generation, ok = reverseHandler(frame))
        } catch (e: WorkerError) {
            Frame(v = Wire.VERSION, t = FrameType.RRES, id = frame.id, gen = generation, err = e.toProto())
        } catch (e: Exception) {
            Frame(v = Wire.VERSION, t = FrameType.RRES, id = frame.id, gen = generation, err = WorkerError(ErrorCode.SOURCE_ERROR, e.toString()).toProto())
        }
        write(reply)
    }

    fun write(frame: Frame) {
        val bytes = frame.encode()
        synchronized(toWorker) {
            sentFrames += frame
            Wire.writeLengthPrefixed(toWorker, bytes)
        }
    }

    fun nextId(): String = "$generation-${ids.incrementAndGet()}"

    fun send(op: String, pkg: String? = null, payload: ByteArray = Wire.EMPTY_BYTES, id: String = nextId()): Pair<String, CompletableFuture<Frame>> {
        val future = CompletableFuture<Frame>()
        pending[id] = future
        write(Frame(v = Wire.VERSION, t = FrameType.REQ, id = id, gen = generation, op = op, pkg = pkg, payload = payload))
        return id to future
    }

    /** Sends a request and waits for its reply; returns `ok` bytes or throws `err` as [WorkerError]. */
    fun call(op: String, pkg: String? = null, payload: ByteArray = Wire.EMPTY_BYTES, timeoutMs: Long = 120_000): ByteArray {
        val frame = send(op, pkg, payload).second.get(timeoutMs, TimeUnit.MILLISECONDS)
        frame.err?.let { throw WorkerError.fromProto(it) }
        return frame.ok ?: throw WorkerError(ErrorCode.PROTOCOL_VIOLATION, "res without ok")
    }

    inline fun <reified R> callDecoded(op: String, pkg: String? = null, payload: ByteArray = Wire.EMPTY_BYTES, timeoutMs: Long = 120_000): R =
        Wire.decode(call(op, pkg, payload, timeoutMs))

    fun cancel(id: String) = write(Frame(v = Wire.VERSION, t = FrameType.CANCEL, id = id, gen = generation))

    fun event(op: String, payload: ByteArray) =
        write(Frame(v = Wire.VERSION, t = FrameType.EVENT, id = "e${ids.incrementAndGet()}", gen = generation, op = op, payload = payload))

    fun handshake(): HandshakeResponse = callDecoded(
        "handshake",
        payload = Wire.encode(HandshakeRequest(protocolVersions = listOf(1), maxFrameBytes = Wire.MAX_FRAME_BYTES.toLong())),
    )

    fun awaitExit(timeoutMs: Long): Boolean = try {
        closed.get(timeoutMs, TimeUnit.MILLISECONDS)
        true
    } catch (_: Exception) {
        false
    }

    override fun close() {
        try {
            toWorker.close()
        } catch (_: Exception) {
        }
        awaitExit(5_000)
        reverseExecutor.shutdownNow()
        onExit()
    }

    companion object {
        /** Runs a [Worker] on a thread of this JVM, connected by pipes. */
        fun inProcess(options: WorkerOptions, generation: Long = 1): Pair<WorkerClient, Thread> {
            val down = QueuePipe()
            val up = QueuePipe()
            val toWorker = down.output
            val workerIn = down.input
            val fromWorker = up.input
            val workerOut = up.output
            val thread = Thread({
                try {
                    Worker(workerIn, workerOut, options).run()
                } finally {
                    workerOut.close()
                }
            }, "worker-main")
            thread.isDaemon = true
            thread.start()
            return WorkerClient(toWorker, fromWorker, generation) to thread
        }

        /** Starts the worker as a child process with [javaHome]'s `java`. */
        fun subprocess(javaHome: File, classpath: String, args: List<String>, generation: Long = 1, extraJvmArgs: List<String> = emptyList()): Pair<WorkerClient, Process> {
            val java = File(javaHome, "bin/java").absolutePath
            val command = listOf(java) + extraJvmArgs + listOf("-cp", classpath, "mangabackup.tachi.MainKt") + args
            val process = ProcessBuilder(command).redirectError(ProcessBuilder.Redirect.INHERIT).start()
            val client = WorkerClient(process.outputStream, process.inputStream, generation, onExit = {
                if (!process.waitFor(5, TimeUnit.SECONDS)) process.destroyForcibly()
            })
            return client to process
        }
    }
}
