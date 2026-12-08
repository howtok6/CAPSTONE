"""Funciones puras del generador de simulaciones fijas de la app (scripts/app/simulaciones_fijas.py).

Las corridas completas toman minutos con la red del área; aquí solo se prueba lo que no necesita SUMO.
"""
import importlib.util
import os

RUTA = os.path.join(os.path.dirname(__file__), "..", "scripts", "app", "simulaciones_fijas.py")
_spec = importlib.util.spec_from_file_location("simulaciones_fijas", RUTA)
sf = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(sf)


def test_categoria_de_cada_senal():
    assert [sf.categoria(c) for c in "GgyYurRsO"] == ["g", "g", "y", "y", "y", "r", "r", "r", "o"]


def test_nivel_usa_los_umbrales_del_backend():
    libre = 10.0
    assert sf.nivel(None, libre) == "0"
    assert sf.nivel(6.0, libre) == "1"   # 0,60 >= 0,55
    assert sf.nivel(5.5, libre) == "1"
    assert sf.nivel(4.0, libre) == "2"   # 0,40
    assert sf.nivel(3.0, libre) == "2"
    assert sf.nivel(2.9, libre) == "3"
    assert sf.nivel(1.0, 0) == "0"


def test_colores_por_segundo_desde_los_cambios():
    # El enlace 1: verde desde 0, amarillo desde 3, rojo desde 5, verde desde 8.
    cambios = [(0, "rGr"), (3, "ryr"), (5, "rrr"), (8, "GGG")]
    assert sf.colores_por_segundo(cambios, 1, 0, 10) == "gggyyrrrgg"
    # Empezando a la mitad, toma el estado vigente.
    assert sf.colores_por_segundo(cambios, 1, 4, 7) == "yrr"
    # Un enlace que no existe en el estado queda apagado.
    assert sf.colores_por_segundo(cambios, 5, 0, 2) == "oo"


def test_coordenadas_en_enteros_y_nombres_cortos():
    assert sf.r5(-33.428811) == -3342881
    assert sf.acortar("Avenida Providencia") == "Av. Providencia"
    assert sf.acortar("Avenida Libertador Bernardo O&apos;Higgins") == "Alameda"


def test_pares_dentro_del_area():
    for clave, (o_nom, (olat, olon), d_nom, (dlat, dlon)) in sf.PARES.items():
        for lat, lon in ((olat, olon), (dlat, dlon)):
            assert -33.45 < lat < -33.38 and -70.65 < lon < -70.50, clave
        assert o_nom and d_nom
