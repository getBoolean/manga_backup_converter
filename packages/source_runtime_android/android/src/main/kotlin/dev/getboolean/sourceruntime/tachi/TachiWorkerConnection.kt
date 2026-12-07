package dev.getboolean.sourceruntime.tachi

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.os.IBinder
import android.os.Process
import android.os.RemoteException
import androidx.annotation.Keep
import dev.getboolean.sourceruntime.SourceRuntimeService
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.RejectedExecutionException
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Callbacks from [TachiWorkerConnection] to the Dart backend. Dart implements
 * it through JNIgen with every method registered as an asynchronous listener,
 * so the Java caller only posts to the isolate and returns (KTD18, KTD23).
 * All calls come from the connection's single executor thread, in order.
 */
@Keep
interface TachiWorkerListener {
    /** The worker started in the service process [pid] (the PID [TachiWorkerConnection.kill] targets). */
    fun onStarted(pid: Int, sdkInt: Int)

    /** Binding or starting the worker failed; [onExit] follows. */
    fun onStartFailed(message: String)

    /** One protocol frame from the worker (without its newline). */
    fun onFrame(frame: String)

    /** One diagnostics line from the worker process (stderr). */
    fun onLog(line: String)

    /**
     * The worker's process is gone (binder death notification, or a failed
     * start). [code] is the exit code the worker reported, or 137 when the
     * process was killed. Called exactly once.
     */
    fun onExit(code: Int)
}

/**
 * App-process facade over one Tachi worker in the `:source_runtime` service
 * (KTD18): the Android counterpart of a desktop worker process, so the Dart
 * `WorkerSupervisor` drives it unchanged.
 *
 * Every method returns at once. [start] binds the service (explicitly, never
 * exported), queries its PID, and opens the worker over AIDL ([ISourceRuntime]
 * / [ISourceRuntimeReply]). Large frames travel as read-only descriptors
 * ([FramePayload]).
 */
@Keep
class TachiWorkerConnection(context: Context, private val listener: TachiWorkerListener) {
    private val appContext: Context = context.applicationContext
    private val executor: ExecutorService = Executors.newSingleThreadExecutor { r ->
        Thread(r, "tachi-worker-client").apply { isDaemon = true }
    }
    private val exited = AtomicBoolean(false)
    private val started = AtomicBoolean(false)

    @Volatile private var remote: ISourceRuntime? = null
    @Volatile private var pendingRemote: ISourceRuntime? = null
    @Volatile private var linked: IBinder? = null
    @Volatile private var bound = false
    @Volatile private var exitCode = KILLED
    @Volatile private var argsJson: String = "[]"
    @Volatile private var sdkInt: Int = 0

    /** PID of the service process hosting this worker, or 0 before [TachiWorkerListener.onStarted]. */
    @Volatile
    var pid: Int = 0
        private set

    /** Descriptor (large-frame) transfers received so far in this process, for receipts. */
    val descriptorFramesReceived: Long get() = FramePayload.descriptorFramesReceived.get()

    /** Descriptors closed so far in this process, for receipts. */
    val descriptorsClosed: Long get() = FramePayload.descriptorsClosed.get()

    /**
     * Clearable AIDL reply stub + ServiceConnection + DeathRecipient so
     * framework binder refs cannot pin this connection or the JNI listener
     * proxy after exit (KTD23).
     */
    private class Relay(@Volatile var target: TachiWorkerConnection?) :
        ISourceRuntimeReply.Stub(),
        ServiceConnection,
        IBinder.DeathRecipient {
        override fun onStarted(error: String?) {
            target?.let { t -> t.post { t.started(error) } }
        }

        override fun onFrame(frame: FramePayload?) {
            val payload = frame ?: return
            val t = target
            if (t == null) {
                payload.close()
                return
            }
            // Binder thread: hand off; the executor validates and decodes in arrival order.
            t.post {
                val bytes = try {
                    payload.open()
                } catch (e: Exception) {
                    t.listener.onLog("[client] frame failed validation: ${e.message}; ending the worker")
                    t.kill()
                    return@post
                }
                t.listener.onFrame(String(bytes, Charsets.UTF_8))
            }
        }

        override fun onLog(line: String?) {
            target?.let { t -> t.post { t.listener.onLog(line ?: "") } }
        }

        override fun onExit(code: Int) {
            target?.exitCode = code
        }

        override fun binderDied() {
            target?.onGone()
        }

        override fun onServiceConnected(name: ComponentName, service: IBinder) {
            target?.let { t -> t.post { t.open(service) } }
        }

        override fun onServiceDisconnected(name: ComponentName) = Unit

        override fun onBindingDied(name: ComponentName) {
            target?.onGone()
        }

        override fun onNullBinding(name: ComponentName) {
            target?.let { t -> t.post { t.fail("service returned no binder") } }
        }
    }

    private val relay = Relay(this)

    /**
     * Binds the service and starts the worker with [argsJson] (a JSON array of
     * worker arguments). Returns false if this connection was already started.
     */
    fun start(argsJson: String): Boolean {
        if (!started.compareAndSet(false, true)) return false
        this.argsJson = argsJson
        val ok = try {
            appContext.bindService(Intent(appContext, SourceRuntimeService::class.java), relay, Context.BIND_AUTO_CREATE)
        } catch (_: SecurityException) {
            false
        }
        bound = ok
        if (!ok) post { fail("bindService returned false") }
        return true
    }

    /** Sends one frame one-way. Returns false when the worker is not running. */
    fun send(frame: String): Boolean {
        val target = remote ?: return false
        if (exited.get()) return false
        return try {
            FramePayload.fromBytes(frame.toByteArray(Charsets.UTF_8)).use { target.sendFrame(it) }
            true
        } catch (_: RemoteException) {
            false
        } catch (e: IllegalArgumentException) {
            post { listener.onLog("[client] refused to send: ${e.message}") }
            false
        }
    }

    /**
     * Kills the worker's service process by the PID it reported at start.
     * The end is then observed as a binder death ([TachiWorkerListener.onExit]).
     */
    fun kill(): Boolean {
        val target = pid
        if (target <= 0 || target == Process.myPid()) return false
        Process.killProcess(target)
        return true
    }

    /** Unbinds without killing; the service ends its worker when no client is bound. */
    fun close() {
        unbind()
        executor.shutdown()
    }

    private fun open(service: IBinder) {
        if (exited.get()) return
        try {
            linked = service
            service.linkToDeath(relay, 0)
            val proxy = ISourceRuntime.Stub.asInterface(service)
            val info = proxy.hello()
            pid = info[0]
            sdkInt = info[1]
            pendingRemote = proxy
            proxy.openWorker(argsJson, relay)
        } catch (e: RemoteException) {
            fail("worker start failed: ${e.message}")
        }
    }

    private fun started(error: String?) {
        if (exited.get()) return
        if (error != null) {
            fail(error)
            return
        }
        remote = pendingRemote
        listener.onStarted(pid, sdkInt)
    }

    private fun fail(message: String) {
        listener.onStartFailed(message)
        unbind()
        reportExit(START_FAILED)
    }

    private fun onGone() {
        unbind()
        post { reportExit(exitCode) }
    }

    private fun reportExit(code: Int) {
        if (exited.compareAndSet(false, true)) {
            remote = null
            listener.onExit(code)
            relay.target = null
        }
    }

    @Synchronized
    private fun unbind() {
        linked?.let { runCatching { it.unlinkToDeath(relay, 0) } }
        linked = null
        if (bound) {
            bound = false
            runCatching { appContext.unbindService(relay) }
        }
    }

    private fun post(block: () -> Unit) {
        try {
            executor.execute(block)
        } catch (_: RejectedExecutionException) {
            // Closed: callbacks after close are dropped by design.
        }
    }

    companion object {
        /** Exit code reported when the process was killed (no exit code arrived). */
        const val KILLED = 137

        /** Exit code reported when the worker never started. */
        const val START_FAILED = 70
    }
}
