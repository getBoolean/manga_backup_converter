package mangabackup.tachi.ios;

import java.util.concurrent.Executors;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.ScheduledFuture;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicBoolean;
import mangabackup.tachi.protocol.ArtifactRewrite;
import mangabackup.tachi.protocol.DeadlineTimer;
import mangabackup.tachi.protocol.OperationGuard;
import mangabackup.tachi.protocol.PausableDeadline;
import mangabackup.tachi.protocol.WorkerPlatform;

/**
 * The shared worker's iOS platform hooks (U9; KTD11, KTD12).
 *
 * Operations run under a Java {@link PausableDeadline} timer that interrupts
 * the worker thread and runs the cooperative cancel callback (ending OkHttp
 * calls and browser waits) when the deadline expires, pausing across
 * interactive browser challenges.
 */
final class IosPlatform implements WorkerPlatform {
    private static final ScheduledExecutorService TIMERS = Executors.newSingleThreadScheduledExecutor(r -> {
        Thread t = new Thread(r, "srt-ios-deadlines");
        t.setDaemon(true);
        return t;
    });

    private final long deadlineMillis;

    IosPlatform(long deadlineMillis) {
        this.deadlineMillis = deadlineMillis;
    }

    @Override
    public String getName() {
        return "ios";
    }

    @Override
    public Long pid() {
        return null;
    }

    @Override
    public ArtifactRewrite getArtifactRewrite() {
        return null;
    }

    @Override
    public OperationGuard enterOperation(Thread thread, Runnable onExpire) {
        return new PausableDeadline(deadlineMillis, new JavaTimer(thread, onExpire), System::nanoTime);
    }

    private static final class JavaTimer implements DeadlineTimer {
        private final Thread thread;
        private final Runnable onExpire;
        private final AtomicBoolean fired = new AtomicBoolean();
        private ScheduledFuture<?> future;

        JavaTimer(Thread thread, Runnable onExpire) {
            this.thread = thread;
            this.onExpire = onExpire;
        }

        private void trigger() {
            if (!fired.compareAndSet(false, true)) return;
            thread.interrupt();
            onExpire.run();
        }

        @Override
        public synchronized void arm(long ms) {
            fired.set(false);
            future = TIMERS.schedule(this::trigger, Math.max(0L, ms), TimeUnit.MILLISECONDS);
        }

        @Override
        public synchronized boolean disarm() {
            if (future != null) {
                future.cancel(false);
                future = null;
            }
            return fired.get();
        }

        @Override
        public synchronized void fireNow() {
            if (future != null) {
                future.cancel(false);
                future = null;
            }
            TIMERS.execute(this::trigger);
        }
    }
}
