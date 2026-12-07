package mangabackup.tachi.ios;

/**
 * Services implemented by the native dispatcher (`packages/source_runtime_ios/
 * src/source_runtime_ios.c`), bound with {@code RegisterNatives} when the VM
 * starts. No library is loaded: the image refuses JNI library loads from
 * anything but the class library (R18).
 */
public final class IosNatives {
    private IosNatives() {}

    /** Output streams of a worker channel. */
    public static final int STDOUT = 1;
    public static final int STDERR = 2;

    /** Blocks until bytes from Dart arrive for {@code worker}; -1 once its input is closed. */
    public static native int read(long worker, byte[] buffer, int offset, int length);

    /** Hands bytes to Dart (listener callback; never blocks on the Dart isolate). */
    public static native void write(long worker, int stream, byte[] buffer, int offset, int length);
}
