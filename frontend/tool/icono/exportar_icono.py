# Exporta el ícono de «Vía» (svg_icono.py) a todos los tamaños de la app:
# Android (clásico + adaptativo), web, iOS, macOS y Windows.
#
#   python tool\icono\exportar_icono.py      (desde frontend\)
#
# Chrome (o Edge) dibuja el SVG a 1024 px y Pillow genera cada tamaño.
import os
import shutil
import subprocess
import sys
import tempfile

from PIL import Image

AQUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, AQUI)
import svg_icono as g  # noqa: E402

RAIZ = os.path.abspath(os.path.join(AQUI, '..', '..'))  # frontend\
NAVEGADORES = [
    r'C:\Program Files\Google\Chrome\Application\chrome.exe',
    r'C:\Program Files (x86)\Google\Chrome\Application\chrome.exe',
    r'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe',
]
NAVEGADOR = next(p for p in NAVEGADORES if os.path.exists(p))
TMP = tempfile.mkdtemp(prefix='icono-via-')


def dibujar(nombre, pad=0, capa='todo'):
    """El SVG del ícono como imagen RGBA de 1024 px."""
    svg = os.path.join(TMP, nombre + '.svg')
    with open(svg, 'w', encoding='utf-8') as f:
        f.write(g.icono_svg(1024, nombre, pad=pad, capa=capa)
                .replace('<svg ', '<svg xmlns="http://www.w3.org/2000/svg" ', 1))
    png = os.path.join(TMP, nombre + '.png')
    subprocess.run([
        NAVEGADOR, '--headless=new', '--disable-gpu', '--hide-scrollbars',
        '--force-device-scale-factor=1', '--default-background-color=00000000',
        '--window-size=1024,1024', f'--user-data-dir={os.path.join(TMP, "perfil")}',
        f'--screenshot={png}', 'file:///' + svg.replace('\\', '/'),
    ], check=True, capture_output=True, timeout=120)
    im = Image.open(png).convert('RGBA')
    if im.size != (1024, 1024):
        raise SystemExit(f'El navegador entregó {im.size} para {nombre}')
    return im


def guardar(im, ruta, size, opaco=False):
    destino = os.path.join(RAIZ, *ruta.split('/'))
    os.makedirs(os.path.dirname(destino), exist_ok=True)
    out = im.resize((size, size), Image.LANCZOS)
    if opaco:  # iOS no acepta canal alfa
        fondo = Image.new('RGB', out.size, g.FONDO)
        fondo.paste(out, mask=out.split()[3])
        out = fondo
    out.save(destino, optimize=True)
    return destino


completo = dibujar('completo')
fondo = dibujar('fondo', pad=256, capa='fondo')        # 108 dp: el diseño ocupa los 72 dp del centro
frente = dibujar('frente', pad=256, capa='v')
mascarable = dibujar('mascarable', pad=128)            # web: zona segura del 80 %

archivos = []
res = 'android/app/src/main/res'
for dpi, clasico in [('mdpi', 48), ('hdpi', 72), ('xhdpi', 96), ('xxhdpi', 144), ('xxxhdpi', 192)]:
    archivos.append(guardar(completo, f'{res}/mipmap-{dpi}/ic_launcher.png', clasico))
    capa = clasico * 108 // 48
    archivos.append(guardar(fondo, f'{res}/mipmap-{dpi}/ic_launcher_background.png', capa))
    archivos.append(guardar(frente, f'{res}/mipmap-{dpi}/ic_launcher_foreground.png', capa))
adaptativo = os.path.join(RAIZ, 'android', 'app', 'src', 'main', 'res', 'mipmap-anydpi-v26', 'ic_launcher.xml')
os.makedirs(os.path.dirname(adaptativo), exist_ok=True)
with open(adaptativo, 'w', encoding='utf-8', newline='\n') as f:
    f.write('<?xml version="1.0" encoding="utf-8"?>\n'
            '<!-- Ícono adaptativo de Vía: la ciudad pastel con la ruta de fondo y la V al frente.\n'
            '     Se genera con tool/icono/exportar_icono.py. -->\n'
            '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
            '    <background android:drawable="@mipmap/ic_launcher_background" />\n'
            '    <foreground android:drawable="@mipmap/ic_launcher_foreground" />\n'
            '</adaptive-icon>\n')
archivos.append(adaptativo)

archivos.append(guardar(completo, 'web/favicon.png', 16))
archivos.append(guardar(completo, 'web/icons/Icon-192.png', 192))
archivos.append(guardar(completo, 'web/icons/Icon-512.png', 512))
archivos.append(guardar(mascarable, 'web/icons/Icon-maskable-192.png', 192))
archivos.append(guardar(mascarable, 'web/icons/Icon-maskable-512.png', 512))

ios = 'ios/Runner/Assets.xcassets/AppIcon.appiconset'
for nombre, size in [('1024x1024@1x', 1024), ('20x20@1x', 20), ('20x20@2x', 40), ('20x20@3x', 60),
                     ('29x29@1x', 29), ('29x29@2x', 58), ('29x29@3x', 87), ('40x40@1x', 40),
                     ('40x40@2x', 80), ('40x40@3x', 120), ('60x60@2x', 120), ('60x60@3x', 180),
                     ('76x76@1x', 76), ('76x76@2x', 152), ('83.5x83.5@2x', 167)]:
    archivos.append(guardar(completo, f'{ios}/Icon-App-{nombre}.png', size, opaco=True))

mac = 'macos/Runner/Assets.xcassets/AppIcon.appiconset'
for size in (16, 32, 64, 128, 256, 512, 1024):
    archivos.append(guardar(completo, f'{mac}/app_icon_{size}.png', size))

ico = os.path.join(RAIZ, 'windows', 'runner', 'resources', 'app_icon.ico')
completo.resize((256, 256), Image.LANCZOS).save(
    ico, sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
archivos.append(ico)

archivos.append(guardar(completo, 'tool/icono/icono-via-1024.png', 1024, opaco=True))

shutil.rmtree(TMP, ignore_errors=True)
print(f'{len(archivos)} archivos generados')
