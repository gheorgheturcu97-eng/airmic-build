#!/usr/bin/env python3
"""Generates AirMic.xcodeproj/project.pbxproj from the files in AirMic/.

Run from the repository root:  python3 tools/generate_xcodeproj.py
(Alternatively use XcodeGen with project.yml — both produce the same target.)
"""
import hashlib
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = "AirMic"
PROJECT = "AirMic"
BUNDLE_ID = "com.example.airmic"
DEPLOYMENT = "17.0"


def oid(*parts):
    return hashlib.md5("/".join(parts).encode()).hexdigest()[:24].upper()


objects = {}
order = []


def add(key, body):
    if key not in objects:
        order.append(key)
    objects[key] = body


def q(s):
    safe = all(c.isalnum() or c in "._/" for c in s) and s
    return s if safe else '"' + s.replace('"', '\\"') + '"'


sources, resources = [], []


def walk(rel):
    """Create a PBXGroup for directory `rel` (relative to ROOT); return its id."""
    gid = oid("group", rel)
    children = []
    abs_dir = os.path.join(ROOT, rel)
    for name in sorted(os.listdir(abs_dir)):
        if name.startswith("."):
            continue
        path = os.path.join(rel, name)
        abs_path = os.path.join(ROOT, path)
        if name.endswith(".xcassets"):
            fid = oid("file", path)
            add(fid, f"{{isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; path = {q(name)}; sourceTree = \"<group>\"; }}")
            children.append(fid)
            bid = oid("build", path)
            add(bid, f"{{isa = PBXBuildFile; fileRef = {fid} /* {name} */; }}")
            resources.append((bid, name))
        elif os.path.isdir(abs_path):
            children.append(walk(path))
        elif name.endswith(".swift"):
            fid = oid("file", path)
            add(fid, f"{{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = {q(name)}; sourceTree = \"<group>\"; }}")
            children.append(fid)
            bid = oid("build", path)
            add(bid, f"{{isa = PBXBuildFile; fileRef = {fid} /* {name} */; }}")
            sources.append((bid, name))
        elif name.endswith(".plist"):
            fid = oid("file", path)
            add(fid, f"{{isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = {q(name)}; sourceTree = \"<group>\"; }}")
            children.append(fid)
    kids = "".join(f"\n\t\t\t\t{c}," for c in children)
    add(gid, f"{{isa = PBXGroup; children = ({kids}\n\t\t\t); path = {q(os.path.basename(rel))}; sourceTree = \"<group>\"; }}")
    return gid


src_group = walk(SRC)

product = oid("product")
add(product, f"{{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = {PROJECT}.app; sourceTree = BUILT_PRODUCTS_DIR; }}")
products_group = oid("group", "Products")
add(products_group, f"{{isa = PBXGroup; children = (\n\t\t\t\t{product},\n\t\t\t); name = Products; sourceTree = \"<group>\"; }}")
main_group = oid("group", "main")
add(main_group, f"{{isa = PBXGroup; children = (\n\t\t\t\t{src_group},\n\t\t\t\t{products_group},\n\t\t\t); sourceTree = \"<group>\"; }}")

src_phase = oid("phase", "sources")
files = "".join(f"\n\t\t\t\t{b} /* {n} in Sources */," for b, n in sources)
add(src_phase, f"{{isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = ({files}\n\t\t\t); runOnlyForDeploymentPostprocessing = 0; }}")
fw_phase = oid("phase", "frameworks")
add(fw_phase, "{isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (\n\t\t\t); runOnlyForDeploymentPostprocessing = 0; }")
res_phase = oid("phase", "resources")
files = "".join(f"\n\t\t\t\t{b} /* {n} in Resources */," for b, n in resources)
add(res_phase, f"{{isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = ({files}\n\t\t\t); runOnlyForDeploymentPostprocessing = 0; }}")


def settings_block(d):
    lines = "".join(f"\n\t\t\t\t{k} = {v};" for k, v in d.items())
    return "{" + lines + "\n\t\t\t}"


common_project = {
    "ALWAYS_SEARCH_USER_PATHS": "NO",
    "CLANG_ENABLE_MODULES": "YES",
    "CLANG_ENABLE_OBJC_ARC": "YES",
    "COPY_PHASE_STRIP": "NO",
    "ENABLE_STRICT_OBJC_MSGSEND": "YES",
    "ENABLE_USER_SCRIPT_SANDBOXING": "YES",
    "GCC_C_LANGUAGE_STANDARD": "gnu17",
    "IPHONEOS_DEPLOYMENT_TARGET": DEPLOYMENT,
    "SDKROOT": "iphoneos",
    "SWIFT_VERSION": "5.0",
}
proj_debug = dict(common_project, **{
    "DEBUG_INFORMATION_FORMAT": "dwarf",
    "ENABLE_TESTABILITY": "YES",
    "GCC_OPTIMIZATION_LEVEL": "0",
    "ONLY_ACTIVE_ARCH": "YES",
    "SWIFT_ACTIVE_COMPILATION_CONDITIONS": "DEBUG",
    "SWIFT_OPTIMIZATION_LEVEL": q("-Onone"),
})
proj_release = dict(common_project, **{
    "DEBUG_INFORMATION_FORMAT": q("dwarf-with-dsym"),
    "ENABLE_NS_ASSERTIONS": "NO",
    "SWIFT_COMPILATION_MODE": "wholemodule",
    "SWIFT_OPTIMIZATION_LEVEL": q("-O"),
    "VALIDATE_PRODUCT": "YES",
})
target_common = {
    "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
    "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "AccentColor",
    "CODE_SIGN_STYLE": "Automatic",
    "CURRENT_PROJECT_VERSION": "1",
    "DEVELOPMENT_TEAM": q(""),
    "ENABLE_PREVIEWS": "YES",
    "GENERATE_INFOPLIST_FILE": "NO",
    "INFOPLIST_FILE": "AirMic/Resources/Info.plist",
    "IPHONEOS_DEPLOYMENT_TARGET": DEPLOYMENT,
    "LD_RUNPATH_SEARCH_PATHS": q("$(inherited) @executable_path/Frameworks"),
    "MARKETING_VERSION": "1.0",
    "PRODUCT_BUNDLE_IDENTIFIER": BUNDLE_ID,
    "PRODUCT_NAME": q("$(TARGET_NAME)"),
    "SUPPORTED_PLATFORMS": q("iphoneos iphonesimulator"),
    "SUPPORTS_MACCATALYST": "NO",
    "SWIFT_EMIT_LOC_STRINGS": "YES",
    "SWIFT_STRICT_CONCURRENCY": "minimal",
    "SWIFT_VERSION": "5.0",
    "TARGETED_DEVICE_FAMILY": "1",
}

cfgs = {}
for name, d in (("Debug", proj_debug), ("Release", proj_release)):
    k = oid("projcfg", name)
    add(k, f"{{isa = XCBuildConfiguration; buildSettings = {settings_block(d)}; name = {name}; }}")
    cfgs[("p", name)] = k
    k = oid("targetcfg", name)
    add(k, f"{{isa = XCBuildConfiguration; buildSettings = {settings_block(target_common)}; name = {name}; }}")
    cfgs[("t", name)] = k

proj_list = oid("cfglist", "project")
add(proj_list, f"{{isa = XCConfigurationList; buildConfigurations = (\n\t\t\t\t{cfgs[('p','Debug')]},\n\t\t\t\t{cfgs[('p','Release')]},\n\t\t\t); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release; }}")
target_list = oid("cfglist", "target")
add(target_list, f"{{isa = XCConfigurationList; buildConfigurations = (\n\t\t\t\t{cfgs[('t','Debug')]},\n\t\t\t\t{cfgs[('t','Release')]},\n\t\t\t); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release; }}")

target = oid("target", PROJECT)
add(target, f"{{isa = PBXNativeTarget; buildConfigurationList = {target_list}; buildPhases = (\n\t\t\t\t{src_phase},\n\t\t\t\t{fw_phase},\n\t\t\t\t{res_phase},\n\t\t\t); buildRules = (\n\t\t\t); dependencies = (\n\t\t\t); name = {PROJECT}; productName = {PROJECT}; productReference = {product}; productType = \"com.apple.product-type.application\"; }}")

project = oid("project", PROJECT)
add(project, f"{{isa = PBXProject; attributes = {{BuildIndependentTargetsInParallel = 1; LastSwiftUpdateCheck = 1600; LastUpgradeCheck = 1600; TargetAttributes = {{{target} = {{CreatedOnToolsVersion = 16.0; }}; }}; }}; buildConfigurationList = {proj_list}; compatibilityVersion = \"Xcode 14.0\"; developmentRegion = en; hasScannedForEncodings = 0; knownRegions = (\n\t\t\t\ten,\n\t\t\t\tBase,\n\t\t\t); mainGroup = {main_group}; productRefGroup = {products_group}; projectDirPath = \"\"; projectRoot = \"\"; targets = (\n\t\t\t\t{target},\n\t\t\t); }}")

body = "".join(f"\t\t{k} = {objects[k]};\n" for k in order)
pbx = (
    "// !$*UTF8*$!\n{\n\tarchiveVersion = 1;\n\tclasses = {\n\t};\n\tobjectVersion = 56;\n"
    f"\tobjects = {{\n{body}\t}};\n\trootObject = {project};\n}}\n"
)

out_dir = os.path.join(ROOT, f"{PROJECT}.xcodeproj")
os.makedirs(out_dir, exist_ok=True)
with open(os.path.join(out_dir, "project.pbxproj"), "w") as f:
    f.write(pbx)

# Shared scheme so `xcodebuild -scheme AirMic` works out of the box.
scheme_dir = os.path.join(out_dir, "xcshareddata", "xcschemes")
os.makedirs(scheme_dir, exist_ok=True)
ref = f'''<BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{target}" BuildableName = "{PROJECT}.app" BlueprintName = "{PROJECT}" ReferencedContainer = "container:{PROJECT}.xcodeproj">
            </BuildableReference>'''
scheme = f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion = "1600" version = "1.7">
   <BuildAction parallelizeBuildables = "YES" buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry buildForTesting = "YES" buildForRunning = "YES" buildForProfiling = "YES" buildForArchiving = "YES" buildForAnalyzing = "YES">
            {ref}
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv = "YES">
   </TestAction>
   <LaunchAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle = "0" useCustomWorkingDirectory = "NO" ignoresPersistentStateOnLaunch = "NO" debugDocumentVersioning = "YES" debugServiceExtension = "internal" allowLocationSimulation = "YES">
      <BuildableProductRunnable runnableDebuggingMode = "0">
            {ref}
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction buildConfiguration = "Release" shouldUseLaunchSchemeArgsEnv = "YES" savedToolIdentifier = "" useCustomWorkingDirectory = "NO" debugDocumentVersioning = "YES">
      <BuildableProductRunnable runnableDebuggingMode = "0">
            {ref}
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction buildConfiguration = "Release" revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
'''
with open(os.path.join(scheme_dir, f"{PROJECT}.xcscheme"), "w") as f:
    f.write(scheme)

print(f"Generated {PROJECT}.xcodeproj with {len(sources)} Swift files and {len(resources)} resource(s).")
