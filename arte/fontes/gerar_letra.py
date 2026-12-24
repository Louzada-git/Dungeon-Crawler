"""Letra gótica em pixel dos nomes de chefe e de região: pega a Pirata One (OFL),
pinta cada letra numa grade pequena e devolve uma fonte feita de quadrados.
uso: python3 gerar_letra.py pirata-one.ttf    (escreve jogo/assets/fontes/FundoGotica.ttf)"""
import os
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont

ALTO, P = 26, 64                       # pixels por corpo, unidades por pixel
base = sys.argv[1]
fonte = ImageFont.truetype(base, ALTO)
sobe, desce = fonte.getmetrics()
velha = TTFont(base).getBestCmap()
letras = [c for c in velha if 32 <= c < 0x250]
glifos, larguras, mapa = {".notdef": TTGlyphPen(None).glyph()}, {".notdef": (8 * P, 0)}, {}
for c in letras:
    ch, nome = chr(c), "u%04X" % c
    w = max(1, round(fonte.getlength(ch))) + (0 if ch == " " else 1)
    im = Image.new("L", (w + 12, sobe + desce + 12), 0)
    ImageDraw.Draw(im).text((6, 6), ch, font=fonte, fill=255)
    a = np.asarray(im) > 118
    caneta = TTGlyphPen(None)
    for y in range(a.shape[0]):
        x = 0
        while x < a.shape[1]:
            if not a[y, x]:
                x += 1
                continue
            x1 = x
            while x1 < a.shape[1] and a[y, x1]:
                x1 += 1
            X0, X1, Y1 = (x - 6) * P, (x1 - 6) * P, (sobe + 6 - y) * P
            caneta.moveTo((X0, Y1 - P)); caneta.lineTo((X0, Y1)); caneta.lineTo((X1, Y1)); caneta.lineTo((X1, Y1 - P)); caneta.closePath()
            x = x1
    glifos[nome] = caneta.glyph()
    larguras[nome] = (w * P, 0)
    mapa[c] = nome
fb = FontBuilder(ALTO * P, isTTF=True)
fb.setupGlyphOrder(list(glifos))
fb.setupCharacterMap(mapa)
fb.setupGlyf(glifos)
g = fb.font["glyf"]
fb.setupHorizontalMetrics({n: (larguras[n][0], getattr(g[n], "xMin", 0) or 0) for n in glifos})
fb.setupHorizontalHeader(ascent=sobe * P, descent=-desce * P)
fb.setupNameTable({"familyName": "Fundo Gotica", "styleName": "Regular", "licenseDescription": "SIL Open Font License 1.1", "copyright": "Derived from Pirata One, Copyright (c) 2012 Rodrigo Fuenzalida, Nicolas Massi"})
fb.setupOS2(sTypoAscender=sobe * P, sTypoDescender=-desce * P, usWinAscent=sobe * P, usWinDescent=desce * P)
fb.setupPost()
fb.save(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../jogo/assets/fontes/FundoGotica.ttf"))
print(len(letras), "letras")
