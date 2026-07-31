#!/usr/bin/env python3
"""
termux-flutter-installer: .deb package builder
Creates Debian packages from Flutter engine build artifacts.
Adapted from SevenDreamer/termux-flutter for Flutter 3.44.8.
"""

import io
import utils
import string
import base64
import hashlib
import tempfile
import subprocess
from pathlib import Path
from loguru import logger

try:
    from git import Repo
except ImportError:
    Repo = None

try:
    import requests
except ImportError:
    requests = None

try:
    import tarfile
    import zipfile
except ImportError:
    pass


def explore_file(src: Path):
    """Recursively explore a directory, yielding relative paths."""
    assert src.exists()
    if src.is_dir():
        for root, dirs, files in src.walk():
            rel = root.relative_to(src)
            for it in dirs:
                yield rel / it
            for it in files:
                yield rel / it


def explore_git(src: Path):
    """Explore a git repository, yielding tracked files."""
    assert src.is_dir()
    if Repo:
        for it in Repo(src).tree().traverse():
            yield it.path
    else:
        yield from explore_file(src)
    git_dir = src / '.git'
    for it in explore_file(git_dir):
        yield Path('.git') / it


def emit(out, src, git):
    """Emit file mapping entries."""
    assert isinstance(src, (Path, bytes, list)), src

    isdir = isinstance(src, list)
    if isdir:
        yield {'out': out}
    if isinstance(src, bytes):
        yield {'out': out, 'src': src}
        return
    for src, it in explore(src, git):
        yield {
            'out': out / src.name / it if isdir else out / it,
            'src': src / it
        }


def explore(src, git):
    """Explore source paths."""
    explore_fn = explore_git if git else explore_file
    if not isinstance(src, list):
        src = [src]
    for src in src:
        src = src.absolute()
        if not src.exists():
            logger.warning(f'Source not found: "{src}"')
            continue
        yield src, Path('.')
        for it in explore_fn(src):
            yield src, it


def reset(info):
    """Reset tar info to root ownership."""
    info.uid = 0
    info.gid = 0
    info.mtime = 0
    info.uname = 'root'
    info.gname = 'root'
    info.mode |= 0o200


def add_bin(tar, out, src, mod=None):
    """Add binary content to a tar archive."""
    assert tar and out and isinstance(src, bytes)
    info = tarfile.TarInfo(str(out))
    info.mode = mod or 0o644
    info.size = len(src)
    reset(info)
    tar.addfile(info, io.BytesIO(src))


def add_file(tar, out, src, mod=None):
    """Add a file to a tar archive."""
    assert tar and out and src.exists()
    info = tar.gettarinfo(src, out)
    info.mode = mod or info.mode
    reset(info)
    with open(src, 'rb') as f:
        tar.addfile(info, f)


def add_dir(tar, out, mod=None):
    """Add a directory to a tar archive (recursively)."""
    assert tar and out
    cache = getattr(tar, '__cache__', set())
    tar.__cache__ = cache

    if out.parent == Path('.') or out in cache:
        return

    add_dir(tar, out.parent)
    info = tarfile.TarInfo(f'{out}/')
    info.type = tarfile.DIRTYPE
    info.mode = mod or 0o755
    reset(info)
    tar.addfile(info)
    cache.add(out)


def tar(path, data):
    """Create a tar.xz archive from data entries."""
    if not data:
        logger.warning('No work to do.')
        return
    if isinstance(data, dict):
        data = [data]
    assert hasattr(data, '__iter__'), f'bad data format: "{data}"'

    with tarfile.open(path, mode='w:xz', format=tarfile.GNU_FORMAT, dereference=True) as tar_file:
        for it in data:
            out = it.get('out')
            src = it.get('src')
            mod = it.get('mod')
            assert out, f'bad out field: "{out}"'
            out = Path(out)
            assert mod is None or isinstance(mod, int)

            if isinstance(src, bytes):
                add_bin(tar_file, out, src, mod)
            elif not src or src.is_dir():
                add_dir(tar_file, out, mod)
            elif src.exists():
                add_file(tar_file, out, src, mod)
            else:
                raise FileNotFoundError(src)


def base64_md5_file(path):
    """Compute base64-encoded MD5 of a file."""
    md5 = hashlib.md5()
    with open(path, 'rb') as f:
        while s := f.read(8192):
            md5.update(s)
    return base64.b64encode(md5.digest()).decode('utf8')


def download(url, out):
    """Download a file with caching via MD5 verification."""
    assert url and out

    if requests:
        with requests.get(url, allow_redirects=True, stream=True) as resp:
            if resp.status_code != 200:
                return None
            if hash_val := resp.headers.get('x-goog-hash'):
                hash_val = dict([it.strip().split('=', 1) for it in hash_val.split(',')])
            if (dst := Path(out)) and dst.is_dir():
                dst = dst / url.split('?')[0].split('/')[-1]
            if dst.is_file() and (md5 := base64_md5_file(dst)):
                if md5 == hash_val.get('md5'):
                    return dst
            resp = requests.get(url)
            with open(dst, "wb") as f:
                for chunk in resp.iter_content(chunk_size=8192):
                    if not chunk:
                        continue
                    f.write(chunk)
            return dst
    else:
        logger.warning('requests not available, cannot download.')
        return None


class Output:
    """Manages build output directories for different modes."""
    def __init__(self, root, arch):
        self.any = None
        for it in utils.__MODE__:
            out = utils.target_output(root, arch, it)
            self.__dict__[it] = out
            if not self.any and Path(out).is_dir():
                self.any = out
        assert self.any, 'no valid out path found.'


@utils.record
class Package:
    """Creates .deb packages from Flutter build artifacts."""

    def __init__(self, root, arch, control, resource, define=None):
        root = Path(root).resolve()
        assert root.is_dir(), f'bad flutter root path: "{root}"'
        self.globals = {
            'tag': utils.flutter_tag(root),
            'root': root,
            'arch': arch,
            'output': Output(root, arch),
            'version': utils.engine_version(root),
            'architecture': utils.termux_arch(arch),
        }
        self.defines = {
            k: eval(v, self.globals) for k, v in (define or {}).items()
        }
        self.control = control
        self.resource = resource
        self.__dict__.update(self.globals)
        self.__dict__.update(self.defines)

    def __format__(self, s, **extra):
        return string.Template(s).safe_substitute(
            **self.globals,
            **self.defines,
            **extra)

    def gen_control(self):
        """Generate the debian/control metadata."""
        bin_data = io.BytesIO()
        for k, v in self.control.items():
            bin_data.write(self.__format__(f'{k}: {v}\n').encode('utf8'))
        return {'out': 'control', 'src': bin_data.getvalue()}

    def gen_resource(self, name=None):
        """Generate resource entries for packaging."""
        if isinstance(name, str):
            yield from self.gen_resource_internal(name)
        elif isinstance(name, list):
            for it in name:
                yield from self.gen_resource_internal(it)
        elif not name:
            for it in self.resource.keys():
                yield from self.gen_resource_internal(it)
        else:
            raise ValueError(f'bad name: "{name}"')

    def gen_resource_internal(self, name=None):
        """Internal resource generation for a single resource."""
        if not (data := self.resource.get(name)):
            raise ValueError(f'unknown resource name: "{name}"')

        git = data.get('git', False)
        src = data.get('source', [])
        out = data.get('output')
        binary = data.get('binary', False)
        mod = data.get('mode')
        dep = data.get('define', {})
        ext = {}

        for k, v in dep.items():
            dep[k] = eval(v, self.globals, self.defines)

        if isinstance(mod, str):
            mod = int(mod, 8)
        if isinstance(mod, int):
            ext['mod'] = mod
        elif mod is not None:
            raise ValueError(f'bad mode type: "{type(mod)}"')

        if isinstance(out, str):
            out = [out]
        if isinstance(out, list):
            out_paths = (Path(self.__format__(it, **dep)) for it in out)
        else:
            raise ValueError(f'bad output type: "{type(out)}"')

        if isinstance(src, str):
            src = self.__format__(src, **dep)
            src = src.encode('utf8') if binary else Path(src)
        if isinstance(src, list) and not binary:
            src = [Path(self.__format__(it, **dep)) for it in src]
        elif not isinstance(src, (bytes, Path)):
            raise ValueError(f'bad source type: "{type(src)}"')

        for out in out_paths:
            for it in emit(out, src, git):
                yield it | ext

    def debuild(self, output, section=None):
        """Build a .deb package."""
        output = Path(output or '.').expanduser().resolve()
        if not output.parent.is_dir() or output.is_dir():
            raise ValueError(f'bad output path: "{output}"')

        with tempfile.TemporaryDirectory() as tmp:
            info = Path(tmp, 'debian-binary')
            ctrl = Path(tmp, 'control.tar.xz')
            data = Path(tmp, 'data.tar.xz')

            with open(info, 'wb+') as f:
                f.write(b'2.0\n')
            tar(ctrl, self.gen_control())
            tar(data, self.gen_resource(section))

            subprocess.run(
                ['ar', 'rc', str(output), str(info), str(ctrl), str(data)],
                check=True,
                stderr=True,
                stdout=True)

        logger.info(f'Build complete: {output}')


if __name__ == '__main__':
    import fire
    import yaml

    with open('package.yaml', 'rb') as f:
        src = yaml.safe_load(f)
    pkg = Package(root='flutter', arch='arm64', **src)
    fire.Fire(pkg)
