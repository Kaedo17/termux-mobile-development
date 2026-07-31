#!/usr/bin/env python3
"""
termux-flutter-installer: Utility functions
Architecture mapping, path resolution, Flutter version detection.
"""

import os
import sys
import git
import inspect
import loguru.logger as logger
import functools


# Architecture name mapping
__ARCH__ = dict(arm='arm', arm64='aarch64', x64='x86_64', x86='i686')

# Build modes
__MODE__ = ('release', 'debug', 'profile')

# Detect if running in Termux
__TERMUX__ = os.environ.get('PREFIX', '').startswith('/data/data/com.termux')


def termux_arch(arch):
    """Resolve architecture name (arm64 -> aarch64)."""
    return __ARCH__.get(arch, arch)


def target_output(root, arch, mode, opted=True):
    """Build the output path for engine build artifacts."""
    root = os.path.join(root, 'engine', 'src', 'out')
    arch = termux_arch(arch)
    if opted:
        return os.path.join(root, f'{mode}_{arch}')
    return root


def flutter_tag(root):
    """Get the Flutter tag from the git repository."""
    try:
        repo = git.Repo(root)
        return repo.git.describe('--tags', '--abbrev=0')
    except Exception:
        return os.environ.get('FLUTTER_VERSION', '3.44.8')


def engine_version(root):
    """Read the engine version from Flutter's engine.version file."""
    version_file = os.path.join(root, 'bin', 'internal', 'engine.version')
    if os.path.exists(version_file):
        with open(version_file, 'r') as f:
            return f.read().strip()
    return os.environ.get('ENGINE_VERSION', 'unknown')


# --- Decorators ---

def recordm(func):
    """Decorator that logs function calls and catches exceptions."""
    @functools.wraps(func)
    def wrapper(*args, **kwargs):
        try:
            logger.debug(f'{func.__name__}({args[1:]}, {kwargs})')
            return func(*args, **kwargs)
        except Exception as e:
            logger.error(f'{func.__name__} failed: {e}')
            sys.exit(1)
    return wrapper


def record(cls):
    """Class decorator that applies recordm to all public methods."""
    for name, method in inspect.getmembers(cls, inspect.isfunction):
        if not name.startswith('_'):
            setattr(cls, name, recordm(method))
    return cls


if __name__ == '__main__':
    import fire
    fire.Fire({
        'termux_arch': termux_arch,
        'target_output': target_output,
        'flutter_tag': flutter_tag,
        'engine_version': engine_version,
    })
