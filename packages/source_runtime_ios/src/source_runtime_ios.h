// Native dispatcher for the embedded iOS JVM (KTD11/KTD23) and minimal UIKit
// view/sheet presentation helpers for WKWebViewBrowserPort.
//
// Dart calls these functions through FFIgen bindings. Every call returns
// promptly: VM creation and worker loops run on threads owned by this
// dispatcher and report completion through callbacks registered as
// NativeCallable.listener. No platform channel is involved.

#ifndef SOURCE_RUNTIME_IOS_H
#define SOURCE_RUNTIME_IOS_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#define SRT_EXPORT __attribute__((visibility("default"))) __attribute__((used))

// Event status codes.
#define SRT_STATUS_OK 0              // operation returned normally
#define SRT_STATUS_JAVA_EXCEPTION 1  // operation threw (deadline not involved)
#define SRT_STATUS_DEADLINE 2        // operation was stopped by its deadline
#define SRT_STATUS_RUNTIME_ERROR 3   // VM or dispatcher failure

// Return codes for synchronous calls.
#define SRT_OK 0
#define SRT_ERR_NOT_LINKED -1        // built without the JVM archive
#define SRT_ERR_STATE -2             // wrong runtime state for this call
#define SRT_ERR_THREAD -3            // could not create an owned thread
#define SRT_ERR_ARGUMENT -4

// Event callback. `payload` is a heap-allocated UTF-8 JSON object owned by
// the receiver, who must release it with srt_free. Job id 0 is the runtime
// start event.
typedef void (*srt_event_callback)(int64_t job_id, int32_t status, char *payload);

// 1 when the JVM archive is linked into this library, 0 otherwise.
SRT_EXPORT int32_t srt_runtime_linked(void);

// 0 not started, 1 starting, 2 ready, 3 failed.
SRT_EXPORT int32_t srt_runtime_state(void);

// Creates the single process-lifetime VM on an owned thread. `java_home` is
// the bundled modular runtime image; `options` are JavaVMOption strings.
// Completion is reported as job 0. May be called once per process.
SRT_EXPORT int32_t srt_runtime_start(const char *java_home,
                                     const char *const *options,
                                     int32_t option_count,
                                     srt_event_callback callback);

// Sets the Zero back-edge safepoint poll switch (patch 0004). Returns the
// previous value, or SRT_ERR_NOT_LINKED.
SRT_EXPORT int32_t srt_set_backedge_poll(int32_t enabled);

// Live JNI global references created by the dispatcher.
SRT_EXPORT int64_t srt_global_ref_count(void);

SRT_EXPORT void srt_free(void *pointer);

// ---------------------------------------------------------------------------
// In-VM Tachi worker channels (U9). The shared Tachi worker
// (mangabackup.tachi.ios.IosWorkerHost) runs inside the VM on a dispatcher-
// owned thread and speaks the source worker protocol over a byte channel:
// Dart writes with srt_worker_write; the worker's output arrives through the
// stream callback.

// Stream ids passed to the stream callback.
#define SRT_STREAM_STDOUT 1
#define SRT_STREAM_STDERR 2
#define SRT_STREAM_EXIT 3            // `data` is NULL, `length` is the exit code

// Receives worker output. `data` is heap memory owned by the receiver, who
// must release it with srt_free. Called on arbitrary threads; register a
// NativeCallable.listener.
typedef void (*srt_stream_callback)(int64_t worker_id, int32_t stream, uint8_t *data, int64_t length);

// Sets the stream callback (once, before the first worker starts).
SRT_EXPORT int32_t srt_worker_set_callback(srt_stream_callback callback);

// Starts a worker with `options` (IosWorkerHost's key=value lines) on a new
// owned thread. `worker_id` must be positive and unused.
SRT_EXPORT int32_t srt_worker_start(int64_t worker_id, const char *options);

// Queues bytes for the worker's input. Never blocks on Java.
SRT_EXPORT int32_t srt_worker_write(int64_t worker_id, const uint8_t *data, int64_t length);

// Closes the worker's input: its run loop sees end of input and returns.
SRT_EXPORT int32_t srt_worker_close_input(int64_t worker_id);

// Closes the input and fires every armed deadline of the worker at once, so
// rewritten code stops at its next back-edge and host waits end. The VM is
// never destroyed; there is no thread termination.
SRT_EXPORT int32_t srt_worker_kill(int64_t worker_id);

// Workers whose run loop has not returned.
SRT_EXPORT int64_t srt_worker_count(void);

// Operation deadlines currently armed (IosNatives.arm without disarm).
SRT_EXPORT int64_t srt_armed_deadlines(void);

// Deadlines that have fired since start (diagnostics).
SRT_EXPORT int64_t srt_fired_deadlines(void);

// Images loaded in the process (dyld); used to prove that no extension
// native code was loaded (R18).
SRT_EXPORT int64_t srt_loaded_image_count(void);

// ---------------------------------------------------------------------------
// WKWebView bridge for WKWebViewBrowserPort (platform thread only).
// Reuses srt_event_callback; callers release non-NULL payloads with srt_free.

#define SRT_WK_EVENT_COMMIT 1
#define SRT_WK_EVENT_FINISH 2
#define SRT_WK_EVENT_FAIL 3
#define SRT_WK_EVENT_SCHEME_REFUSED 4
#define SRT_WK_EVENT_TERMINATED 5
#define SRT_WK_EVENT_MESSAGE 6
#define SRT_WK_EVENT_DISMISSED 7

SRT_EXPORT void srt_wk_set_callbacks(srt_event_callback on_event, srt_event_callback on_op);
SRT_EXPORT void srt_wk_compile_rules(int64_t op_id, const char *identifier, const char *rules_json);
SRT_EXPORT void srt_wk_release_rules(int64_t rule_id);
SRT_EXPORT int32_t srt_wk_create(int64_t session_id,
                                 const char *user_agent,
                                 int32_t inspectable,
                                 int64_t rule_id,
                                 const char *bridge_name);
SRT_EXPORT int64_t srt_wk_load_url(int64_t session_id, const char *url, const char *headers_json);
SRT_EXPORT int64_t srt_wk_load_data(int64_t session_id, const char *html, const char *base_url);
SRT_EXPORT void srt_wk_stop(int64_t session_id);
SRT_EXPORT void srt_wk_evaluate(int64_t session_id, int64_t op_id, const char *body, const char *script_arg);
SRT_EXPORT void srt_wk_set_user_script(int64_t session_id, const char *source);
SRT_EXPORT void srt_wk_get_cookies(int64_t session_id, int64_t op_id);
SRT_EXPORT void srt_wk_set_cookie(int64_t session_id, int64_t op_id, const char *cookie_json);
SRT_EXPORT void srt_wk_set_user_agent(int64_t session_id, const char *user_agent);
SRT_EXPORT int32_t srt_wk_present(int64_t session_id);
SRT_EXPORT void srt_wk_dismiss(int64_t session_id);
SRT_EXPORT void srt_wk_close(int64_t session_id, int64_t op_id, int32_t delete_storage);

#ifdef __cplusplus
}
#endif

#endif  // SOURCE_RUNTIME_IOS_H
