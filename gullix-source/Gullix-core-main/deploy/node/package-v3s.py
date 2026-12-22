"""Create an opkg package for the architecture configured on the hardware branch."""
import argparse
import hashlib
import io
from pathlib import Path
import tarfile


def tar(entries):
    output = io.BytesIO()
    with tarfile.open(fileobj=output, mode='w:gz') as archive:
        for name, data, mode in entries:
            info = tarfile.TarInfo(name)
            info.size, info.mode = len(data), mode
            info.uid = info.gid = 0
            info.uname = info.gname = 'root'
            archive.addfile(info, io.BytesIO(data))
    return output.getvalue()



def build(source, version, destination):
    binaries = [(source / name) for name in ('gullix-core', 'gullix-init', 'gullix-tui', 'gullix-web')]
    installed_size = sum(p.stat().st_size for p in binaries) // 1024 + 16
    control = f'''Package: gullix-v3s
Version: {version}
Architecture: v3s_armv7_glibc
Maintainer: Gullix
Section: net
Priority: optional
License: AGPL-3.0-or-later
Installed-Size: {installed_size}
Description: Gullix headless node for the V3s BusyBox Linux system
'''.encode()
    postinst = b'''#!/bin/sh
set -eu
[ -z "${IPKG_INSTROOT:-}" ] || exit 0
mkdir -p /var/lib/gullix/logs
chmod 700 /var/lib/gullix /var/lib/gullix/logs
if [ -f /var/lib/gullix/config/core.ini ]; then
  /etc/init.d/S95gullix start
else
  echo 'Create an identity: gullix-init --dir /var/lib/gullix --name Gullix-V3S'
  echo 'Then start: /etc/init.d/S95gullix start'
fi
'''
    prerm = b'''#!/bin/sh
set -eu
[ -z "${IPKG_INSTROOT:-}" ] || exit 0
if [ -x /etc/init.d/S95gullix ]; then /etc/init.d/S95gullix stop; fi
'''
    entries = [('./usr/local/bin/' + p.name, p.read_bytes(), 0o755) for p in binaries]
    entries.extend([
        ('./etc/init.d/S95gullix', (source / 'S95gullix').read_bytes(), 0o755),
        ('./usr/share/doc/gullix-v3s/README.md', (source / 'README.md').read_bytes(), 0o644),
        ('./usr/share/doc/gullix-v3s/LICENSE', (source / 'LICENSE').read_bytes(), 0o644),
    ])
    control_tar = tar([
        ('./control', control, 0o644),
        ('./postinst', postinst, 0o755),
        ('./prerm', prerm, 0o755),
        ('./preinst', prerm, 0o755),
    ])
    data_tar = tar(entries)
    # OpenWrt/Buildroot opkg packages are gzip-compressed tar archives, not
    # Debian ar archives (real OpenWrt opkg rejects ar as malformed).
    archive = tar([
        ('./debian-binary', b'2.0\n', 0o644),
        ('./data.tar.gz', data_tar, 0o644),
        ('./control.tar.gz', control_tar, 0o644),
    ])
    destination.write_bytes(archive)
    print(destination, len(archive), hashlib.sha256(archive).hexdigest())


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    parser.add_argument('destination', type=Path)
    parser.add_argument('--version', required=True)
    args = parser.parse_args()
    build(args.source, args.version, args.destination)
