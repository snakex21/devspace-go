"""Pack the release assets reproducibly and write SHA256SUMS.

    python tools/package.py <windows bin dir> <cross dir> <out dir>

<windows bin dir> holds devspace-gui.exe and devspace.exe (already passed
through tools/repro_pe.py); <cross dir> is zig-out/cross from
`zig build cross` (one folder per package: linux-x64, linux-arm64,
macos-x64, macos-arm64).

Writes to <out dir>:
  devspace-gui.exe, devspace.exe       bare, as in 3.0.0: the 3.0.0 updater
                                       downloads exactly these two names
  devspace-windows-x64.zip             both exes + NOTICE.md
  devspace-linux-x64.tar.gz, devspace-linux-arm64.tar.gz,
  devspace-macos-x64.tar.gz, devspace-macos-arm64.tar.gz
                                       devspace-<name>/devspace (0755) + NOTICE.md
  SHA256SUMS                           "<sha256>  <file>" for every file above

Archives are byte-for-byte reproducible: sorted entries, fixed times
(1980-01-01 in the zip, 0 in tar and gzip), owner 0/0, fixed modes.
"""
import gzip
import hashlib
import io
import os
import shutil
import sys
import tarfile
import zipfile

POSIX = ["linux-x64", "linux-arm64", "macos-x64", "macos-arm64"]
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def write_zip(path, files):
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for name, src in sorted(files):
            info = zipfile.ZipInfo(name, date_time=(1980, 1, 1, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = 0o644 << 16
            info.create_system = 0
            with open(src, "rb") as f:
                z.writestr(info, f.read(), compresslevel=9)


def write_tgz(path, files):
    raw = io.BytesIO()
    with tarfile.open(fileobj=raw, mode="w", format=tarfile.GNU_FORMAT) as t:
        dirs = sorted({os.path.dirname(n) for n, _, _ in files})
        for d in dirs:
            ti = tarfile.TarInfo(d)
            ti.type = tarfile.DIRTYPE
            ti.mode = 0o755
            ti.mtime = 0
            ti.uid = ti.gid = 0
            ti.uname = ti.gname = ""
            t.addfile(ti)
        for name, src, mode in sorted(files):
            data = open(src, "rb").read()
            ti = tarfile.TarInfo(name)
            ti.size = len(data)
            ti.mode = mode
            ti.mtime = 0
            ti.uid = ti.gid = 0
            ti.uname = ti.gname = ""
            t.addfile(ti, io.BytesIO(data))
    with open(path, "wb") as f:
        with gzip.GzipFile(filename="", mode="wb", fileobj=f, mtime=0, compresslevel=9) as g:
            g.write(raw.getvalue())


def main():
    if len(sys.argv) != 4:
        raise SystemExit(__doc__)
    win, cross, out = sys.argv[1:]
    os.makedirs(out, exist_ok=True)
    notice = os.path.join(ROOT, "NOTICE.md")
    names = []
    for exe in ("devspace-gui.exe", "devspace.exe"):
        shutil.copyfile(os.path.join(win, exe), os.path.join(out, exe))
        names.append(exe)
    z = "devspace-windows-x64.zip"
    write_zip(os.path.join(out, z), [("devspace-gui.exe", os.path.join(win, "devspace-gui.exe")),
                                     ("devspace.exe", os.path.join(win, "devspace.exe")),
                                     ("NOTICE.md", notice)])
    names.append(z)
    for p in POSIX:
        binary = os.path.join(cross, p, "devspace")
        if not os.path.exists(binary):
            raise SystemExit(f"{binary} missing: zig build cross -Doptimize=ReleaseSafe")
        top = f"devspace-{p}"
        tgz = f"{top}.tar.gz"
        write_tgz(os.path.join(out, tgz), [(f"{top}/devspace", binary, 0o755), (f"{top}/NOTICE.md", notice, 0o644)])
        names.append(tgz)
    lines = "".join(f"{sha256(os.path.join(out, n))}  {n}\n" for n in sorted(names))
    with open(os.path.join(out, "SHA256SUMS"), "w", newline="\n") as f:
        f.write(lines)
    if len(lines.encode()) > 64 * 1024:
        raise SystemExit("SHA256SUMS over 64 KB: the 3.0.0 updater would refuse it")
    print(lines, end="")


if __name__ == "__main__":
    main()
