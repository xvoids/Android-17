# Native VNDK 29 RenderScript on macOS ARM64

- `frameworks-rs` at `c950db3b8c410ce7eaed0dcb3afd873241fc8b81`
- `external-llvm` at `da63229963f9c9f0ae304e25b2d7626804692137`
- `external-clang` at `15de91adf9620bdd48369ef8bb90ade214ba187c`
- `external-gemmlowp` at `b4cafeb2bfd12c1aba2560c63034377d1a3b1a43`
- `external-freetype` at `93615c094b6b7a87b751916f79fe8849477d7ca8`

The isolated VNDK graph enables the three Android vendor RenderScript targets
in the PDK probe and routes libRS_internal's libmediandk link to the vendor
LLNDK definition, retaining the actual libmediandk dependency. Native TableGen,
flex and the RenderScript generator build or run on macOS. ARM libRS_internal
explicitly retains __aeabi_uidivmod and __udivmodsi4 from compiler builtins.

Static comparison with the MNG r18 reference reproduced all 661 libRSCpuRef,
674 libRSDriver and 977 libRS_internal dynamic exports and all reference
object sizes. libRSCpuRef had one additional export. The ELF identity, SONAME
and DT_NEEDED sets matched for the three libraries. These are isolated target
builds. Final image production, VINTF and device behavior remain unverified.
