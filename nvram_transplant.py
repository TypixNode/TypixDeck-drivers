#!/usr/bin/env python3
"""Carry the UEFI variable store (boot entries, settings) of the RPI_EFI.fd that is on the board
into a newly built RPI_EFI.fd, so a firmware swap does not reset NVRAM to the build defaults.

With FILE_NVRAM = FALSE (RPi5.dsc) the variables live inside RPI_EFI.fd itself: RPi5.fdf
0x1d0000-0x1f0000 = variable store (0xe000) + event log (0x1000) + FTW working (0x1000) +
FTW spare (0x10000). VarBlockServiceDxe writes that region back into the file on the SD card,
which is why the board's file no longer hashes like the build output.

usage: nvram_transplant.py NEW.fd BOARD.fd OUT.fd [--reference BUILT_ORIGINAL.fd]
  --reference: the build output the board file came from (e.g. RPI_EFI_dpi_auto.fd c9fd2d32);
  the script then proves that BOARD differs from it only inside the NV region.
"""
import hashlib, sys

NV_START, NV_END = 0x1D0000, 0x1F0000
FVH = b"_FVH"

def load(p):
    with open(p, "rb") as f:
        return f.read()

def main(a):
    ref = None
    if "--reference" in a:
        i = a.index("--reference"); ref = load(a[i + 1]); del a[i:i + 2]
    if len(a) != 3:
        sys.exit(__doc__)
    new, board, out = load(a[0]), load(a[1]), a[2]
    if len(new) != len(board) or len(new) < NV_END:
        sys.exit("size mismatch: new %d board %d" % (len(new), len(board)))
    for name, img in (("new", new), ("board", board)):
        if img[NV_START + 0x28:NV_START + 0x2C] != FVH:
            sys.exit("%s: no firmware volume header at 0x%x" % (name, NV_START))
    if ref is not None:
        if len(ref) != len(board):
            sys.exit("reference size mismatch")
        outside = sum(1 for i in range(len(ref)) if (i < NV_START or i >= NV_END) and ref[i] != board[i])
        inside = sum(1 for i in range(NV_START, NV_END) if ref[i] != board[i])
        print("board vs reference: %d bytes differ outside the NV region, %d inside" % (outside, inside))
        if outside:
            sys.exit("board file is not reference + NVRAM: refusing")
    res = new[:NV_START] + board[NV_START:NV_END] + new[NV_END:]
    with open(out, "wb") as f:
        f.write(res)
    print("%s  %s" % (hashlib.sha256(res).hexdigest(), out))

if __name__ == "__main__":
    main(sys.argv[1:])
