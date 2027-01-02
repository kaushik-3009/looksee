#!/usr/bin/env python3
"""Generate Looksee.xcodeproj without Xcode.

The project uses explicit file references (objectVersion 56) so it opens in
Xcode 14 and later. Run this again after adding or removing source files:

    python3 scripts/generate_xcodeproj.py
"""

from __future__ import annotations

import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PROJECT_NAME = "Looksee"
BUNDLE_ID = "com.kaushik.looksee"
DEPLOYMENT_TARGET = "14.0"
SWIFT_VERSION = "5.0"
PROJECT_DIR = ROOT / f"{PROJECT_NAME}.xcodeproj"
SOURCE_DIR = ROOT / PROJECT_NAME

GROUP_ORDER = ["App", "Models", "Services", "Views", "Resources"]
GROUP_NAMES = {
    "App": "App",
    "Models": "Models",
    "Services": "Services",
    "Views": "Views",
    "Resources": "Resources",
}


def uid(kind: str, key: str) -> str:
    return hashlib.md5(f"{kind}:{key}".encode("utf-8")).hexdigest()[:24].upper()


def quote(value: str) -> str:
    """Quote a string when it is not a simple identifier."""
    simple = value.replace("_", "a").replace(".", "a").replace("/", "a").replace("-", "a")
    if simple and simple.isalnum():
        return value
    return '"' + value.replace("\\", "\\\\").replace('"', '\\"') + '"'


def main() -> None:
    groups: dict[str, list[Path]] = {name: [] for name in GROUP_ORDER}
    for file in sorted(SOURCE_DIR.rglob("*.swift")):
        relative = file.relative_to(SOURCE_DIR)
        if relative.parts[0] in groups:
            groups[relative.parts[0]].append(relative)

    asset_catalog = SOURCE_DIR / "Resources" / "Assets.xcassets"
    info_plist = SOURCE_DIR / "Resources" / "Info.plist"
    readme = ROOT / "README.md"

    project_id = uid("project", PROJECT_NAME)
    target_id = uid("target", PROJECT_NAME)
    main_group_id = uid("group", "<main>")
    products_group_id = uid("group", "Products")
    product_ref_id = uid("product", PROJECT_NAME)
    source_group_id = uid("group", PROJECT_NAME)
    sources_phase_id = uid("phase", "sources")
    frameworks_phase_id = uid("phase", "frameworks")
    resources_phase_id = uid("phase", "resources")
    project_config_list_id = uid("configlist", "project")
    target_config_list_id = uid("configlist", "target")
    project_debug_id = uid("config", "project:Debug")
    project_release_id = uid("config", "project:Release")
    target_debug_id = uid("config", "target:Debug")
    target_release_id = uid("config", "target:Release")

    group_ids = {name: uid("group", f"{PROJECT_NAME}/{name}") for name in GROUP_ORDER}
    readme_ref_id = uid("fileref", "README.md")
    info_ref_id = uid("fileref", "Looksee/Resources/Info.plist")
    assets_ref_id = uid("fileref", "Looksee/Resources/Assets.xcassets")

    file_refs: list[str] = []
    build_files: list[str] = []
    source_build_ids: list[str] = []
    resource_build_ids: list[str] = []

    # Collect Swift file references and their build files.
    swift_refs_by_group: dict[str, list[str]] = {name: [] for name in GROUP_ORDER}
    for group in GROUP_ORDER:
        for relative in groups[group]:
            rel_string = str(relative)
            ref_id = uid("fileref", f"{PROJECT_NAME}/{group}/{rel_string}")
            build_id = uid("buildfile", f"{PROJECT_NAME}/{group}/{rel_string}")
            swift_refs_by_group[group].append(ref_id)
            file_refs.append(
                f"\t\t{ref_id} /* {relative.name} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = {quote(relative.name)}; sourceTree = \"<group>\"; }};"
            )
            build_files.append(
                f"\t\t{build_id} /* {relative.name} in Sources */ = {{isa = PBXBuildFile; fileRef = {ref_id} /* {relative.name} */; }};"
            )
            source_build_ids.append(
                f"\t\t\t\t{build_id} /* {relative.name} in Sources */,"
            )

    # Resource references.
    file_refs.append(
        f"\t\t{assets_ref_id} /* Assets.xcassets */ = {{isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; path = Assets.xcassets; sourceTree = \"<group>\"; }};"
    )
    file_refs.append(
        f"\t\t{info_ref_id} /* Info.plist */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = Info.plist; sourceTree = \"<group>\"; }};"
    )
    file_refs.append(
        f"\t\t{readme_ref_id} /* README.md */ = {{isa = PBXFileReference; lastKnownFileType = net.daringfireball.markdown; path = README.md; sourceTree = \"<group>\"; }};"
    )
    assets_build_id = uid("buildfile", "Looksee/Resources/Assets.xcassets")
    build_files.append(
        f"\t\t{assets_build_id} /* Assets.xcassets in Resources */ = {{isa = PBXBuildFile; fileRef = {assets_ref_id} /* Assets.xcassets */; }};"
    )
    resource_build_ids.append(
        f"\t\t\t\t{assets_build_id} /* Assets.xcassets in Resources */,"
    )
    file_refs.append(
        f"\t\t{product_ref_id} /* {PROJECT_NAME}.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = {PROJECT_NAME}.app; sourceTree = BUILT_PRODUCTS_DIR; }};"
    )

    # Groups.
    groups_text: list[str] = []
    for group in GROUP_ORDER:
        children = list(swift_refs_by_group[group])
        if group == "Resources":
            children.extend([assets_ref_id, info_ref_id])
        children_text = "\n".join(
            f"\t\t\t\t{child}," for child in children
        )
        groups_text.append(
            f"""\t\t{group_ids[group]} /* {GROUP_NAMES[group]} */ = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
{children_text}
\t\t\t);
\t\t\tpath = {GROUP_NAMES[group]};
\t\t\tsourceTree = "<group>";
\t\t}};"""
        )

    product_group = f"""\t\t{products_group_id} /* Products */ = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\t{product_ref_id} /* {PROJECT_NAME}.app */,
\t\t\t);
\t\t\tname = Products;
\t\t\tsourceTree = "<group>";
\t\t}};"""

    source_group = f"""\t\t{source_group_id} /* {PROJECT_NAME} */ = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
{chr(10).join(f"\t\t\t\t{group_ids[name]} /* {GROUP_NAMES[name]} */," for name in GROUP_ORDER)}
\t\t\t);
\t\t\tpath = {PROJECT_NAME};
\t\t\tsourceTree = "<group>";
\t\t}};"""

    main_group = f"""\t\t{main_group_id} = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\t{readme_ref_id} /* README.md */,
\t\t\t\t{source_group_id} /* {PROJECT_NAME} */,
\t\t\t\t{products_group_id} /* Products */,
\t\t\t);
\t\t\tsourceTree = "<group>";
\t\t}};"""

    # Project-level build settings.
    common_project_settings = f"""\t\t\t\tALWAYS_SEARCH_USER_PATHS = NO;
\t\t\t\tCLANG_ANALYZER_NONNULL = YES;
\t\t\t\tCLANG_CXX_LANGUAGE_STANDARD = "gnu++20";
\t\t\t\tCLANG_ENABLE_MODULES = YES;
\t\t\t\tCLANG_ENABLE_OBJC_ARC = YES;
\t\t\t\tCLANG_ENABLE_OBJC_WEAK = YES;
\t\t\t\tCOPY_PHASE_STRIP = NO;
\t\t\t\tENABLE_STRICT_OBJC_MSGSEND = YES;
\t\t\t\tGCC_C_LANGUAGE_STANDARD = gnu17;
\t\t\t\tGCC_NO_COMMON_BLOCKS = YES;
\t\t\t\tMACOSX_DEPLOYMENT_TARGET = {DEPLOYMENT_TARGET};
\t\t\t\tSDKROOT = macosx;
\t\t\t\tSWIFT_STRICT_CONCURRENCY = minimal;
\t\t\t\tSWIFT_VERSION = {SWIFT_VERSION};"""

    project_debug = f"""\t\t{project_debug_id} /* Debug */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
{common_project_settings}
\t\t\t\tDEBUG_INFORMATION_FORMAT = dwarf;
\t\t\t\tENABLE_TESTABILITY = YES;
\t\t\t\tGCC_DYNAMIC_NO_PIC = NO;
\t\t\t\tGCC_OPTIMIZATION_LEVEL = 0;
\t\t\t\tGCC_PREPROCESSOR_DEFINITIONS = (
\t\t\t\t\t"DEBUG=1",
\t\t\t\t\t"$(inherited)",
\t\t\t\t);
\t\t\t\tMTL_ENABLE_DEBUG_INFO = INCLUDE_SOURCE;
\t\t\t\tONLY_ACTIVE_ARCH = YES;
\t\t\t\tSWIFT_ACTIVE_COMPILATION_CONDITIONS = "DEBUG $(inherited)";
\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = "-Onone";
\t\t\t}};
\t\t\tname = Debug;
\t\t}};"""

    project_release = f"""\t\t{project_release_id} /* Release */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
{common_project_settings}
\t\t\t\tDEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";
\t\t\t\tENABLE_NS_ASSERTIONS = NO;
\t\t\t\tMTL_ENABLE_DEBUG_INFO = NO;
\t\t\t\tSWIFT_COMPILATION_MODE = wholemodule;
\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = "-O";
\t\t\t}};
\t\t\tname = Release;
\t\t}};"""

    target_settings = f"""\t\t\t\tASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
\t\t\t\tCODE_SIGN_IDENTITY = "-";
\t\t\t\tCODE_SIGN_STYLE = Manual;
\t\t\t\tCOMBINE_HIDPI_IMAGES = YES;
\t\t\t\tCURRENT_PROJECT_VERSION = 1;
\t\t\t\tDEVELOPMENT_TEAM = "";
\t\t\t\tENABLE_APP_SANDBOX = NO;
\t\t\t\tENABLE_HARDENED_RUNTIME = NO;
\t\t\t\tGENERATE_INFOPLIST_FILE = NO;
\t\t\t\tINFOPLIST_FILE = {PROJECT_NAME}/Resources/Info.plist;
\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"@executable_path/../Frameworks",
\t\t\t\t);
\t\t\t\tMARKETING_VERSION = 1.0.0;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = {BUNDLE_ID};
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSWIFT_EMIT_LOC_STRINGS = NO;
\t\t\t\tSWIFT_VERSION = {SWIFT_VERSION};"""

    target_debug = f"""\t\t{target_debug_id} /* Debug */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
{target_settings}
\t\t\t}};
\t\t\tname = Debug;
\t\t}};"""

    target_release = f"""\t\t{target_release_id} /* Release */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
{target_settings}
\t\t\t}};
\t\t\tname = Release;
\t\t}};"""

    pbxproj = f"""// !$*UTF8*$!
{{
\tarchiveVersion = 1;
\tclasses = {{
\t}};
\tobjectVersion = 56;
\tobjects = {{

/* Begin PBXBuildFile section */
{chr(10).join(build_files)}
/* End PBXBuildFile section */

/* Begin PBXFileReference section */
{chr(10).join(file_refs)}
/* End PBXFileReference section */

/* Begin PBXFrameworksBuildPhase section */
\t\t{frameworks_phase_id} /* Frameworks */ = {{
\t\t\tisa = PBXFrameworksBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
{main_group}

{product_group}

{source_group}

{chr(10).join(groups_text)}
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
\t\t{target_id} /* {PROJECT_NAME} */ = {{
\t\t\tisa = PBXNativeTarget;
\t\t\tbuildConfigurationList = {target_config_list_id} /* Build configuration list for PBXNativeTarget "{PROJECT_NAME}" */;
\t\t\tbuildPhases = (
\t\t\t\t{sources_phase_id} /* Sources */,
\t\t\t\t{frameworks_phase_id} /* Frameworks */,
\t\t\t\t{resources_phase_id} /* Resources */,
\t\t\t);
\t\t\tbuildRules = (
\t\t\t);
\t\t\tdependencies = (
\t\t\t);
\t\t\tname = {PROJECT_NAME};
\t\t\tproductName = {PROJECT_NAME};
\t\t\tproductReference = {product_ref_id} /* {PROJECT_NAME}.app */;
\t\t\tproductType = "com.apple.product-type.application";
\t\t}};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
\t\t{project_id} /* Project object */ = {{
\t\t\tisa = PBXProject;
\t\t\tattributes = {{
\t\t\t\tBuildIndependentTargetsInParallel = 1;
\t\t\t\tLastSwiftUpdateCheck = 1600;
\t\t\t\tLastUpgradeCheck = 1600;
\t\t\t\tTargetAttributes = {{
\t\t\t\t\t{target_id} = {{
\t\t\t\t\t\tCreatedOnToolsVersion = 16.0;
\t\t\t\t\t\tProvisioningStyle = Manual;
\t\t\t\t\t}};
\t\t\t\t}};
\t\t\t}};
\t\t\tbuildConfigurationList = {project_config_list_id} /* Build configuration list for PBXProject "{PROJECT_NAME}" */;
\t\t\tcompatibilityVersion = "Xcode 14.0";
\t\t\tdevelopmentRegion = en;
\t\t\thasScannedForEncodings = 0;
\t\t\tknownRegions = (
\t\t\t\ten,
\t\t\t\tBase,
\t\t\t);
\t\t\tmainGroup = {main_group_id};
\t\t\tproductRefGroup = {products_group_id} /* Products */;
\t\t\tprojectDirPath = "";
\t\t\tprojectRoot = "";
\t\t\ttargets = (
\t\t\t\t{target_id} /* {PROJECT_NAME} */,
\t\t\t);
\t\t}};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
\t\t{resources_phase_id} /* Resources */ = {{
\t\t\tisa = PBXResourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
{chr(10).join(resource_build_ids)}
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
\t\t{sources_phase_id} /* Sources */ = {{
\t\t\tisa = PBXSourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
{chr(10).join(source_build_ids)}
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXSourcesBuildPhase section */

/* Begin XCBuildConfiguration section */
{project_debug}

{project_release}

{target_debug}

{target_release}
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
\t\t{project_config_list_id} /* Build configuration list for PBXProject "{PROJECT_NAME}" */ = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{project_debug_id} /* Debug */,
\t\t\t\t{project_release_id} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
\t\t{target_config_list_id} /* Build configuration list for PBXNativeTarget "{PROJECT_NAME}" */ = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{target_debug_id} /* Debug */,
\t\t\t\t{target_release_id} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
/* End XCConfigurationList section */

\t}};
\trootObject = {project_id} /* Project object */;
}}
"""

    PROJECT_DIR.mkdir(parents=True, exist_ok=True)
    (PROJECT_DIR / "project.pbxproj").write_text(pbxproj, encoding="utf-8")

    # Shared scheme so `xcodebuild -scheme Looksee` works immediately.
    buildable_reference = (
        f'<BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{target_id}" '
        f'BuildableName = "{PROJECT_NAME}.app" BlueprintName = "{PROJECT_NAME}" '
        f'ReferencedContainer = "container:{PROJECT_NAME}.xcodeproj"></BuildableReference>'
    )
    scheme = f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "1600"
   version = "1.7">
   <BuildAction
      parallelizeBuildables = "YES"
      buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
            {buildable_reference}
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES">
      <Testables>
      </Testables>
   </TestAction>
   <LaunchAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      launchStyle = "0"
      useCustomWorkingDirectory = "NO"
      ignoresPersistentStateOnLaunch = "NO"
      debugDocumentVersioning = "YES"
      debugServiceExtension = "internal"
      allowLocationSimulation = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         {buildable_reference}
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction
      buildConfiguration = "Release"
      shouldUseLaunchSchemeArgsEnv = "YES"
      savedToolIdentifier = ""
      useCustomWorkingDirectory = "NO"
      debugDocumentVersioning = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         {buildable_reference}
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction
      buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction
      buildConfiguration = "Release"
      revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
"""
    schemes_dir = PROJECT_DIR / "xcshareddata" / "xcschemes"
    schemes_dir.mkdir(parents=True, exist_ok=True)
    (schemes_dir / f"{PROJECT_NAME}.xcscheme").write_text(scheme, encoding="utf-8")

    manifest = {
        "project": PROJECT_NAME,
        "targetID": target_id,
        "swiftFiles": sum(len(v) for v in groups.values()),
        "groups": {name: [str(p) for p in groups[name]] for name in GROUP_ORDER},
    }
    print(json.dumps(manifest, indent=2))


if __name__ == "__main__":
    main()
