#!/usr/bin/env python3
"""Generates a clean, valid native SONORA.xcodeproj for Xcode 15+/16+."""

import hashlib
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PROJ_DIR = os.path.join(ROOT, "SONORA.xcodeproj")
os.makedirs(PROJ_DIR, exist_ok=True)


def uid(seed: str) -> str:
    return hashlib.sha1(seed.encode("utf-8")).hexdigest()[:24].upper()


app_swift_files = [
    "Sources/SonoraApp/SonoraApp.swift",
    "Sources/SonoraApp/Models/DSPParameters.swift",
    "Sources/SonoraApp/Models/PresetsLibrary.swift",
    "Sources/SonoraApp/Models/AudioDeviceModel.swift",
    "Sources/SonoraApp/Audio/CoreAudioDeviceManager.swift",
    "Sources/SonoraApp/Audio/SystemAudioTapEngine.swift",
    "Sources/SonoraApp/Audio/VirtualDriverBridgeEngine.swift",
    "Sources/SonoraApp/Audio/InAppStudioEngine.swift",
    "Sources/SonoraApp/Audio/AudioEngineController.swift",
    "Sources/SonoraApp/Audio/LaunchAtLoginManager.swift",
    "Sources/SonoraApp/Theme/SonoraTheme.swift",
    "Sources/SonoraApp/Theme/SonoraLogoView.swift",
    "Sources/SonoraApp/Components/AnimatedToggle.swift",
    "Sources/SonoraApp/Components/PrecisionSlider.swift",
    "Sources/SonoraApp/Components/LevelMeterView.swift",
    "Sources/SonoraApp/Components/StudioTransportBar.swift",
    "Sources/SonoraApp/Views/SpectrumVisualizerView.swift",
    "Sources/SonoraApp/Views/OverviewStageView.swift",
    "Sources/SonoraApp/Views/BassBoostView.swift",
    "Sources/SonoraApp/Views/EqualizerView.swift",
    "Sources/SonoraApp/Views/DynamicsView.swift",
    "Sources/SonoraApp/Views/EffectsView.swift",
    "Sources/SonoraApp/Views/SoundModesView.swift",
    "Sources/SonoraApp/Views/AudioRoutingSettingsView.swift",
    "Sources/SonoraApp/Views/MainShellView.swift",
    "Sources/SonoraApp/Views/MenuBarPopoverView.swift",
]

dsp_files = [
    "Sources/CSonoraDSP/SonoraDSPKernel.cpp",
    "Sources/CSonoraDSP/include/SonoraDSP.h",
    "Sources/CSonoraDSP/include/module.modulemap",
]

driver_files = [
    "Driver/SonoraVirtualAudio.c",
    "Driver/Info.plist",
    "Driver/install_driver.sh",
    "Driver/uninstall_driver.sh",
]

test_files = [
    "Tests/SonoraDSPTests/SonoraDSPTests.swift",
]

extra_files = [
    "Sources/SonoraApp/Info.plist",
    "Package.swift",
    "build.sh",
    "README.md",
]

all_files = app_swift_files + dsp_files + driver_files + test_files + extra_files


def file_type(path: str) -> str:
    if path.endswith(".swift"):
        return "sourcecode.swift"
    if path.endswith(".cpp"):
        return "sourcecode.cpp.cpp"
    if path.endswith(".c"):
        return "sourcecode.c.c"
    if path.endswith(".h"):
        return "sourcecode.c.h"
    if path.endswith(".plist"):
        return "text.plist.xml"
    if path.endswith(".sh"):
        return "text.script.sh"
    if path.endswith(".md"):
        return "net.daringfireball.markdown"
    return "text"


# Core IDs
ID_PROJECT = uid("PROJECT_ROOT")
ID_MAIN_GROUP = uid("GROUP_MAIN")
ID_PRODUCTS_GROUP = uid("GROUP_PRODUCTS")
ID_APP_GROUP = uid("GROUP_APP")
ID_DSP_GROUP = uid("GROUP_DSP")
ID_DRIVER_GROUP = uid("GROUP_DRIVER")
ID_TESTS_GROUP = uid("GROUP_TESTS")
ID_FRAMEWORKS_GROUP = uid("GROUP_FRAMEWORKS")

ID_APP_PRODUCT = uid("PRODUCT_SONORA_APP")
ID_DRIVER_PRODUCT = uid("PRODUCT_SONORA_DRIVER")
ID_TEST_PRODUCT = uid("PRODUCT_SONORA_TESTS")

ID_APP_TARGET = uid("TARGET_SONORA_APP")
ID_DRIVER_TARGET = uid("TARGET_SONORA_DRIVER")
ID_TEST_TARGET = uid("TARGET_SONORA_TESTS")

ID_APP_SOURCES_PHASE = uid("PHASE_APP_SOURCES")
ID_APP_FRAMEWORKS_PHASE = uid("PHASE_APP_FRAMEWORKS")
ID_APP_RESOURCES_PHASE = uid("PHASE_APP_RESOURCES")

ID_DRIVER_SOURCES_PHASE = uid("PHASE_DRIVER_SOURCES")
ID_DRIVER_FRAMEWORKS_PHASE = uid("PHASE_DRIVER_FRAMEWORKS")

ID_TEST_SOURCES_PHASE = uid("PHASE_TEST_SOURCES")
ID_TEST_FRAMEWORKS_PHASE = uid("PHASE_TEST_FRAMEWORKS")

ID_PROJ_CONFIG_LIST = uid("CFGLIST_PROJECT")
ID_PROJ_DEBUG = uid("CFG_PROJECT_DEBUG")
ID_PROJ_RELEASE = uid("CFG_PROJECT_RELEASE")

ID_APP_CONFIG_LIST = uid("CFGLIST_APP")
ID_APP_DEBUG = uid("CFG_APP_DEBUG")
ID_APP_RELEASE = uid("CFG_APP_RELEASE")

ID_DRIVER_CONFIG_LIST = uid("CFGLIST_DRIVER")
ID_DRIVER_DEBUG = uid("CFG_DRIVER_DEBUG")
ID_DRIVER_RELEASE = uid("CFG_DRIVER_RELEASE")

ID_TEST_CONFIG_LIST = uid("CFGLIST_TEST")
ID_TEST_DEBUG = uid("CFG_TEST_DEBUG")
ID_TEST_RELEASE = uid("CFG_TEST_RELEASE")

frameworks = [
    "SwiftUI",
    "AppKit",
    "AVFoundation",
    "CoreAudio",
    "AudioToolbox",
    "Accelerate",
    "ServiceManagement",
    "CoreFoundation",
]

build_file_lines = []
file_ref_lines = []

for path in all_files:
    fid = uid("FREF:" + path)
    name = os.path.basename(path)
    file_ref_lines.append(
        f'\t\t{fid} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = {file_type(path)}; name = "{name}"; path = "{path}"; sourceTree = "<group>"; }};'
    )

# Product references
file_ref_lines.append(
    f'\t\t{ID_APP_PRODUCT} /* SONORA.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = SONORA.app; sourceTree = BUILT_PRODUCTS_DIR; }};'
)
file_ref_lines.append(
    f'\t\t{ID_DRIVER_PRODUCT} /* SonoraVirtualAudio.driver */ = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = SonoraVirtualAudio.driver; sourceTree = BUILT_PRODUCTS_DIR; }};'
)
file_ref_lines.append(
    f'\t\t{ID_TEST_PRODUCT} /* SonoraDSPTests.xctest */ = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = SonoraDSPTests.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};'
)

# Framework references
for fw in frameworks:
    fid = uid("FWREF:" + fw)
    file_ref_lines.append(
        f'\t\t{fid} /* {fw}.framework */ = {{isa = PBXFileReference; lastKnownFileType = wrapper.framework; name = {fw}.framework; path = System/Library/Frameworks/{fw}.framework; sourceTree = SDKROOT; }};'
    )

app_build_sources = []
for path in app_swift_files + ["Sources/CSonoraDSP/SonoraDSPKernel.cpp"]:
    bfid = uid("BF_APP:" + path)
    fid = uid("FREF:" + path)
    name = os.path.basename(path)
    build_file_lines.append(f'\t\t{bfid} /* {name} in Sources */ = {{isa = PBXBuildFile; fileRef = {fid} /* {name} */; }};')
    app_build_sources.append((bfid, name))

app_build_frameworks = []
for fw in ["SwiftUI", "AppKit", "AVFoundation", "CoreAudio", "AudioToolbox", "Accelerate", "ServiceManagement"]:
    bfid = uid("BF_APP_FW:" + fw)
    fid = uid("FWREF:" + fw)
    build_file_lines.append(f'\t\t{bfid} /* {fw}.framework in Frameworks */ = {{isa = PBXBuildFile; fileRef = {fid} /* {fw}.framework */; }};')
    app_build_frameworks.append((bfid, f"{fw}.framework"))

driver_build_sources = []
for path in ["Driver/SonoraVirtualAudio.c"]:
    bfid = uid("BF_DRV:" + path)
    fid = uid("FREF:" + path)
    name = os.path.basename(path)
    build_file_lines.append(f'\t\t{bfid} /* {name} in Sources */ = {{isa = PBXBuildFile; fileRef = {fid} /* {name} */; }};')
    driver_build_sources.append((bfid, name))

driver_build_frameworks = []
for fw in ["CoreFoundation", "CoreAudio"]:
    bfid = uid("BF_DRV_FW:" + fw)
    fid = uid("FWREF:" + fw)
    build_file_lines.append(f'\t\t{bfid} /* {fw}.framework in Frameworks */ = {{isa = PBXBuildFile; fileRef = {fid} /* {fw}.framework */; }};')
    driver_build_frameworks.append((bfid, f"{fw}.framework"))

test_build_sources = []
for path in test_files + ["Sources/CSonoraDSP/SonoraDSPKernel.cpp"]:
    bfid = uid("BF_TST:" + path)
    fid = uid("FREF:" + path)
    name = os.path.basename(path)
    build_file_lines.append(f'\t\t{bfid} /* {name} in Sources */ = {{isa = PBXBuildFile; fileRef = {fid} /* {name} */; }};')
    test_build_sources.append((bfid, name))

test_build_frameworks = []
for fw in ["Accelerate"]:
    bfid = uid("BF_TST_FW:" + fw)
    fid = uid("FWREF:" + fw)
    build_file_lines.append(f'\t\t{bfid} /* {fw}.framework in Frameworks */ = {{isa = PBXBuildFile; fileRef = {fid} /* {fw}.framework */; }};')
    test_build_frameworks.append((bfid, f"{fw}.framework"))


def fmt_refs(paths):
    return "\n".join(f'\t\t\t\t{uid("FREF:" + p)} /* {os.path.basename(p)} */,' for p in paths)


def fmt_build_files(items):
    return "\n".join(f'\t\t\t\t{bfid} /* {name} */,' for bfid, name in items)


build_files_block = "\n".join(build_file_lines)
file_refs_block = "\n".join(file_ref_lines)
frameworks_group_children = "\n".join(
    f'\t\t\t\t{uid("FWREF:" + fw)} /* {fw}.framework */,' for fw in frameworks
)

pbxproj = f"""// !$*UTF8*$!
{{
	archiveVersion = 1;
	classes = {{
	}};
	objectVersion = 56;
	objects = {{

/* Begin PBXBuildFile section */
{build_files_block}
/* End PBXBuildFile section */

/* Begin PBXFileReference section */
{file_refs_block}
/* End PBXFileReference section */

/* Begin PBXFrameworksBuildPhase section */
		{ID_APP_FRAMEWORKS_PHASE} /* Frameworks */ = {{
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
{fmt_build_files(app_build_frameworks)}
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{ID_DRIVER_FRAMEWORKS_PHASE} /* Frameworks */ = {{
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
{fmt_build_files(driver_build_frameworks)}
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{ID_TEST_FRAMEWORKS_PHASE} /* Frameworks */ = {{
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
{fmt_build_files(test_build_frameworks)}
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
		{ID_MAIN_GROUP} = {{
			isa = PBXGroup;
			children = (
				{ID_APP_GROUP} /* SonoraApp */,
				{ID_DSP_GROUP} /* CSonoraDSP */,
				{ID_DRIVER_GROUP} /* Driver */,
				{ID_TESTS_GROUP} /* Tests */,
				{uid("FREF:Package.swift")} /* Package.swift */,
				{uid("FREF:build.sh")} /* build.sh */,
				{uid("FREF:README.md")} /* README.md */,
				{ID_FRAMEWORKS_GROUP} /* Frameworks */,
				{ID_PRODUCTS_GROUP} /* Products */,
			);
			sourceTree = "<group>";
		}};
		{ID_APP_GROUP} /* SonoraApp */ = {{
			isa = PBXGroup;
			children = (
{fmt_refs(app_swift_files + ["Sources/SonoraApp/Info.plist"])}
			);
			name = SonoraApp;
			sourceTree = "<group>";
		}};
		{ID_DSP_GROUP} /* CSonoraDSP */ = {{
			isa = PBXGroup;
			children = (
{fmt_refs(dsp_files)}
			);
			name = CSonoraDSP;
			sourceTree = "<group>";
		}};
		{ID_DRIVER_GROUP} /* Driver */ = {{
			isa = PBXGroup;
			children = (
{fmt_refs(driver_files)}
			);
			name = Driver;
			sourceTree = "<group>";
		}};
		{ID_TESTS_GROUP} /* Tests */ = {{
			isa = PBXGroup;
			children = (
{fmt_refs(test_files)}
			);
			name = Tests;
			sourceTree = "<group>";
		}};
		{ID_FRAMEWORKS_GROUP} /* Frameworks */ = {{
			isa = PBXGroup;
			children = (
{frameworks_group_children}
			);
			name = Frameworks;
			sourceTree = "<group>";
		}};
		{ID_PRODUCTS_GROUP} /* Products */ = {{
			isa = PBXGroup;
			children = (
				{ID_APP_PRODUCT} /* SONORA.app */,
				{ID_DRIVER_PRODUCT} /* SonoraVirtualAudio.driver */,
				{ID_TEST_PRODUCT} /* SonoraDSPTests.xctest */,
			);
			name = Products;
			sourceTree = "<group>";
		}};
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
		{ID_APP_TARGET} /* SONORA */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {ID_APP_CONFIG_LIST} /* Build configuration list for PBXNativeTarget "SONORA" */;
			buildPhases = (
				{ID_APP_SOURCES_PHASE} /* Sources */,
				{ID_APP_FRAMEWORKS_PHASE} /* Frameworks */,
				{ID_APP_RESOURCES_PHASE} /* Resources */,
			);
			buildRules = (
			);
			dependencies = (
			);
			name = SONORA;
			productName = SONORA;
			productReference = {ID_APP_PRODUCT} /* SONORA.app */;
			productType = "com.apple.product-type.application";
		}};
		{ID_DRIVER_TARGET} /* SonoraVirtualAudio */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {ID_DRIVER_CONFIG_LIST} /* Build configuration list for PBXNativeTarget "SonoraVirtualAudio" */;
			buildPhases = (
				{ID_DRIVER_SOURCES_PHASE} /* Sources */,
				{ID_DRIVER_FRAMEWORKS_PHASE} /* Frameworks */,
			);
			buildRules = (
			);
			dependencies = (
			);
			name = SonoraVirtualAudio;
			productName = SonoraVirtualAudio;
			productReference = {ID_DRIVER_PRODUCT} /* SonoraVirtualAudio.driver */;
			productType = "com.apple.product-type.bundle";
		}};
		{ID_TEST_TARGET} /* SonoraDSPTests */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {ID_TEST_CONFIG_LIST} /* Build configuration list for PBXNativeTarget "SonoraDSPTests" */;
			buildPhases = (
				{ID_TEST_SOURCES_PHASE} /* Sources */,
				{ID_TEST_FRAMEWORKS_PHASE} /* Frameworks */,
			);
			buildRules = (
			);
			dependencies = (
			);
			name = SonoraDSPTests;
			productName = SonoraDSPTests;
			productReference = {ID_TEST_PRODUCT} /* SonoraDSPTests.xctest */;
			productType = "com.apple.product-type.bundle.unit-test";
		}};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
		{ID_PROJECT} /* Project object */ = {{
			isa = PBXProject;
			attributes = {{
				BuildIndependentTargetsInParallel = 1;
				LastSwiftUpdateCheck = 1600;
				LastUpgradeCheck = 1600;
			}};
			buildConfigurationList = {ID_PROJ_CONFIG_LIST} /* Build configuration list for PBXProject "SONORA" */;
			compatibilityVersion = "Xcode 14.0";
			developmentRegion = ru;
			hasScannedForEncodings = 0;
			knownRegions = (
				ru,
				en,
				Base,
			);
			mainGroup = {ID_MAIN_GROUP};
			productRefGroup = {ID_PRODUCTS_GROUP} /* Products */;
			projectDirPath = "";
			projectRoot = "";
			targets = (
				{ID_APP_TARGET} /* SONORA */,
				{ID_DRIVER_TARGET} /* SonoraVirtualAudio */,
				{ID_TEST_TARGET} /* SonoraDSPTests */,
			);
		}};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
		{ID_APP_RESOURCES_PHASE} /* Resources */ = {{
			isa = PBXResourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
		{ID_APP_SOURCES_PHASE} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
{fmt_build_files(app_build_sources)}
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{ID_DRIVER_SOURCES_PHASE} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
{fmt_build_files(driver_build_sources)}
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{ID_TEST_SOURCES_PHASE} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
{fmt_build_files(test_build_sources)}
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXSourcesBuildPhase section */

/* Begin XCBuildConfiguration section */
		{ID_PROJ_DEBUG} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				CLANG_CXX_LANGUAGE_STANDARD = "gnu++17";
				CLANG_ENABLE_MODULES = YES;
				MACOSX_DEPLOYMENT_TARGET = 14.2;
				SDKROOT = macosx;
				SWIFT_VERSION = 5.0;
			}};
			name = Debug;
		}};
		{ID_PROJ_RELEASE} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				CLANG_CXX_LANGUAGE_STANDARD = "gnu++17";
				CLANG_ENABLE_MODULES = YES;
				MACOSX_DEPLOYMENT_TARGET = 14.2;
				SDKROOT = macosx;
				SWIFT_OPTIMIZATION_LEVEL = "-O";
				SWIFT_VERSION = 5.0;
			}};
			name = Release;
		}};
		{ID_APP_DEBUG} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				CODE_SIGN_IDENTITY = "-";
				COMBINE_HIDPI_IMAGES = YES;
				ENABLE_HARDENED_RUNTIME = NO;
				HEADER_SEARCH_PATHS = "$(SRCROOT)/Sources/CSonoraDSP/include";
				INFOPLIST_FILE = Sources/SonoraApp/Info.plist;
				PRODUCT_BUNDLE_IDENTIFIER = com.sonora.audio.experience;
				PRODUCT_NAME = SONORA;
				SWIFT_INCLUDE_PATHS = "$(SRCROOT)/Sources/CSonoraDSP/include";
			}};
			name = Debug;
		}};
		{ID_APP_RELEASE} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				CODE_SIGN_IDENTITY = "-";
				COMBINE_HIDPI_IMAGES = YES;
				ENABLE_HARDENED_RUNTIME = NO;
				GCC_OPTIMIZATION_LEVEL = 3;
				HEADER_SEARCH_PATHS = "$(SRCROOT)/Sources/CSonoraDSP/include";
				INFOPLIST_FILE = Sources/SonoraApp/Info.plist;
				PRODUCT_BUNDLE_IDENTIFIER = com.sonora.audio.experience;
				PRODUCT_NAME = SONORA;
				SWIFT_INCLUDE_PATHS = "$(SRCROOT)/Sources/CSonoraDSP/include";
			}};
			name = Release;
		}};
		{ID_DRIVER_DEBUG} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				CODE_SIGN_IDENTITY = "-";
				INFOPLIST_FILE = Driver/Info.plist;
				MACH_O_TYPE = mh_bundle;
				PRODUCT_BUNDLE_IDENTIFIER = com.sonora.audio.driver;
				PRODUCT_NAME = SonoraVirtualAudio;
				WRAPPER_EXTENSION = driver;
			}};
			name = Debug;
		}};
		{ID_DRIVER_RELEASE} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				CODE_SIGN_IDENTITY = "-";
				GCC_OPTIMIZATION_LEVEL = 2;
				INFOPLIST_FILE = Driver/Info.plist;
				MACH_O_TYPE = mh_bundle;
				PRODUCT_BUNDLE_IDENTIFIER = com.sonora.audio.driver;
				PRODUCT_NAME = SonoraVirtualAudio;
				WRAPPER_EXTENSION = driver;
			}};
			name = Release;
		}};
		{ID_TEST_DEBUG} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				CODE_SIGN_IDENTITY = "-";
				HEADER_SEARCH_PATHS = "$(SRCROOT)/Sources/CSonoraDSP/include";
				PRODUCT_BUNDLE_IDENTIFIER = com.sonora.audio.tests;
				PRODUCT_NAME = SonoraDSPTests;
				SWIFT_INCLUDE_PATHS = "$(SRCROOT)/Sources/CSonoraDSP/include";
			}};
			name = Debug;
		}};
		{ID_TEST_RELEASE} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				CODE_SIGN_IDENTITY = "-";
				HEADER_SEARCH_PATHS = "$(SRCROOT)/Sources/CSonoraDSP/include";
				PRODUCT_BUNDLE_IDENTIFIER = com.sonora.audio.tests;
				PRODUCT_NAME = SonoraDSPTests;
				SWIFT_INCLUDE_PATHS = "$(SRCROOT)/Sources/CSonoraDSP/include";
			}};
			name = Release;
		}};
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
		{ID_PROJ_CONFIG_LIST} /* Build configuration list for PBXProject "SONORA" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{ID_PROJ_DEBUG} /* Debug */,
				{ID_PROJ_RELEASE} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
		{ID_APP_CONFIG_LIST} /* Build configuration list for PBXNativeTarget "SONORA" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{ID_APP_DEBUG} /* Debug */,
				{ID_APP_RELEASE} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
		{ID_DRIVER_CONFIG_LIST} /* Build configuration list for PBXNativeTarget "SonoraVirtualAudio" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{ID_DRIVER_DEBUG} /* Debug */,
				{ID_DRIVER_RELEASE} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
		{ID_TEST_CONFIG_LIST} /* Build configuration list for PBXNativeTarget "SonoraDSPTests" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{ID_TEST_DEBUG} /* Debug */,
				{ID_TEST_RELEASE} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
/* End XCConfigurationList section */

	}};
	rootObject = {ID_PROJECT} /* Project object */;
}}
"""

with open(os.path.join(PROJ_DIR, "project.pbxproj"), "w", encoding="utf-8") as f:
    f.write(pbxproj)

print("Generated:", os.path.join(PROJ_DIR, "project.pbxproj"))
