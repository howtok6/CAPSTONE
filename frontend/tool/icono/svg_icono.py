# Ícono de «Vía»: una V blanca con contorno celeste sobre una ciudad
# isométrica de bloques con la paleta «Pastel» del mapa de la app, y una ruta
# celeste por las calles que pasa bajo la punta de la V. Diseño aprobado el
# 1-dic-2026. Lo usa exportar_icono.py.
import random


# Paleta «Pastel» del mapa de la app (lib/mapa_low_poly.dart)
FONDO = '#F3EAE3'; CALLE = '#FFFFFF'; AVENIDA = '#FFE8D6'
LILA = '#D7C3E3'; CELESTE_CLARO = '#A9CFF5'; DURAZNO = '#FFE8D6'; VERDE = '#B7E4C7'
BLANCO_ED = '#FBF8F4'
CELESTE = '#1FA4E0'      # contorno de la V
CELESTE_RUTA = '#35B3EC'

C30, S30 = 0.8660254, 0.5
S = 46.0                 # px por unidad de la grilla (en 1024)
CX, CY = 512.0, 846.0    # pantalla del cruce (0,0): bajo la punta de la V
P = 4                    # periodo: manzana de 3 + calle de 1


def iso(gx, gy, z=0.0):
    return (CX + (gx - gy) * C30 * S, CY + (gx + gy) * S30 * S - z * S)


def mix(hex_, other, t):
    a = [int(hex_[i:i + 2], 16) for i in (1, 3, 5)]
    b = [int(other[i:i + 2], 16) for i in (1, 3, 5)]
    return '#' + ''.join(f'{round(x + (y - x) * t):02X}' for x, y in zip(a, b))


def poly(pts, fill, extra=''):
    d = ' '.join(f'{x:.1f},{y:.1f}' for x, y in pts)
    return f'<polygon points="{d}" fill="{fill}"{extra}></polygon>'


def visible(pts, m=120):
    return any(-m <= x <= 1024 + m and -m <= y <= 1024 + m for x, y in pts)


RUTA = [(-26, 0), (0, 0), (0, -4), (26, -4)]

# manzanas junto a la ruta (delante de ella en pantalla): edificios bajos
def junto_a_ruta(bx, by):
    return (by == 0 and bx < 0) or (bx == 0 and by in (-1, 0)) or (by == -1 and bx >= 0) or (bx == -1 and by == 0)


def edificios():
    rnd = random.Random(7)
    cajas = []
    for bx in range(-9, 6):
        for by in range(-11, 5):
            x0, y0 = bx * P + 0.5, by * P + 0.5
            x1, y1 = x0 + 3, y0 + 3
            esquina = [iso(x0, y0), iso(x1, y0), iso(x1, y1), iso(x0, y1)]
            if not visible(esquina, 260):
                continue
            if (bx, by) in ((0, 0), (-3, -2), (2, -4)):
                cajas.append(('parque', x0, y0, x1, y1, 0.0, VERDE))
                continue
            bajo = junto_a_ruta(bx, by)
            modo = rnd.random()
            if modo < 0.35:
                partes = [(x0, y0, x1, y1)]
            elif modo < 0.7:
                xm = x0 + 1.45
                partes = [(x0, y0, xm, y1), (xm + 0.12, y0, x1, y1)]
            else:
                xm, ym = x0 + 1.45, y0 + 1.45
                partes = [(x0, y0, xm, ym), (xm + 0.12, y0, x1, ym),
                          (x0, ym + 0.12, xm, y1), (xm + 0.12, ym + 0.12, x1, y1)]
            for (a, b, c, d) in partes:
                if bajo:
                    h = rnd.uniform(0.45, 0.85)
                else:
                    h = rnd.choice([rnd.uniform(0.7, 1.6), rnd.uniform(1.4, 2.6), rnd.uniform(2.4, 4.2)])
                if h > 2.3:
                    col = CELESTE_CLARO
                elif h > 1.2:
                    col = rnd.choice([LILA, LILA, BLANCO_ED])
                else:
                    col = rnd.choice([DURAZNO, BLANCO_ED, LILA])
                cajas.append(('caja', a, b, c, d, h, col))
    # Manzanas extra para las capas del ícono adaptativo, que muestran más
    # ciudad alrededor. Usan otro generador para no cambiar las del diseño
    # aprobado.
    rnd2 = random.Random(11)
    for bx in range(-13, 10):
        for by in range(-15, 10):
            if -9 <= bx < 6 and -11 <= by < 5:
                continue
            x0, y0 = bx * P + 0.5, by * P + 0.5
            x1, y1 = x0 + 3, y0 + 3
            esquina = [iso(x0, y0), iso(x1, y0), iso(x1, y1), iso(x0, y1)]
            if not visible(esquina, 420):
                continue
            xm = x0 + 1.45
            for (a, b, c, d) in [(x0, y0, xm, y1), (xm + 0.12, y0, x1, y1)]:
                h = rnd2.choice([rnd2.uniform(0.7, 1.6), rnd2.uniform(1.4, 2.6), rnd2.uniform(2.4, 4.2)])
                col = CELESTE_CLARO if h > 2.3 else rnd2.choice([LILA, BLANCO_ED, DURAZNO])
                cajas.append(('caja', a, b, c, d, h, col))
    cajas.sort(key=lambda k: (k[1] + k[2] + k[3] + k[4]))
    return cajas


def caja_svg(k):
    tipo, x0, y0, x1, y1, h, col = k
    if tipo == 'parque':
        o = [poly([iso(x0, y0), iso(x1, y0), iso(x1, y1), iso(x0, y1)], col)]
        rnd = random.Random(int(x0 * 31 + y0 * 17))
        for i in range(5):
            gx, gy = rnd.uniform(x0 + 0.5, x1 - 0.5), rnd.uniform(y0 + 0.5, y1 - 0.5)
            x, y = iso(gx, gy)
            o.append(f'<ellipse cx="{x:.1f}" cy="{y + 3:.1f}" rx="15" ry="7" fill="{mix(col, "#5C5470", 0.18)}" opacity="0.5"></ellipse>')
            o.append(f'<circle cx="{x:.1f}" cy="{y - 13:.1f}" r="15" fill="{mix(col, "#5C5470", 0.08)}"></circle>')
            o.append(f'<circle cx="{x - 4:.1f}" cy="{y - 17:.1f}" r="7" fill="{mix(col, "#FFFFFF", 0.35)}"></circle>')
        return ''.join(o)
    top = [iso(x0, y0, h), iso(x1, y0, h), iso(x1, y1, h), iso(x0, y1, h)]
    izq = [iso(x0, y1, 0), iso(x1, y1, 0), iso(x1, y1, h), iso(x0, y1, h)]
    der = [iso(x1, y0, 0), iso(x1, y1, 0), iso(x1, y1, h), iso(x1, y0, h)]
    return (poly(izq, mix(col, '#5C5470', 0.10)) + poly(der, mix(col, '#5C5470', 0.22))
            + poly(top, mix(col, '#FFFFFF', 0.30)))


def icono_svg(size, sufijo, pad=0, capa='todo'):
    # pad: px extra de ciudad alrededor del diseño de 1024 (capas adaptativas);
    # capa: 'todo', 'fondo' (ciudad y ruta, sin V) o 'v' (solo la V, fondo transparente)
    vb = f'{-pad} {-pad} {1024 + 2 * pad} {1024 + 2 * pad}'
    o = [f'<svg width="{size}" height="{size}" viewBox="{vb}" role="img" aria-label="Ícono de Vía: una V blanca con borde celeste sobre una ciudad pastel con una ruta celeste" '
         f'style="display: block">']
    o.append(f'<defs><filter id="sombraV{sufijo}" x="-20%" y="-20%" width="140%" height="150%">'
             f'<feDropShadow dx="0" dy="16" stdDeviation="16" flood-color="#5C5470" flood-opacity="0.30"></feDropShadow></filter>'
             f'<filter id="difusa{sufijo}" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="14"></feGaussianBlur></filter>'
             f'<clipPath id="recorte{sufijo}"><rect x="{-pad}" y="{-pad}" width="{1024 + 2 * pad}" height="{1024 + 2 * pad}"></rect></clipPath></defs>')
    o.append(f'<g clip-path="url(#recorte{sufijo})">')
    if capa != 'v':
        o.append(f'<rect x="{-pad}" y="{-pad}" width="{1024 + 2 * pad}" height="{1024 + 2 * pad}" fill="{FONDO}"></rect>')
        ciudad(o, sufijo)
    if capa != 'fondo':
        # V: relleno blanco, contorno celeste
        v = 'M214 214 L392 214 L512 556 L632 214 L810 214 L588 792 L436 792 Z'
        o.append(f'<path d="{v}" fill="#FFFFFF" stroke="{CELESTE}" stroke-width="34" stroke-linejoin="round" filter="url(#sombraV{sufijo})"></path>')
    o.append('</g></svg>')
    return ''.join(o)


def ciudad(o, sufijo):
    # calles (franjas de una unidad) y algunas avenidas
    for k in range(-14, 10):
        for eje in ('x', 'y'):
            c = k * P
            col = AVENIDA if k in (-2, 2) else CALLE
            if eje == 'x':
                pts = [iso(c - 0.5, -60), iso(c + 0.5, -60), iso(c + 0.5, 40), iso(c - 0.5, 40)]
            else:
                pts = [iso(-60, c - 0.5), iso(40, c - 0.5), iso(40, c + 0.5), iso(-60, c + 0.5)]
            o.append(poly(pts, col))
    # ruta celeste por las calles (bajo los edificios que quedan delante)
    pts = ' '.join(f'{x:.1f},{y:.1f}' for x, y in (iso(a, b) for a, b in RUTA))
    o.append(f'<polyline points="{pts}" fill="none" stroke="#FFFFFF" stroke-width="44" stroke-linecap="round" stroke-linejoin="round"></polyline>')
    o.append(f'<polyline points="{pts}" fill="none" stroke="{CELESTE_RUTA}" stroke-width="24" stroke-linecap="round" stroke-linejoin="round"></polyline>')
    # punto de la ruta bajo la punta de la V
    x, y = iso(0, 0)
    o.append(f'<ellipse cx="{x:.1f}" cy="{y + 6:.1f}" rx="130" ry="40" fill="#5C5470" opacity="0.22" filter="url(#difusa{sufijo})"></ellipse>')
    for k in edificios():
        o.append(caja_svg(k))
