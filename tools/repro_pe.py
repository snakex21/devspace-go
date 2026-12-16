"""Make a release exe byte-for-byte reproducible.

The linker stamps the build time into the PE header and the debug
directory, and a random id for the (not shipped) PDB. Two builds of the
same commit differ only there. This sets the time stamps to 0 and the PDB
id to a hash of the rest of the file, so the same source gives the same
SHA256.

    python tools/repro_pe.py zig-out/bin/devspace.exe zig-out/bin/devspace-gui.exe
"""
import hashlib
import struct
import sys


def normalize(path):
    a = bytearray(open(path, "rb").read())
    pe = struct.unpack_from("<I", a, 0x3C)[0]
    if a[pe:pe + 4] != b"PE\0\0":
        raise SystemExit(f"{path}: not a PE file")
    opt = pe + 24
    magic = struct.unpack_from("<H", a, opt)[0]
    dirs = opt + (112 if magic == 0x20B else 96)
    nsec = struct.unpack_from("<H", a, pe + 6)[0]
    sec_at = opt + struct.unpack_from("<H", a, pe + 20)[0]
    secs = [struct.unpack_from("<8sIIII", a, sec_at + 40 * i) for i in range(nsec)]

    def file_off(rva):
        for _, vsize, va, rsize, raw in secs:
            if va <= rva < va + max(vsize, rsize):
                return rva - va + raw
        return None

    struct.pack_into("<I", a, pe + 8, 0)  # COFF TimeDateStamp
    guids = []
    rva, size = struct.unpack_from("<II", a, dirs + 6 * 8)  # IMAGE_DIRECTORY_ENTRY_DEBUG
    o = file_off(rva) if rva else None
    if o is not None:
        for k in range(size // 28):
            e = o + 28 * k
            struct.pack_into("<I", a, e + 4, 0)  # entry TimeDateStamp
            typ, _, _, ptr = struct.unpack_from("<IIII", a, e + 12)
            if typ == 2 and a[ptr:ptr + 4] == b"RSDS":  # CodeView: PDB GUID
                a[ptr + 4:ptr + 20] = bytes(16)
                guids.append(ptr + 4)
    h = hashlib.sha256(a).digest()[:16]
    for g in guids:
        a[g:g + 16] = h
    open(path, "wb").write(a)


if __name__ == "__main__":
    for p in sys.argv[1:]:
        normalize(p)
