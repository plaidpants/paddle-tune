#!/usr/bin/env python3
"""Which songs were played? Reads the signature in the rainbow of Paddle Tune's
final score screen (version 47 and later) from a picture of it:

    python3 signature.py picture.png

See XSign (bank 4) and SpLine (bank 2) in game.asm. In the picture on the
screen, line k (0 to 123) has the colour (k - 1 + F + C) | 4, where F is the
frame, the same for all lines, and C is a bit of the signature. So the 0s and 1s
come in pairs of lines, one of which shows the difference. All 256 F are tried;
the checksum and the distance from the right colours pick one.
"""
import sys

# Stella's NTSC colours, in the order of the chip ($00, $02, $04 ...)
PAL = bytes.fromhex(
"0000003F3F3E6464637F7F7EA2A2A1BABAB9D2D2D1EAEAE93D3D005B5B097B7B15999920"
"B4B42ACDCD34E6E63EFCFC47712300863D0B995718AD6F26BD8632CD9B3EDCB049EAC254"
"8615009A2F0EAE481EC0612FD1773EE08D4DEFA25BFDB5688A00009E1312B12827C23D3C"
"D25150E26463EF7574FD86857900588D126EA02784B13B98C04EAAD061BCDD71CCEA82DC"
"4500785D128F7227A4883BB99B4ECAAE61DCBF71ECD082FB0E00852913994328AD5D3DBF"
"7451D08B64DFA175EEB586FB00008A12139D2428B0373DC14951D15A64E06A75EE7986FB"
"00157D123193244CA73767BB4980CC5A97DD6AAEED79C2FB00275812457424628D377EA7"
"4997BE5AB0D46AC7E879DDFB00352612574224765D37957649B18E5ACCA56AE5BB79FDCF"
"003900135B122879273D973C51B35064CD6375E67486FD850E32002B5411477323639336"
"7DB04895CB59ADE569C2FD78272E00454E0F626B217E883397A343B0BC53C7D462DDEA70"
"3D23005E420D7B5F1D997B2DB4963BCDAF4AE6C757FDDD64")
PAL = [tuple(PAL[i:i + 3]) for i in range(0, 384, 3)]
ROWS = [0, 1, 2, 3, 4, 6, 7, 8, 9, 10]


def first(row):                         # first line of a picture row
    return row * 11 if row < 5 else 69 + (row - 6) * 11


def lines_of(im, shift=0, stretch=0):
    """The colour of the 124 lines, None where nothing is lit. shift and stretch,
    in lines: move the places a little, and pull the last line further down"""
    im = im.convert("RGB")
    w, h = im.size
    px = im.load()
    step = max(1, w // 400)
    lit = [sum(max(px[x, y]) > 40 for x in range(0, w, step)) >= 4 for y in range(h)]
    seg, y = [], 0
    while y < h:
        if lit[y]:
            e = y
            while e < h and lit[e]:
                e += 1
            seg.append((y, e))
            y = e
        y += 1
    # the two words: about equally high, 14 lines of 55 apart
    best = None
    for a, b in zip(seg, seg[1:]):
        ha, hb, gap = a[1] - a[0], b[1] - b[0], b[0] - a[1]
        if ha > 60 and abs(ha - hb) < .06 * ha and .18 < gap / ha < .33:
            best = a, b
    if not best:
        raise SystemExit("no complete final score screen in this picture")
    # line 0 is black, so the first word starts with line 1
    pitch = (best[1][0] - best[0][0]) / 68
    y0 = best[0][0] - pitch
    out = []
    for k in range(124):
        if k == 0 or 55 <= k < 69:
            out.append(None)
            continue
        y = min(h - 1, max(0, int(y0 + (k + .5 + shift + stretch * k / 123) * pitch)))
        c = sorted((px[x, y] for x in range(0, w, step) if max(px[x, y]) > 40), key=sum)
        out.append(c[len(c) // 2] if c else None)
    return out


def dist(a, b):
    return sum((p - q) ** 2 for p, q in zip(a, b))


def checksum(b):
    s = 0x5A
    for v in reversed(b):
        s = ((s << 1 | s >> 7) & 255) ^ v
        s = s + 0x1D & 255
    return s


def decode(col, top=3):
    """[(mean distance, frame, bytes or None)], best first"""
    res = []
    for F in range(256):
        err, n, five = 0, 0, {}
        for r in ROWS:
            v = 0
            f = first(r)
            groups = [(None, [f])] + [(i, [f + 1 + 2 * i, f + 2 + 2 * i]) for i in range(5)]
            for i, ks in groups:
                e = [0, 0]
                for k in ks:
                    if col[k] is None or k == 0:
                        continue
                    n += 1
                    for c in 0, 1:
                        e[c] += dist(col[k], PAL[((k - 1 + F + c & 255) | 4) >> 1])
                if i is None:
                    err += e[0]
                else:
                    err += min(e)
                    v |= (e[1] < e[0]) << i
            five[r] = v
        o = [five[r] for r in reversed(ROWS)]           # as XSign writes them
        b = [o[8 - 2 * x] & 15 | (o[9 - 2 * x] & 15) << 4 for x in range(5)]
        chk = sum((v >> 4) << i for i, v in enumerate(o))
        res.append((err / max(1, n), F, b if chk == checksum(b) else None, o))
    res.sort(key=lambda q: q[0])
    return res


def bcd_back(code, n):                  # the code n songs earlier
    return "%02d%s" % ((int(code[:2]) - 37 * n) % 100, code[2:])


def report(b):
    code = "%02X%02X" % (b[0], b[1])
    level = (b[2] & 127) + 1
    players = "one player" if not b[2] & 128 else \
        "two players, a score each" if b[4] & 128 else "two players together"
    print("Version %d, %s" % (b[4] & 127, players))
    print("Last song (lost): %02d%s" % (level, code))
    s = b[3] >> 5
    if s == 0:
        start = (b[3] & 31) + 1
        print("Started at level %d, new songs" % start)
        n = level - start
    else:
        n = s - 2
        if s == 7:
            n = max(5, 0)
            print("Started from a code, 5 songs or more before this one")
        else:
            print("Started from a code")
    print("Songs, first to last:" if s != 7 else "The last ones:",
          " ".join("%02d%s" % (level - i, bcd_back(code, i)) for i in range(n, -1, -1) if level - i > 0))


def main():
    from PIL import Image
    im = Image.open(sys.argv[1])
    res = []
    for shift in 0, .15, -.15, .3, -.3:         # (a small picture is hard to hit)
        for stretch in 0, .3, -.3:
            res += decode(lines_of(im, shift, stretch))[:2]
    res.sort(key=lambda q: q[0])
    limit = 3 * res[0][0] + 60
    good = [q for q in res if q[2] and q[0] <= limit]
    if not good:
        print("No signature found (before version 47, or too blurred). Best match: distance %.0f, frame %d"
              % res[0][:2])
        return 1
    report(good[0][2])
    others = {tuple(q[2]) for q in good} - {tuple(good[0][2])}
    if others:
        print("(not certain: %d other reading(s) fit nearly as well)" % len(others))


if __name__ == "__main__":
    sys.exit(main())
