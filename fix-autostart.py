"""Keep launch_at_startup's Linux entry usable across NixOS generations."""

import os
from pathlib import Path
import re
import stat


ENTRY = Path.home() / ".config/autostart/FlClashX.desktop"
LAUNCHER = b"/run/current-system/sw/bin/flclashx"
BINARY = re.compile(
    rb"/opt/FlClashX/FlClashX|"
    rb"/nix/store/[a-z0-9]{32}-flclashx-[\w.+-]+/share/flclashx/FlClashX"
)


def patched_entry(data):
    # Keep comments, line endings and Desktop Action commands byte-for-byte.
    lines = data.splitlines(keepends=True)
    in_main = False
    changed = False
    for index, line in enumerate(lines):
        if line.lstrip().startswith(b"["):
            in_main = line.strip() == b"[Desktop Entry]"
            continue
        if not in_main:
            continue
        key, sep, value = line.partition(b"=")
        if not sep or key.strip() != b"Exec":
            continue
        command = value.strip()
        # Skip ambiguous duplicate keys and commands with custom arguments.
        if changed or not BINARY.fullmatch(command):
            return None
        lines[index] = line.replace(command, LAUNCHER, 1)
        changed = True
    return b"".join(lines) if changed else None


def repair():
    info = ENTRY.lstat()
    if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1:
        return
    if info.st_uid != os.getuid() or not info.st_mode & stat.S_IWUSR:
        return
    if info.st_size > 64 * 1024:
        return

    # Even closing a writable fd without changes can retrigger PathChanged.
    # Only open for writing after a match. Never recreate a deleted entry.
    flags = os.O_NOFOLLOW | os.O_NONBLOCK
    with os.fdopen(os.open(ENTRY, os.O_RDONLY | flags), "rb") as source:
        data = source.read(info.st_size + 1)
    patched = patched_entry(data)
    if patched is None:
        return
    fd = os.open(ENTRY, os.O_RDWR | flags)
    with os.fdopen(fd, "r+b") as output:
        if not os.path.samestat(info, os.fstat(fd)) or output.read(len(data) + 1) != data:
            return
        output.seek(0)
        output.write(patched)
        output.truncate()


try:
    repair()
except FileNotFoundError:
    pass  # Autostart is disabled or was just switched off.
