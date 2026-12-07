package mangabackup.tachi.ios;

import java.io.IOException;
import java.lang.classfile.ClassFile;
import java.lang.classfile.ClassModel;
import java.lang.classfile.ClassTransform;
import java.lang.classfile.CodeBuilder;
import java.lang.classfile.CodeElement;
import java.lang.classfile.CodeTransform;
import java.lang.classfile.MethodModel;
import java.lang.classfile.MethodTransform;
import java.lang.constant.ClassDesc;
import java.lang.constant.ConstantDescs;
import java.lang.constant.MethodTypeDesc;
import java.nio.file.Files;
import java.nio.file.Path;

/**
 * Build-time java.base pass for App Store R18 compliance: injects
 * {@code jdk.internal.misc.SourceRunnerNativeGuard.check(fromClass)} at the
 * entry of {@code ClassLoader.loadLibrary(Class, String|File)} so extension
 * code can never load native libraries.
 */
public final class NativeGuardRewriter {
    public static final String VERSION = "ios-native-guard.1";

    private static final ClassDesc NATIVE_GUARD = ClassDesc.of("jdk.internal.misc.SourceRunnerNativeGuard");
    private static final MethodTypeDesc CHECK = MethodTypeDesc.of(ConstantDescs.CD_void, ConstantDescs.CD_Class);

    private NativeGuardRewriter() {}

    public static void main(String[] args) throws IOException {
        if (args.length != 1) {
            System.err.println("usage: NativeGuardRewriter <java.base-dir>");
            System.exit(2);
        }
        Path classFile = Path.of(args[0], "java/lang/ClassLoader.class");
        byte[] input = Files.readAllBytes(classFile);
        int[] guards = new int[1];
        ClassFile cf = ClassFile.of();
        ClassModel model = cf.parse(input);
        byte[] output = cf.transformClass(model, guardTransform(guards));
        Files.write(classFile, output);
        System.out.println("guards=" + guards[0]);
    }

    private static ClassTransform guardTransform(int[] guards) {
        return (cb, ce) -> {
            if (ce instanceof MethodModel mm && mm.code().isPresent()) {
                String name = mm.methodName().stringValue();
                String desc = mm.methodType().stringValue();
                boolean isLoadLibrary = name.equals("loadLibrary")
                        && (desc.equals("(Ljava/lang/Class;Ljava/lang/String;)Ljdk/internal/loader/NativeLibrary;")
                        || desc.equals("(Ljava/lang/Class;Ljava/io/File;)Ljdk/internal/loader/NativeLibrary;"));
                if (isLoadLibrary) {
                    cb.transformMethod(mm, MethodTransform.transformingCode(new CodeTransform() {
                        @Override
                        public void atStart(CodeBuilder b) {
                            b.aload(0);
                            b.invokestatic(NATIVE_GUARD, "check", CHECK);
                            guards[0]++;
                        }

                        @Override
                        public void accept(CodeBuilder b, CodeElement e) {
                            b.with(e);
                        }
                    }));
                    return;
                }
            }
            cb.with(ce);
        };
    }
}
