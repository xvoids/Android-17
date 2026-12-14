package config

import (
	"strings"

	"android/soong/android"
)

// Apple Silicon first shipped with macOS 11. Keep Intel's deployment target
// separate so explicit Intel host variants continue using their original flags.
type toolchainDarwinArm64 struct {
	toolchainDarwin
}

func (toolchainDarwinArm64) Name() string          { return "arm64" }
func (toolchainDarwinArm64) ClangTriple() string   { return "arm64-apple-darwin" }
func (toolchainDarwinArm64) YasmFlags() string     { return "" }
func (toolchainDarwinArm64) ClangCflags() string   { return "${config.DarwinArm64ClangCflags}" }
func (toolchainDarwinArm64) ClangLdflags() string  { return "${config.DarwinArm64ClangLdflags}" }
func (toolchainDarwinArm64) ClangLldflags() string { return "${config.DarwinArm64ClangLldflags}" }

func init() {
	flags := func(list []string) string {
		return strings.Replace(strings.Join(list, " "), "${macMinVersion}", "11.0", -1)
	}
	pctx.StaticVariable("DarwinArm64ClangCflags", flags(darwinClangCflags))
	pctx.StaticVariable("DarwinArm64ClangLdflags", flags(darwinClangLdflags))
	pctx.StaticVariable("DarwinArm64ClangLldflags", flags(darwinClangLldflags))
	registerToolchainFactory(android.Darwin, android.Arm64, func(android.Arch) Toolchain {
		return &toolchainDarwinArm64{}
	})
}
