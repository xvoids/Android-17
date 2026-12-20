// Q SDK imports provide both compile-time classes and the corresponding D8
// archive. The Q hiddenapi singleton consumes java.Dependency.DexJar().
package java

import "android/soong/android"

type qSDKImport struct {
	android.ModuleBase
	android.DefaultableModuleBase
	properties struct {
		Classes string
		Dex     string
	}
	classes android.Path
	dex     android.Path
}

var _ Dependency = (*qSDKImport)(nil)

func init() {
	android.RegisterModuleType("k518_q_sdk_import", func() android.Module {
		j := &qSDKImport{}
		j.AddProperties(&j.properties)
		InitJavaModule(j, android.DeviceSupported)
		return j
	})
}

func (j *qSDKImport) GenerateAndroidBuildActions(ctx android.ModuleContext) {
	j.classes = android.PathForModuleSrc(ctx, j.properties.Classes)
	j.dex = android.PathForModuleSrc(ctx, j.properties.Dex)
}

func (j *qSDKImport) HeaderJars() android.Paths                     { return android.Paths{j.classes} }
func (j *qSDKImport) ImplementationJars() android.Paths             { return android.Paths{j.classes} }
func (j *qSDKImport) ResourceJars() android.Paths                   { return nil }
func (j *qSDKImport) ImplementationAndResourcesJars() android.Paths { return android.Paths{j.classes} }
func (j *qSDKImport) DexJar() android.Path                          { return j.dex }
func (j *qSDKImport) AidlIncludeDirs() android.Paths                { return nil }
func (j *qSDKImport) ExportedSdkLibs() []string                     { return nil }
