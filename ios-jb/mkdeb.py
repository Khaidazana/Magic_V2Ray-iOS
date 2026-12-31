#!/usr/bin/env python3
"""Minimal pure-Python Debian .deb packager (zero external dependencies).

Produces a standard dpkg 2.0 archive (ar format containing debian-binary,
control.tar.gz, and data.tar.xz) compatible with dpkg, apt, Sileo, and Zebra
on jailbroken iOS (both rootless and rootful).
"""
import io
import os
import stat
import sys
import tarfile
import time


def _tar_bytes(root_dir: str, compression: str, exclude_debian: bool) -> bytes:
    buf = io.BytesIO()
    mode = f"w:{compression}"
    with tarfile.open(fileobj=buf, mode=mode, format=tarfile.GNU_FORMAT) as tf:
        for dirpath, dirnames, filenames in os.walk(root_dir, followlinks=False):
            dirnames.sort()
            filenames.sort()
            rel_dir = os.path.relpath(dirpath, root_dir)
            if exclude_debian and rel_dir == "." and "DEBIAN" in dirnames:
                dirnames.remove("DEBIAN")

            entries = [(d, True) for d in dirnames] + [(f, False) for f in filenames]
            for name, _is_dir in entries:
                full_path = os.path.join(dirpath, name)
                rel_path = name if rel_dir == "." else os.path.join(rel_dir, name)
                arcname = "./" + rel_path.replace(os.sep, "/")

                st = os.lstat(full_path)
                ti = tarfile.TarInfo(name=arcname)
                ti.uid = 0
                ti.gid = 0
                ti.uname = "root"
                ti.gname = "wheel"
                ti.mtime = int(st.st_mtime)
                ti.mode = stat.S_IMODE(st.st_mode)

                if stat.S_ISLNK(st.st_mode):
                    ti.type = tarfile.SYMTYPE
                    ti.linkname = os.readlink(full_path)
                    ti.size = 0
                    tf.addfile(ti)
                elif stat.S_ISDIR(st.st_mode):
                    ti.type = tarfile.DIRTYPE
                    ti.size = 0
                    tf.addfile(ti)
                elif stat.S_ISREG(st.st_mode):
                    ti.type = tarfile.REGTYPE
                    ti.size = st.st_size
                    with open(full_path, "rb") as f:
                        tf.addfile(ti, f)
    return buf.getvalue()


def _ar_member(name: str, payload: bytes, mtime: int) -> bytes:
    header = (
        f"{name:<16}"
        f"{mtime:<12}"
        f"{'0':<6}"
        f"{'0':<6}"
        f"{'100644':<8}"
        f"{len(payload):<10}"
        f"`\n"
    ).encode("ascii")
    assert len(header) == 60, f"bad ar header length: {len(header)}"
    pad = b"\n" if len(payload) % 2 == 1 else b""
    return header + payload + pad


def build_deb(pkg_root: str, out_path: str) -> None:
    debian_dir = os.path.join(pkg_root, "DEBIAN")
    if not os.path.isdir(debian_dir):
        raise SystemExit(f"missing DEBIAN directory in {pkg_root}")

    now = int(time.time())
    debian_binary = b"2.0\n"
    control_tar = _tar_bytes(debian_dir, "gz", exclude_debian=False)
    data_tar = _tar_bytes(pkg_root, "xz", exclude_debian=True)

    with open(out_path, "wb") as out:
        out.write(b"!<arch>\n")
        out.write(_ar_member("debian-binary", debian_binary, now))
        out.write(_ar_member("control.tar.gz", control_tar, now))
        out.write(_ar_member("data.tar.xz", data_tar, now))


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit(f"usage: {sys.argv[0]} <pkg_root> <output.deb>")
    build_deb(sys.argv[1], sys.argv[2])
