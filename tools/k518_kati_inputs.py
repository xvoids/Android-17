"""Installable DEX inputs identified in Android-aosp_arm.mk for TEST cp2a."""
import hashlib

JAVA_ROOTS = '''
cts/hostsidetests/angle/app/common/src
cts/hostsidetests/multiuser/test-apps/MultiuserApp/src/com/android/os/cts/multiuser/messaging
cts/hostsidetests/inputmethodservice/common/src
cts/hostsidetests/jdwpsecurity/app
frameworks/base/tests/libs-permissions/product/java
frameworks/base/tests/libs-permissions/system_ext/java
external/conscrypt/repackaged/testing/src/main/java
external/conscrypt/repackaged/benchmark-base/src/main/java
external/conscrypt/repackaged/benchmark-android/src/main/java
libcore/luni/src/test/dex_src
cts/hostsidetests/appsecurity/test-apps/EphemeralTestApp/util/src
frameworks/base/core/tests/benchmarks/src
libcore/jsr166-tests/src/test/java
frameworks/base/tools/preload/loadclass
platform_testing/utils/permissions/src
frameworks/base/tools/preload-check/device/src
system/software_defined_vehicle/sdv_gateway/networking/loader_java/src
art/tools/ahat/src/test-dump
art/test/018-stack-overflow/src
art/test/048-reflect-v8/src
'''.split()

# MultiDexContainer consumes MultiDex too.
ART = '''AbstractMethod AllFields DefaultMethods Dex2oatVdexTestDex ErroneousA
ErroneousB ErroneousInit ExceptionHandle Extension1 Extension2 ForClassLoaderA
ForClassLoaderB ForClassLoaderC ForClassLoaderD GetMethodSignature HiddenApi
HiddenApiSignatures HiddenApiStubs IMTA IMTB ImageLayoutA ImageLayoutB
InlinedString Instrumentation Interfaces Lookup Main ManyMethods MethodTypes
MultiDex MultiDexModifiedSecondary MyClass MyClassNatives Nested NonStaticLeafMethods
Packages ProfileTestMultiDex ProtoCompare ProtoCompare2 StaticLeafMethods Statics
StaticsFromCode StringLiterals Transaction XandY'''.split()


def select(sizes):
    prefixes = tuple(root+'/' for root in JAVA_ROOTS+['art/test/'+name for name in ART])
    names = {path for path in sizes if path.endswith('.java') and path.startswith(prefixes)}
    names.update('art/test/'+name+'/main.list' for name in
                 ('MultiDex', 'MultiDexModifiedSecondary', 'ProfileTestMultiDex'))
    data = ''.join(f'{sizes[name]}\t{name}\n' for name in sorted(names)).encode()
    if hashlib.sha256(data).hexdigest() != '07192403f71ae7ec039ab7ed97b2b66816143e802019dc69141dadce124a7366':
        raise ValueError('Unexpected Kati Java inputs')
    return names


def check(tree, sizes, names):
    for name in names:
        path = tree/name
        if path.resolve()!=path or not path.is_file() or path.stat().st_size!=sizes[name]:
            raise ValueError('Missing Kati source '+name)
    print('Verified Kati Java inputs',len(names),sum(sizes[n] for n in names))
