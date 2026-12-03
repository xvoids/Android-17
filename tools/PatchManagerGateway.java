import java.io.BufferedInputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;

import org.jf.dexlib2.Opcode;
import org.jf.dexlib2.builder.MutableMethodImplementation;
import org.jf.dexlib2.builder.instruction.BuilderInstruction22c;
import org.jf.dexlib2.builder.instruction.BuilderInstruction35c;
import org.jf.dexlib2.dexbacked.DexBackedDexFile;
import org.jf.dexlib2.iface.ClassDef;
import org.jf.dexlib2.iface.Method;
import org.jf.dexlib2.iface.instruction.FiveRegisterInstruction;
import org.jf.dexlib2.iface.instruction.Instruction;
import org.jf.dexlib2.iface.instruction.NarrowLiteralInstruction;
import org.jf.dexlib2.iface.instruction.ReferenceInstruction;
import org.jf.dexlib2.iface.instruction.TwoRegisterInstruction;
import org.jf.dexlib2.iface.reference.FieldReference;
import org.jf.dexlib2.iface.reference.MethodReference;
import org.jf.dexlib2.immutable.ImmutableClassDef;
import org.jf.dexlib2.immutable.ImmutableMethod;
import org.jf.dexlib2.immutable.reference.ImmutableFieldReference;
import org.jf.dexlib2.immutable.reference.ImmutableMethodReference;
import org.jf.dexlib2.writer.io.FileDataStore;
import org.jf.dexlib2.writer.pool.DexPool;

/** Injects the same gateway registration as the source patch into a pinned K518 pilot. */
final class PatchManagerGateway {
    private static final String SYSTEM_SERVER = "Lcom/android/server/SystemServer;";
    private static final String SERVICE_MANAGER = "Lcom/android/server/SystemServiceManager;";
    private static final String CONTEXT = "Landroid/content/Context;";
    private static final String GATEWAY = "Lcom/android/server/K518ManagerGateway;";
    private static final String TIMING = "Lcom/android/server/utils/TimingsTraceAndSlog;";
    private static int patched;

    public static void main(String[] args) throws Exception {
        if (args.length != 2) throw new IllegalArgumentException("Expected input and output DEX");
        DexBackedDexFile original;
        try (var in = new BufferedInputStream(Files.newInputStream(Path.of(args[0])))) {
            original = DexBackedDexFile.fromInputStream(null, in);
        }
        var pool = new DexPool(original.getOpcodes());
        for (ClassDef type : original.getClasses()) {
            if (GATEWAY.equals(type.getType())) throw new IllegalStateException("Gateway already present");
            pool.internClass(SYSTEM_SERVER.equals(type.getType()) ? patch(type) : type);
        }
        if (patched != 1) throw new IllegalStateException("Expected exactly one boot phase 600");
        var output = new FileDataStore(Path.of(args[1]).toFile());
        try {
            pool.writeTo(output);
        } finally {
            output.close();
        }
    }

    private static ClassDef patch(ClassDef type) {
        var methods = new ArrayList<Method>();
        for (Method method : type.getMethods()) {
            methods.add(method.getImplementation() != null
                    && method.getName().startsWith("lambda$startOtherServices$") ? patch(method) : method);
        }
        return new ImmutableClassDef(type.getType(), type.getAccessFlags(), type.getSuperclass(),
                type.getInterfaces(), type.getSourceFile(), type.getAnnotations(), type.getFields(),
                methods);
    }

    private static Method patch(Method method) {
        var insns = new ArrayList<Instruction>();
        method.getImplementation().getInstructions().forEach(insns::add);
        for (int i = 2; i < insns.size(); i++) {
            if (!(insns.get(i) instanceof ReferenceInstruction invocation)
                    || !(invocation.getReference() instanceof MethodReference ref)
                    || insns.get(i).getOpcode() != Opcode.INVOKE_VIRTUAL
                    || !SERVICE_MANAGER.equals(ref.getDefiningClass())
                    || !"startBootPhase".equals(ref.getName())
                    || !"V".equals(ref.getReturnType())
                    || !List.of(TIMING, "I").equals(ref.getParameterTypes())
                    || !(insns.get(i - 1) instanceof NarrowLiteralInstruction phase)
                    || phase.getNarrowLiteral() != 600) continue;
            if (!(insns.get(i - 2) instanceof ReferenceInstruction field)
                    || !(field.getReference() instanceof FieldReference member)
                    || insns.get(i - 2).getOpcode() != Opcode.IGET_OBJECT
                    || !SYSTEM_SERVER.equals(member.getDefiningClass())
                    || !"mSystemServiceManager".equals(member.getName())
                    || !SERVICE_MANAGER.equals(member.getType())
                    || !(insns.get(i - 2) instanceof TwoRegisterInstruction read)
                    || !(insns.get(i) instanceof FiveRegisterInstruction call)
                    || read.getRegisterA() != call.getRegisterC()) {
                throw new IllegalStateException("Unexpected system service manager register");
            }

            var body = new MutableMethodImplementation(method.getImplementation());
            int at = i - 2;
            int scratch = read.getRegisterA(); // The original iget overwrites it immediately.
            int receiver = read.getRegisterB();
            // Replace the first instruction to preserve any branch targeting that position.
            body.replaceInstruction(at, new BuilderInstruction22c(Opcode.IGET_OBJECT, scratch,
                    receiver, new ImmutableFieldReference(SYSTEM_SERVER, "mSystemContext", CONTEXT)));
            body.addInstruction(at + 1, new BuilderInstruction35c(Opcode.INVOKE_STATIC,
                    1, scratch, 0, 0, 0, 0,
                    new ImmutableMethodReference(GATEWAY, "registerOnBoot", List.of(CONTEXT), "V")));
            body.addInstruction(at + 2, new BuilderInstruction22c(Opcode.IGET_OBJECT,
                    scratch, receiver, member));
            patched++;
            return new ImmutableMethod(method.getDefiningClass(), method.getName(),
                    method.getParameters(), method.getReturnType(), method.getAccessFlags(),
                    method.getAnnotations(), method.getHiddenApiRestrictions(), body);
        }
        return method;
    }
}
