# Native Android Q aidl-cpp reproduction

Android Q AIDL revision: `39054a60696b2994efe5788eef5f208736994de0`. Both independently built Mach-O ARM64 generators produced byte-identical C++ and headers from the Q IGraphicBufferSource.aidl. Relative output paths and SHA-256 follow.

    d1f28d5158d1808018a5801363a4da86fb87e9379f79479a44a1fda1977070ec  ./cpp/IGraphicBufferSource.cpp
    42bd6f7c525fe917d19f22bf67ef91e5a42d86a424200634cc4a3043f0be4fc5  ./headers/android/BnGraphicBufferSource.h
    3b9a42feacc8389107e7bc9be476bae765f2538a665885281a59e674985dc4f2  ./headers/android/BpGraphicBufferSource.h
    51928171f5f99c614b3c3b86dd813167939fbc996a70ea11403793a4f89ace06  ./headers/android/IGraphicBufferSource.h
