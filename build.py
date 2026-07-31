#!/usr/bin/env python3
"""
termux-flutter-installer: Build orchestrator
Compiles the Flutter engine for Termux using GN + Ninja with the Android NDK.

Adapted from SevenDreamer/termux-flutter for Flutter 3.44.8 + NDK r29.

Usage:
    python build.py clone          # Clone Flutter at the configured tag
    python build.py sync           # Sync engine dependencies via gclient
    python build.py setup_termux   # Apply Termux build configs and patches
    python build.py configure      # Run GN configuration
    python build.py build          # Build with Ninja
    python build.py debuild        # Create .deb packages
    python build.py install        # Download NDK + SDK from releases
    python build.py sysroot        # Build cross-compilation sysroot
    python build.py all            # Run the full pipeline
"""

import os
import sys
import shutil
import subprocess
import tomllib
from pathlib import Path
from loguru import logger

try:
    import git
except ImportError:
    git = None

try:
    import fire
    import yaml
except ImportError:
    pass


# --- Configuration ---
CONFIG_FILE = os.environ.get('BUILD_CONFIG', 'build.toml')
FLUTTER_SRC = os.environ.get('FLUTTER_SRC', 'flutter')
FLUTTER_REPO = 'https://github.com/flutter/flutter'
DEPOT_TOOLS_DIR = os.environ.get('DEPOT_TOOLS', os.path.expanduser('~/.termux-flutter-build/depot_tools'))

# NDK release URLs (from lzhiyong/termux-ndk)
NDK_RELEASE_URL = 'https://github.com/lzhiyong/termux-ndk/releases/download/android-ndk/android-ndk-r29-aarch64.7z'
SDK_RELEASE_URL = 'https://github.com/lzhiyong/termux-ndk/releases/download/android-sdk/android-sdk-aarch64.7z'


class Build:
    """Build orchestrator for Flutter on Termux."""

    def __init__(self, config_path=None):
        config_path = config_path or CONFIG_FILE
        with open(config_path, 'rb') as f:
            config = tomllib.load(f)

        self.flutter_config = config.get('flutter', {})
        self.ndk_config = config.get('ndk', {})
        self.build_config = config.get('build', {})
        self.sysroot_config = config.get('sysroot', {})
        self.package_config = config.get('package', {})

        self.ndk_path = self.ndk_config.get('path') or os.environ.get('ANDROID_NDK', '')
        self.flutter_tag = self.flutter_config.get('tag', '3.44.8')
        self.flutter_repo = self.flutter_config.get('repo', FLUTTER_REPO)
        self.flutter_path = Path(self.flutter_config.get('path', FLUTTER_SRC)).resolve()
        self.archs = self.build_config.get('arch', ['arm64'])
        self.runtimes = self.build_config.get('runtime', ['debug'])
        self.host = 'linux-x86'

        # Set up depot_tools in PATH
        if os.path.isdir(DEPOT_TOOLS_DIR):
            os.environ['PATH'] = f'{DEPOT_TOOLS_DIR}:{os.environ.get("PATH", "")}'

    def clone(self):
        """Clone Flutter repository at the configured tag."""
        if not git:
            logger.error('GitPython not installed. Run: pip install GitPython')
            return

        if self.flutter_path.exists():
            repo = git.Repo(self.flutter_path)
            try:
                current_tag = repo.git.describe('--tags', '--abbrev=0')
                if current_tag == self.flutter_tag:
                    logger.info(f'Flutter {self.flutter_tag} already cloned')
                    return
                else:
                    logger.info(f'Renaming existing Flutter (tag: {current_tag})')
                    self.flutter_path.rename(f'{self.flutter_path}.old')
            except Exception:
                pass

        logger.info(f'Cloning Flutter {self.flutter_tag}...')
        git.Repo.clone_from(
            self.flutter_repo,
            str(self.flutter_path),
            branch=self.flutter_tag,
            depth=1,
        )
        logger.info(f'Flutter cloned to {self.flutter_path}')

    def sync(self):
        """Sync engine dependencies via gclient."""
        flutter_root = self.flutter_path
        gclient_file = self.build_config.get('gclient', './.gclient')

        if gclient_file and os.path.exists(gclient_file):
            shutil.copy(gclient_file, str(flutter_root / '.gclient'))

        # Check for depot_tools
        if not shutil.which('gclient'):
            logger.error('gclient not found. Ensure depot_tools is installed.')
            return

        logger.info('Running gclient sync...')
        subprocess.run(
            ['gclient', 'sync', '-D', '--no-history', '--shallow'],
            cwd=str(flutter_root),
            check=True,
        )
        logger.info('Engine dependencies synced')

    def setup_termux(self):
        """Apply Termux build configurations and patches to the Flutter engine."""
        flutter_root = self.flutter_path
        engine_src = flutter_root / 'engine' / 'src'
        build_dir = engine_src / 'build'

        ndk_api = self.ndk_config.get('api', 26)

        # --- 1. Create termux GN config ---
        termux_config_dir = build_dir / 'config' / 'termux'
        termux_config_dir.mkdir(parents=True, exist_ok=True)

        # termux.gni
        (termux_config_dir / 'termux.gni').write_text(f'''
# Termux build configuration for Flutter engine
is_termux = true
is_termux_host = false
termux_api_level = {ndk_api}
''')

        # BUILD.gn for Termux config
        (termux_config_dir / 'BUILD.gn').write_text('''
# Termux build configuration
config("compiler") {{
  cflags = []
  cflags_cc = []
  asmflags = []
  ldflags = []

  if (is_clang) {{
    cflags += [
      "-nostdinc++",
      "-stdlib=libstdc++",
    ]
    cflags_cc += [
      "-nostdinc++",
      "-stdlib=libstdc++",
    ]
  }}

  defines = [
    "__TERMUX__=1",
  ]
}}

config("runtime_library") {{
  configs = []
  libs = []
}}

config("executable_ldconfig") {{
  ldflags = []
}}

config("sdk") {{
  include_dirs = []
  libs = []
  lib_dirs = []

  # Termux sysroot paths
  if (use_custom_sysroot) {{
    include_dirs += [
      "{{custom_sysroot}}/usr/include",
      "{{custom_sysroot}}/usr/include/aarch64-linux-android",
    ]
    lib_dirs += [
      "{{custom_sysroot}}/usr/lib",
    ]
  }}
}}
''')

        # --- 2. Create termux toolchain ---
        toolchain_dir = build_dir / 'toolchain' / 'termux'
        toolchain_dir.mkdir(parents=True, exist_ok=True)

        ndk_toolchain = self.ndk_path or '$ANDROID_NDK'
        toolchain_base = f'{ndk_toolchain}/toolchains/llvm/prebuilt/linux-x86_64'

        (toolchain_dir / 'BUILD.gn').write_text(f'''
# Termux toolchain wrapping Android NDK Clang
template("termux_toolchain") {{
  toolchain {{
    tool("cc") {{
      command = "{toolchain_base}/bin/clang -target $target_flag $ccFLAGS -c {{source}} -o {{output}}"
      deps_format = "dependency"
      depfile = "{{target}}.d"
      description = "CC {{source}}"
    }}
    tool("cxx") {{
      command = "{toolchain_base}/bin/clang++ -target $target_flag $cxxFLAGS -c {{source}} -o {{output}}"
      deps_format = "dependency"
      depfile = "{{target}}.d"
      description = "CXX {{source}}"
    }}
    tool("asm") {{
      command = "{toolchain_base}/bin/clang -target $target_flag $asmFLAGS -c {{source}} -o {{output}}"
      description = "ASM {{source}}"
    }}
    tool("alink") {{
      command = "{toolchain_base}/bin/llvm-ar rcs {{output}} {{sources}}"
      description = "AR {{output}}"
    }}
    tool("solink") {{
      command = "{toolchain_base}/bin/clang++ -target $target_flag -shared {{ldflags}} {{sources}} -o {{output}} {{libs}}"
      description = "SOLINK {{output}}"
    }}
    tool("link") {{
      command = "{toolchain_base}/bin/clang++ -target $target_flag {{ldflags}} {{sources}} -o {{output}} {{libs}}"
      description = "LINK {{output}}"
    }}
    tool("stamp") {{
      command = "touch {{source}}"
      description = "STAMP {{source}}"
    }}
    tool("copy") {{
      command = "cp -f {{source}} {{output}}"
      description = "COPY {{source}} -> {{output}}"
    }}
  }}
}}
''')

        # --- 3. Create stub headers for Android NDK ---
        vulkan_dir = engine_src / 'third_party' / 'vulkan-headers' / 'include' / 'vulkan'
        vulkan_dir.mkdir(parents=True, exist_ok=True)

        stub_header = vulkan_dir / 'vk_android_native_buffer.h'
        if not stub_header.exists():
            stub_header.write_text('''
#ifndef VK_ANDROID_NATIVE_BUFFER_H
#define VK_ANDROID_NATIVE_BUFFER_H

#include <vulkan/vulkan.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct VkAndroidHardwareBufferPropertiesANDROID {{
    VkStructureType sType;
    void* pNext;
    VkAndroidHardwareBufferFormatPropertiesANDROID format;
}} VkAndroidHardwareBufferPropertiesANDROID;

typedef struct VkAndroidHardwareBufferFormatPropertiesANDROID {{
    VkStructureType sType;
    void* pNext;
    VkFormat format;
    uint64_t externalFormat;
    VkFormatFeatureFlags formatFeatures;
    VkComponentMapping samplerYcbcrConversionComponents;
    VkSamplerYcbcrModelConversion suggestedYcbcrModel;
    VkSamplerYcbcrRange suggestedYcbcrRange;
    VkChromaLocation suggestedXChromaOffset;
    VkChromaLocation suggestedYChromaOffset;
}} VkAndroidHardwareBufferFormatPropertiesANDROID;

#ifdef __cplusplus
}
#endif

#endif
''')

        # --- 4. Apply patches if they exist ---
        patches_dir = Path(__file__).parent / 'patches'
        if patches_dir.exists():
            for patch_name in ['engine.patch', 'dart.new.patch', 'skia.patch']:
                patch_file = patches_dir / patch_name
                if patch_file.exists():
                    logger.info(f'Applying patch: {patch_name}')
                    try:
                        # Try git apply
                        target_dir = self.flutter_path
                        if 'engine' in patch_name:
                            target_dir = engine_src / 'flutter'
                        elif 'dart' in patch_name:
                            target_dir = engine_src / 'flutter' / 'third_party' / 'dart'
                        elif 'skia' in patch_name:
                            target_dir = engine_src / 'flutter' / 'third_party' / 'skia'

                        subprocess.run(
                            ['git', 'apply', '--check', str(patch_file)],
                            cwd=str(target_dir),
                            check=False,
                        )
                        subprocess.run(
                            ['git', 'apply', str(patch_file)],
                            cwd=str(target_dir),
                            check=False,
                        )
                    except Exception as e:
                        logger.warning(f'Patch {patch_name} may have conflicts: {e}')

        logger.info('Termux setup complete')

    def configure(self):
        """Run GN configuration for the engine build."""
        flutter_root = self.flutter_path
        engine_dir = flutter_root / 'engine' / 'src' / 'flutter'

        if not engine_dir.exists():
            logger.error(f'Engine source not found at {engine_dir}')
            return

        for arch in self.archs:
            for mode in self.runtimes:
                output_dir = flutter_root / 'engine' / 'src' / 'out' / f'{mode}_{arch}'
                output_dir.mkdir(parents=True, exist_ok=True)

                is_debug = 'true' if mode == 'debug' else 'false'
                ndk_api = self.ndk_config.get('api', 26)
                sysroot_path = str(Path('sysroot').resolve())

                gn_args = f'''
is_debug = {is_debug}
target_os = "linux"
target_cpu = "arm64"
is_termux = true
use_system_freetype = true
use_system_harfbuzz = true
use_system_expat = true
use_system_icu = true
use_system_zlib = true
use_system_libpng = true
use_system_libjpeg_turbo = true
use_custom_sysroot = true
custom_sysroot = "{sysroot_path}"
termux_api_level = {ndk_api}
is_termux_host = false
clang_use_chrome_plugins = false
use_lld = true
is_official_build = true
cc_wrapper = "ccache"
'''.strip()

                logger.info(f'Configuring {mode} build for {arch}...')
                gn = shutil.which('gn') or f'{DEPOT_TOOLS_DIR}/gn'
                subprocess.run(
                    [gn, 'gen', str(output_dir), f'--args={gn_args}'],
                    cwd=str(engine_dir),
                    check=True,
                )
                logger.info(f'GN configured: {output_dir}')

    def build(self):
        """Build the Flutter engine with Ninja."""
        flutter_root = self.flutter_path

        for arch in self.archs:
            for mode in self.runtimes:
                output_dir = flutter_root / 'engine' / 'src' / 'out' / f'{mode}_{arch}'
                if not output_dir.exists():
                    logger.error(f'Build output not found. Run configure first.')
                    return

                logger.info(f'Building {mode} engine for {arch}...')
                ninja = shutil.which('ninja') or 'ninja'
                subprocess.run(
                    [ninja, '-C', str(output_dir), 'flutter'],
                    check=True,
                )
                logger.info(f'Build complete: {output_dir}')

    def debuild(self, output=None, section=None):
        """Create .deb packages from build artifacts."""
        output = output or '.'
        with open('package.yaml', 'rb') as f:
            src = yaml.safe_load(f)

        from package import Package
        for arch in self.archs:
            pkg = Package(root=str(self.flutter_path), arch=arch, **src)
            pkg_name = f'flutter_{self.flutter_tag}_{arch}.deb'
            pkg_path = os.path.join(output, pkg_name)
            pkg.debuild(pkg_path, section)
            logger.info(f'Deb package created: {pkg_path}')

    def sysroot(self):
        """Build the cross-compilation sysroot from Termux packages."""
        from sysroot import Sysroot
        sr = Sysroot(**self.sysroot_config)
        for arch in self.archs:
            sr(arch)

    def install(self):
        """Download NDK and SDK from GitHub releases."""
        import requests

        install_dir = Path(os.environ.get('INSTALL_BASE', os.path.expanduser('~/opt'))).resolve()
        install_dir.mkdir(parents=True, exist_ok=True)

        # Download NDK
        ndk_dir = install_dir / 'android-ndk-r29'
        if not ndk_dir.exists():
            logger.info('Downloading NDK r29...')
            ndk_file = install_dir / 'android-ndk-r29.7z'
            resp = requests.get(NDK_RELEASE_URL, stream=True)
            with open(ndk_file, 'wb') as f:
                for chunk in resp.iter_content(chunk_size=8192):
                    f.write(chunk)
            subprocess.run(['7z', 'x', str(ndk_file), f'-o{install_dir}', '-y'], check=True)
            ndk_file.unlink()
            logger.info(f'NDK installed to {ndk_dir}')
        else:
            logger.info(f'NDK already exists at {ndk_dir}')

        # Download SDK
        sdk_dir = install_dir / 'android-sdk'
        if not sdk_dir.exists():
            logger.info('Downloading Android SDK...')
            sdk_file = install_dir / 'android-sdk.7z'
            resp = requests.get(SDK_RELEASE_URL, stream=True)
            with open(sdk_file, 'wb') as f:
                for chunk in resp.iter_content(chunk_size=8192):
                    f.write(chunk)
            subprocess.run(['7z', 'x', str(sdk_file), f'-o{install_dir}', '-y'], check=True)
            sdk_file.unlink()
            logger.info(f'SDK installed to {sdk_dir}')
        else:
            logger.info(f'SDK already exists at {sdk_dir}')

    def all(self):
        """Run the full build pipeline: clone -> sync -> setup -> configure -> build -> package."""
        self.clone()
        self.sysroot()
        self.sync()
        self.setup_termux()
        self.configure()
        self.build()
        self.debuild()
        logger.info('Full pipeline complete!')


if __name__ == '__main__':
    fire.Fire(Build)
