"""Builds the small pixel fonts the cork board uses when zoomed out.

pixel_3x5 (200% zoom; 300% uses pixel_5x7, 400% Wiretap Sans), upper case only (lower case
maps to upper), same character set as pixel_5x7. Writes BMFont .fnt + .png
into assets/ui/. Run from the repo root: python3 tools/art/make_small_fonts.py
"""
from PIL import Image

G3 = {  # 3x5
 'A':"010101111101101",'B':"110101110101110",'C':"011100100100011",'D':"110101101101110",
 'E':"111100110100111",'F':"111100110100100",'G':"011100101101011",'H':"101101111101101",
 'I':"111010010010111",'J':"001001001101010",'K':"101101110101101",'L':"100100100100111",
 'M':"101111111101101",'N':"110101101101101",'O':"010101101101010",'P':"110101110100100",
 'Q':"010101101110011",'R':"110101110101101",'S':"011100010001110",'T':"111010010010010",
 'U':"101101101101111",'V':"101101101101010",'W':"101101111111101",'X':"101101010101101",
 'Y':"101101010010010",'Z':"111001010100111",
 '0':"010101101101010",'1':"010110010010111",'2':"110001010100111",'3':"110001010001110",
 '4':"101101111001001",'5':"111100110001110",'6':"011100110101010",'7':"111001010010010",
 '8':"010101010101010",'9':"010101011001110",
 '$':"011110010011110",',':"000000000010100",'.':"000000000000010",':':"000010000010000",
 '/':"001001010100100",'-':"000000111000000",' ':"000000000000000",'!':"010010010000010",
 '?':"110001010000010","'":"010010000000000",'(':"001010010010001",')':"100010010010100",
 '+':"000010111010000",'%':"101001010100101",'#':"101111101111101",'>':"100010001010100",
 '<':"001010100010001",'=':"000111000111000",'"':"101101000000000",'_':"000000000000111",
 '&':"010101010101011",'*':"000101010101000",';':"000010000010100",
}

def build(name, glyphs, w, h, adv, line):
    chars = list(glyphs)
    cols = 16
    rows = (len(chars) + cols - 1) // cols
    img = Image.new("RGBA", (cols * (w + 1), rows * (h + 1)), (0, 0, 0, 0))
    lines = []
    for i, ch in enumerate(chars):
        bits = glyphs[ch]
        assert len(bits) == w * h, (name, ch)
        x0, y0 = (i % cols) * (w + 1), (i // cols) * (h + 1)
        for j, b in enumerate(bits):
            if b == "1":
                img.putpixel((x0 + j % w, y0 + j // w), (255, 255, 255, 255))
        ids = [ord(ch)] + ([ord(ch.lower())] if ch.isalpha() else [])
        for cid in ids:
            lines.append(f"char id={cid} x={x0} y={y0} width={w} height={h} xoffset=0 yoffset=0 xadvance={adv} page=0 chnl=15")
    img.save(f"assets/ui/{name}.png")
    head = [f'info face="{name}" size=8 bold=0 italic=0 charset="" unicode=1 stretchH=100 smooth=0 aa=0 padding=0,0,0,0 spacing=0,0',
            f'common lineHeight={line} base={h} scaleW={img.width} scaleH={img.height} pages=1 packed=0',
            f'page id=0 file="{name}.png"', f"chars count={len(lines)}"]
    open(f"assets/ui/{name}.fnt", "w").write("\n".join(head + lines) + "\n")

build("pixel_3x5", G3, 3, 5, 4, 6)
