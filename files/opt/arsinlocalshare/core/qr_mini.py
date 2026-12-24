"""Minimal, zero-dependency pure-Python QR Code generator (Byte mode, ECC Level L, Versions 1-6).

Enough to encode any local LAN URL up to ~106 bytes into a crisp matrix for Tkinter Canvas & SVG.
"""

from __future__ import annotations

from typing import List, Tuple

# Version specs: (size, data_codewords_L, ec_codewords_per_block_L, alignment_centers)
_VERSIONS: List[Tuple[int, int, int, List[int]]] = [
    (21, 19, 7, []),
    (25, 34, 10, [6, 18]),
    (29, 55, 15, [6, 22]),
    (33, 80, 20, [6, 26]),
    (37, 108, 26, [6, 30]),
    (41, 136, 18, [6, 34]),  # V6 uses 2 blocks of 68 data + 18 EC each
]

# GF(256) tables with primitive polynomial 0x11D
_EXP = [0] * 512
_LOG = [0] * 256
_x = 1
for _i in range(255):
    _EXP[_i] = _x
    _LOG[_x] = _i
    _x <<= 1
    if _x & 0x100:
        _x ^= 0x11D
for _i in range(255, 512):
    _EXP[_i] = _EXP[_i - 255]


def _gf_mul(a: int, b: int) -> int:
    if a == 0 or b == 0:
        return 0
    return _EXP[_LOG[a] + _LOG[b]]


def _rs_generator(degree: int) -> List[int]:
    poly = [1]
    for i in range(degree):
        nxt = [0] * (len(poly) + 1)
        root = _EXP[i]
        for j, coeff in enumerate(poly):
            nxt[j] ^= coeff
            nxt[j + 1] ^= _gf_mul(coeff, root)
        poly = nxt
    return poly


def _rs_encode(data: List[int], ec_len: int) -> List[int]:
    gen = _rs_generator(ec_len)
    res = list(data) + [0] * ec_len
    for i in range(len(data)):
        coef = res[i]
        if coef != 0:
            for j in range(1, len(gen)):
                res[i + j] ^= _gf_mul(gen[j], coef)
    return res[len(data):]


def _format_bits(ec_bits: int, mask_id: int) -> int:
    data = (ec_bits << 3) | mask_id
    rem = data << 10
    gen = 0x537
    for i in range(4, -1, -1):
        if rem & (1 << (i + 10)):
            rem ^= gen << i
    return ((data << 10) | rem) ^ 0x5412


def make_qr_matrix(text: str) -> List[List[bool]]:
    """Return a 2D boolean matrix (True = dark module) including a 2-module quiet zone."""
    raw = text.encode("utf-8")
    # Pick smallest version (1..6) that fits Byte mode: 4-bit mode + 8-bit len + payload + 4-bit term
    ver_idx = -1
    for idx, (_sz, data_cw, _ec_cw, _align) in enumerate(_VERSIONS):
        if len(raw) + 2 <= data_cw:
            ver_idx = idx
            break
    if ver_idx < 0:
        raise ValueError("Text too long for compact QR encoder")

    size, data_cw, ec_cw, align_centers = _VERSIONS[ver_idx]

    # Build bitstream
    bits: List[int] = []
    def push(val: int, length: int) -> None:
        for b in range(length - 1, -1, -1):
            bits.append((val >> b) & 1)

    push(0b0100, 4)  # Byte mode
    push(len(raw), 8)
    for byte in raw:
        push(byte, 8)
    # Terminator
    rem_bits = data_cw * 8 - len(bits)
    push(0, min(4, rem_bits))
    while len(bits) % 8 != 0:
        bits.append(0)

    codewords = [
        int("".join(str(b) for b in bits[i : i + 8]), 2)
        for i in range(0, len(bits), 8)
    ]
    pad_bytes = [0xEC, 0x11]
    p = 0
    while len(codewords) < data_cw:
        codewords.append(pad_bytes[p % 2])
        p += 1

    # Reed-Solomon blocks (V1-V5: 1 block, V6: 2 blocks)
    if ver_idx < 5:
        final_bytes = codewords + _rs_encode(codewords, ec_cw)
    else:
        half = data_cw // 2
        b1, b2 = codewords[:half], codewords[half:]
        e1, e2 = _rs_encode(b1, ec_cw), _rs_encode(b2, ec_cw)
        final_bytes = []
        for i in range(half):
            final_bytes.append(b1[i])
            final_bytes.append(b2[i])
        for i in range(ec_cw):
            final_bytes.append(e1[i])
            final_bytes.append(e2[i])

    # Prepare grid & function mask
    grid = [[False] * size for _ in range(size)]
    is_func = [[False] * size for _ in range(size)]

    def set_func(r: int, c: int, val: bool) -> None:
        if 0 <= r < size and 0 <= c < size:
            grid[r][c] = val
            is_func[r][c] = True

    # Finder patterns + separators
    for fr, fc in ((0, 0), (0, size - 7), (size - 7, 0)):
        for dr in range(-1, 8):
            for dc in range(-1, 8):
                r, c = fr + dr, fc + dc
                if 0 <= r < size and 0 <= c < size:
                    in_outer = 0 <= dr <= 6 and 0 <= dc <= 6
                    on_border = dr in (0, 6) or dc in (0, 6)
                    in_center = 2 <= dr <= 4 and 2 <= dc <= 4
                    set_func(r, c, in_outer and (on_border or in_center))

    # Timing patterns
    for i in range(8, size - 8):
        set_func(6, i, i % 2 == 0)
        set_func(i, 6, i % 2 == 0)

    # Alignment patterns
    for ar in align_centers:
        for ac in align_centers:
            if is_func[ar][ac]:
                continue
            for dr in range(-2, 3):
                for dc in range(-2, 3):
                    val = max(abs(dr), abs(dc)) != 1
                    set_func(ar + dr, ac + dc, val)

    # Dark module & reserve format info areas
    set_func(size - 8, 8, True)
    for i in range(9):
        if i != 6:
            is_func[8][i] = True
            is_func[i][8] = True
    for i in range(8):
        is_func[8][size - 1 - i] = True
        is_func[size - 1 - i][8] = True

    # Place data bits in zig-zag order
    data_bits: List[int] = []
    for byte in final_bytes:
        for b in range(7, -1, -1):
            data_bits.append((byte >> b) & 1)

    bit_idx = 0
    col = size - 1
    upward = True
    while col > 0:
        if col == 6:
            col -= 1
        rows = range(size - 1, -1, -1) if upward else range(size)
        for row in rows:
            for c in (col, col - 1):
                if not is_func[row][c]:
                    val = bool(data_bits[bit_idx]) if bit_idx < len(data_bits) else False
                    grid[row][c] = val
                    bit_idx += 1
        upward = not upward
        col -= 2

    # Apply mask pattern 0: (r + c) % 2 == 0 (clean & fast)
    mask_id = 0
    for r in range(size):
        for c in range(size):
            if not is_func[r][c] and (r + c) % 2 == 0:
                grid[r][c] = not grid[r][c]

    # Write format info (ECC L = 0b01)
    fmt = _format_bits(0b01, mask_id)
    for i in range(6):
        grid[8][i] = bool((fmt >> (14 - i)) & 1)
    grid[8][7] = bool((fmt >> 8) & 1)
    grid[8][8] = bool((fmt >> 7) & 1)
    grid[7][8] = bool((fmt >> 6) & 1)
    for i in range(6):
        grid[5 - i][8] = bool((fmt >> (5 - i)) & 1)

    for i in range(7):
        grid[size - 1 - i][8] = bool((fmt >> (14 - i)) & 1)
    for i in range(8):
        grid[8][size - 8 + i] = bool((fmt >> (7 - i)) & 1)

    # Add quiet zone (2 modules)
    pad = 2
    out_size = size + pad * 2
    out = [[False] * out_size for _ in range(out_size)]
    for r in range(size):
        for c in range(size):
            out[r + pad][c + pad] = grid[r][c]
    return out


def make_qr_svg(text: str, module_px: int = 6) -> str:
    """Render QR code as an inline SVG string."""
    mat = make_qr_matrix(text)
    n = len(mat)
    dim = n * module_px
    rects = []
    for r, row in enumerate(mat):
        for c, cell in enumerate(row):
            if cell:
                rects.append(
                    f'<rect x="{c * module_px}" y="{r * module_px}" '
                    f'width="{module_px}" height="{module_px}" fill="#0f172a"/>'
                )
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {dim} {dim}" '
        f'width="{dim}" height="{dim}" shape-rendering="crispEdges">'
        f'<rect width="100%" height="100%" fill="#ffffff" rx="8"/>'
        + "".join(rects)
        + "</svg>"
    )
