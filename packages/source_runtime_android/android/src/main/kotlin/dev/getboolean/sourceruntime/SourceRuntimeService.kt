package dev.getboolean.sourceruntime

import android.app.Service
import android.content.Intent
import android.os.Binder
import android.os.Build
import android.os.IBinder
import android.os.Parcel
import android.os.Process
import android.util.Log
import android.webkit.WebView
import dev.getboolean.sourceruntime.tachi.FrameTransport
import dev.getboolean.sourceruntime.tachi.RuntimeCodes
import dev.getboolean.sourceruntime.tachi.WorkerHost
import mangabackup.tachi.android.ServiceWebViews
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * The private `:source_runtime` service process (KTD17).
 *
 * It owns every Tachi package class loader and source call: the shared
 * protocol worker runs here ([WorkerHost], driven by `TachiWorkerConnection`
 * in the app process). On every start, before anything touches WebView, the
 * service deletes the WebView data an earlier (possibly killed) instance left
 * behind (KTD19/KTD20) and any artifacts it had staged, then applies its data
 * directory suffix.
 */
class SourceRuntimeService : Service() {
    private lateinit var executor: ExecutorService
    private lateinit var worker: WorkerHost

    override fun onCreate() {
        super.onCreate()
        if (!dataDirectorySuffixApplied) {
            ServiceWebViews.wipeDataDirectories(applicationContext)
            WebView.setDataDirectorySuffix(WEBVIEW_DATA_SUFFIX)
            dataDirectorySuffixApplied = true
        }
        worker = WorkerHost(applicationContext)
        worker.runtime.staging.clear()
        executor = Executors.newCachedThreadPool { runnable ->
            Thread(runnable, "source-runtime-call").apply { isDaemon = true }
        }
        Log.i(TAG, "created pid=${Process.myPid()} sdk=${Build.VERSION.SDK_INT} suffix=$dataDirectorySuffixApplied")
    }

    override fun onBind(intent: Intent): IBinder = binder

    override fun onUnbind(intent: Intent): Boolean {
        if (worker.isOpen) {
            Log.i(TAG, "last client unbound with a worker running; ending the process")
            Process.killProcess(Process.myPid())
        }
        return false
    }

    override fun onDestroy() {
        executor.shutdownNow()
        super.onDestroy()
    }

    private val binder = object : Binder() {
        override fun onTransact(code: Int, data: Parcel, reply: Parcel?, flags: Int): Boolean {
            when (code) {
                RuntimeCodes.HELLO -> {
                    data.enforceInterface(RuntimeCodes.DESCRIPTOR)
                    reply?.writeNoException()
                    reply?.writeInt(Process.myPid())
                    reply?.writeInt(Build.VERSION.SDK_INT)
                    return true
                }
                RuntimeCodes.WORKER_OPEN -> {
                    data.enforceInterface(RuntimeCodes.DESCRIPTOR)
                    val args = data.readString() ?: "[]"
                    val replyTo = data.readStrongBinder() ?: return true
                    // Off the Binder thread: starting may take seconds.
                    executor.execute { worker.openAndReport(args, replyTo) }
                    return true
                }
                RuntimeCodes.WORKER_FRAME_IN -> {
                    data.enforceInterface(RuntimeCodes.DESCRIPTOR)
                    val received = try {
                        FrameTransport.read(data)
                    } catch (e: Exception) {
                        Log.w(TAG, "dropped a malformed frame transfer: ${e.message}")
                        return true
                    }
                    try {
                        worker.onFrame(received.open())
                    } catch (e: Exception) {
                        Log.e(TAG, "frame from the app failed validation; ending the worker", e)
                        Process.killProcess(Process.myPid())
                    }
                    return true
                }
            }
            return super.onTransact(code, data, reply, flags)
        }
    }

    companion object {
        private const val TAG = "SourceRuntimeService"
        const val WEBVIEW_DATA_SUFFIX = "source_runtime"

        @Volatile
        var dataDirectorySuffixApplied = false
            private set
    }
}
