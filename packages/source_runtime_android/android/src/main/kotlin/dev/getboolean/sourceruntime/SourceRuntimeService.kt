package dev.getboolean.sourceruntime

import android.app.Service
import android.content.Intent
import android.os.Build
import android.os.IBinder
import android.os.Process
import android.util.Log
import android.webkit.WebView
import dev.getboolean.sourceruntime.tachi.FramePayload
import dev.getboolean.sourceruntime.tachi.ISourceRuntime
import dev.getboolean.sourceruntime.tachi.ISourceRuntimeReply
import dev.getboolean.sourceruntime.tachi.WorkerHost
import mangabackup.tachi.android.ServiceWebViews
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * The private `:source_runtime` service process (KTD17).
 *
 * It owns every Tachi package class loader and source call: the shared
 * protocol worker runs here ([WorkerHost], driven by `TachiWorkerConnection`
 * in the app process via [ISourceRuntime]). On every start, before anything
 * touches WebView, the service deletes any leftover WebView data (KTD19/KTD20)
 * and staged artifacts, then applies its data directory suffix.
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

    private val binder = object : ISourceRuntime.Stub() {
        override fun hello(): IntArray = intArrayOf(Process.myPid(), Build.VERSION.SDK_INT)

        override fun openWorker(argsJson: String?, replyTo: ISourceRuntimeReply?) {
            val reply = replyTo ?: return
            // Off the Binder thread: starting may take seconds.
            executor.execute { worker.openAndReport(argsJson ?: "[]", reply) }
        }

        override fun sendFrame(frame: FramePayload?) {
            val payload = frame ?: return
            try {
                worker.onFrame(payload.open())
            } catch (e: Exception) {
                Log.e(TAG, "frame from the app failed validation; ending the worker", e)
                Process.killProcess(Process.myPid())
            }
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
