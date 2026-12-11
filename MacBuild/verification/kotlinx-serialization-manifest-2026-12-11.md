# Kotlin serialization manifest on macOS, 2026-12-11

The incremental native build reached `packages/modules/WebApp/service:WebAppService kotlinc` and failed because the Kotlin serialization processor could not parse the runtime version. The generated manifest contained `Implementation-Version:     closest_version: "v1.8.1"` and the unparsed Gradle source line for `Require-Kotlin-Version`. The AOSP generator used `\s` in sed expressions, which the macOS BSD sed did not treat as whitespace.

`kotlinx-serialization-portable-manifest.patch` uses POSIX `[[:space:]]` and quotes the input filenames. The real source generator then emitted `Implementation-Version: 1.8.1` and `Require-Kotlin-Version: 2.0.0-RC1`. The patch is included in `apply-k518-host-patches`. This verifies parsing on the current macOS and the actual AOSP inputs; the failing WebApp compilation must still be rerun before claiming it is fixed. Full images and clean-clone reproducibility remain unverified.

After preparing SQLite JDBC in its actual source input JAR and regenerating the manifest, the incremental macOS run completed `packages/modules/WebApp/service:WebAppService kotlinc [apex36]` without the former version error. This validates the previously failing action in the reused diagnostic tree; it is not an end-to-end clean-build or runtime test.
