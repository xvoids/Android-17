# MNG r18 clean native host bootstrap

The clean diagnostic run downloaded and verified all 40 parts (21,085,945,415 bytes). Stage 2 exited after 5,147 seconds when Homebrew's Automake metadata provided only the universal `all` bottle on macOS ARM64. Commit `2ea7e1fb3bc16070dfccd7945b7b29209042b9d9` adds selection of `all` when the native macOS bottle key is absent. Registry URL and SHA-256 verification still apply.

The host-tool closure was fetched and assembled from an empty directory on the same case-sensitive APFS build volume. Automake 1.20 selected `all` and matched SHA-256 `1636f55e252110709cdfae205bc45824a69471146dc1984b93f255db795a74a3`. Its hardlink entries extracted correctly on APFS.

The Tablet Client installer was then rebuilt in an empty output directory using the source, verified package, SDK, JDK and NDK retained from the interrupted run. For MNG `c16db4e2af34b27afdffe38fe3bea816c13ba2d2`, the rebuilt installer matched the expected SHA-256 `4c996446cca37bd4174c1654f226015b00d838f471f86bd79c3bdf8f511b89d5`. This is a resumed stage check. Full clean firmware assembly and hardware acceptance remain pending.
