# Génère freemdstudio.svg (grand) : page crème, titre FREE, loupe transparente qui grossit la ligne « MD ».
import sys
TITRE_ECHELLE = float(sys.argv[1]) if len(sys.argv) > 1 else 0.9
def F(x): return f'M{x} 0 H{x+80} V24 H{x+26} V45 H{x+66} V67 H{x+26} V110 H{x} Z'
def E(x): return f'M{x} 0 H{x+76} V24 H{x+26} V43 H{x+68} V66 H{x+26} V86 H{x+78} V110 H{x} Z'
def R(x): return f'M{x} 0 H{x+48} A34 34 0 0 1 {x+48} 68 H{x+26} V110 H{x} Z M{x+26} 23 V45 H{x+46} A11 11 0 0 0 {x+46} 23 Z'
def Rjambe(x): return f'M{x+36} 60 H{x+64} L{x+90} 110 H{x+60} Z'
free = ' '.join([F(0), R(98), E(206), E(300)])
M='M437 625 V495 H472 L497 545 L522 495 H557 V625 H525 V550 L497 600 L469 550 V625 Z'
D='M575 495 H620 A65 65 0 0 1 620 625 H575 Z M607 523 V597 H618 A37 37 0 0 0 618 523 Z'
INK, RED, LINE = '#1C2B45', '#D9482B', '#DDD2BF'
cx, cy, r = 585, 600, 168
x0, ty = 214, 214
th = 110 * TITRE_ECHELLE
rows = [ty + th + 50 + i * 58 for i in range(8)]          # lignes de la page
widths = [600, 600, 600, 600, 600, 600, 330, 230]
lignes = '\n'.join(f'<rect x="{x0}" y="{y}" width="{w}" height="24" rx="12"/>' for y, w in zip(rows, widths))
# Dans la lentille : les mêmes lignes, grossies 1,4 fois autour du centre ; celle du centre devient « MD ».
G = 1.4
mag = []
for y, w in zip(rows, widths):
    yc = y + 12
    my = cy + G * (yc - cy)
    if abs(my - cy) < 40:            # bande occupée par MD
        continue
    mag.append(f'<rect x="{cx - 260}" y="{my - 12*G:.0f}" width="520" height="{24*G:.0f}" rx="{12*G:.0f}"/>')
mag = '\n'.join(mag)
svg = f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024">
<defs>
  <linearGradient id="paper" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FBF6EC"/><stop offset="1" stop-color="#F2EADB"/></linearGradient>
  <radialGradient id="verre" cx=".38" cy=".32" r=".8"><stop offset="0" stop-color="#FFFFFF" stop-opacity=".55"/><stop offset=".6" stop-color="#FFFFFF" stop-opacity=".18"/><stop offset="1" stop-color="#FFFFFF" stop-opacity="0"/></radialGradient>
  <clipPath id="lens"><circle cx="{cx}" cy="{cy}" r="{r}"/></clipPath>
  <mask id="hors"><rect width="1024" height="1024" fill="#fff"/><circle cx="{cx}" cy="{cy}" r="{r}" fill="#000"/></mask>
</defs>
<rect x="100" y="100" width="824" height="824" rx="185" fill="url(#paper)"/>
<g transform="translate({x0} {ty}) scale({TITRE_ECHELLE})" fill="{RED}">
  <path fill-rule="evenodd" d="{free}"/><path d="{Rjambe(98)}"/>
</g>
<g fill="{LINE}" mask="url(#hors)">{lignes}</g>
<g clip-path="url(#lens)">
  <rect x="{cx-r}" y="{cy-r}" width="{2*r}" height="{2*r}" fill="url(#paper)"/>
  <g fill="{LINE}">{mag}</g>
  <circle cx="{cx}" cy="{cy}" r="{r}" fill="url(#verre)"/>
  <g fill="{INK}" fill-rule="evenodd" transform="translate({cx} {cy}) scale(0.84) translate(-558.5 -560)"><path d="{M}"/><path d="{D}"/></g>
</g>
<circle cx="{cx}" cy="{cy}" r="{r-3}" fill="none" stroke="#FFFFFF" stroke-opacity=".7" stroke-width="5"/>
<circle cx="{cx}" cy="{cy}" r="{r}" fill="none" stroke="{INK}" stroke-width="38"/>
<path d="M{cx+134} {cy+134} L{cx+218} {cy+218}" stroke="{INK}" stroke-width="60" stroke-linecap="round"/>
</svg>'''
open('freemdstudio.svg', 'w').write(svg)
