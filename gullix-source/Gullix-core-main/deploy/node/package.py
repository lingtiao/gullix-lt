"""Package Windows cross-build output with correct Unix executable modes."""
import pathlib
import sys
import tarfile

source = pathlib.Path(sys.argv[1]).resolve()
destination = pathlib.Path(sys.argv[2]).resolve()

def permissions(info):
    info.uid = info.gid = 0
    info.uname = info.gname = "root"
    info.mode = 0o755 if info.isdir() or info.name.rsplit("/", 1)[-1] in {
        "gullix-core", "gullix-init", "gullix-tui", "gullix-web", "install.sh", "install-v3s.sh", "S95gullix"
    } else 0o644
    return info

with tarfile.open(destination, "w:gz") as archive:
    archive.add(source, arcname=source.name, filter=permissions)
