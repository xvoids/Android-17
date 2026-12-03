ifeq ($(HOST_OS),darwin)
darwin_clang_resource_dir := $(shell xcrun clang -print-resource-dir)
HOST_LIBPROFILE_RT := $(darwin_clang_resource_dir)/lib/darwin/libclang_rt.profile_osx.a
HOST_LIBCRT_BUILTINS := $(darwin_clang_resource_dir)/lib/darwin/libclang_rt.osx.a
endif
