#!/usr/bin/env python3
"""Revisión de los cruces UOCT vehiculares que no quedaron emparejados con un semáforo de la red.

    python scripts/red/revisar_cruces_sin_nodo.py --scenario scenarios/las_condes_providencia

Para cada cruce con match «sin_nodo» en uoct_match.json (no peatonal) busca, en los recuadros
OSM que se usaron para armar la red (osm_tiles/), dónde se cruzan de verdad las dos calles que
nombra el inventario de la UOCT, y lo compara con la red SUMO:

  * cruce OSM: nodo compartido por una vía con el nombre de acceso_1 y otra con el de acceso_2
    (nombres normalizados, sin tildes ni prefijos). Si una calle es un recinto (hospital, colegio,
    edificio…) se busca la vía `service` o el acceso más cercano sobre la calle principal.
  * distancia del punto de la UOCT a ese cruce, tipo de vías (highway) y si OSM marca semáforo
    (highway=traffic_signals) a ≤ 40 m;
  * si el nodo OSM está en la red (solo o dentro de un cluster), si es semáforo en la red y a qué
    distancia está el semáforo de la red más cercano al cruce OSM.

Clasifica cada cruce en:
  coordenada_corrida  el cruce existe en la red con semáforo y el punto de la UOCT está corrido
  fuera_de_red        el cruce OSM existe pero alguna de sus vías no entró a la red (service, local)
  sin_cruce_osm       OSM no tiene ese cruce (mitad de cuadra, recinto sin vía, nombre distinto)

Escribe <escenario>/revision_cruces_sin_nodo.json y una tabla en pantalla. No cambia la red.
"""
from __future__ import annotations

import argparse
import glob
import json
import math
import os
import re
import sys
import unicodedata
import xml.etree.ElementTree as ET

import sumolib

if sys.platform == "win32":
    try:
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass

RADIO = 350.0  # m alrededor de cada punto UOCT donde se buscan vías
RECINTO = re.compile(r"HOSPITAL|CLINICA|COLEGIO|EDIFICIO|ACCESO|ALTURA|PUENTE|COSTANERA")
PREFIJOS = re.compile(r"^(AVENIDA|AV|CALLE|PASAJE|CAMINO|GENERAL|GRAL|PRESIDENTE|PDTE|DOCTOR|DR|PADRE|"
                      r"MONSENOR|SAN|SANTA|LOS|LAS|EL|LA|DE|DEL)\b\.?\s*")


def norm(t: str) -> str:
    t = unicodedata.normalize("NFKD", t or "").encode("ascii", "ignore").decode().upper()
    t = re.sub(r"\(.*?\)|#\s*\d+|[^A-Z0-9 ]", " ", t)
    t = re.sub(r"\s+", " ", t).strip()
    previo = None
    while previo != t:
        previo, t = t, PREFIJOS.sub("", t).strip()
    return t


def claves(acceso: str) -> list[str]:
    """Palabras distintivas de un acceso de la UOCT («SUECIA», «CORONEL», «LAS BELLOTAS»…)."""
    partes = re.split(r"[-/]| Y ", acceso)
    out = []
    for p in partes:
        n = norm(re.sub(r"\b(SUR|NORTE|ORIENTE|PONIENTE|O|P|N|S)\b$", "", p.strip()))
        if n and not RECINTO.search(p.upper()):
            out.append(n)
    return out


def coincide(nombre_osm: str, ks: list[str]) -> bool:
    n = norm(nombre_osm)
    return any(k and (k in n or n in k) and len(min(k, n, key=len)) >= 4 for k in ks)


def dist(a, b) -> float:
    lat = math.radians((a[0] + b[0]) / 2)
    return math.hypot((a[0] - b[0]) * 111_320, (a[1] - b[1]) * 111_320 * math.cos(lat))


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--scenario", default="scenarios/las_condes_providencia")
    a = ap.parse_args()
    cruces = [c for c in json.load(open(os.path.join(a.scenario, "uoct_match.json"), encoding="utf-8"))
              if c["match"] == "sin_nodo" and not c["peatonal"]]
    puntos = [(c["lat"], c["lon"]) for c in cruces]
    caja = (min(p[0] for p in puntos) - 0.005, max(p[0] for p in puntos) + 0.005,
            min(p[1] for p in puntos) - 0.005, max(p[1] for p in puntos) + 0.005)

    # ---------------------------------------------------------------- OSM: nodos y vías cerca
    nodos, senal, vias = {}, set(), {}
    tiles = sorted(glob.glob(os.path.join(a.scenario, "osm_tiles", "*.osm")))
    for t in tiles:
        for _, el in ET.iterparse(t, events=("end",)):
            if el.tag == "node":
                la, lo = float(el.get("lat")), float(el.get("lon"))
                if caja[0] <= la <= caja[1] and caja[2] <= lo <= caja[3] and any(dist((la, lo), p) <= RADIO for p in puntos):
                    nodos[el.get("id")] = (la, lo)
                    if any(tg.get("k") == "highway" and tg.get("v") == "traffic_signals" for tg in el.findall("tag")):
                        senal.add(el.get("id"))
                el.clear()
            elif el.tag == "way":
                tags = {tg.get("k"): tg.get("v") for tg in el.findall("tag")}
                if "highway" in tags:
                    refs = [nd.get("ref") for nd in el.findall("nd")]
                    if any(r in nodos for r in refs):
                        vias[el.get("id")] = {"nombre": tags.get("name", ""), "highway": tags["highway"], "nodos": refs}
                el.clear()
    print(f"OSM: {len(tiles)} recuadros · {len(nodos)} nodos y {len(vias)} vías a ≤ {RADIO:.0f} m de los cruces",
          flush=True)

    # ---------------------------------------------------------------- red SUMO
    net = sumolib.net.readNet(os.path.join(a.scenario, "net.net.xml"), withPrograms=False)
    osm_en_red = {}  # id OSM -> nodo de la red que lo contiene
    for n in net.getNodes():
        for parte in re.findall(r"\d+", n.getID()):
            osm_en_red.setdefault(parte, n)
    tls_xy = [(n.getID(), n.getCoord()) for n in net.getNodes() if n.getType().startswith("traffic_light")]

    def tls_cerca(lat, lon):
        x, y = net.convertLonLat2XY(lon, lat)
        return min(((math.hypot(x - c[0], y - c[1]), i) for i, c in tls_xy), default=(float("inf"), None))

    salida = []
    for c in cruces:
        p = (c["lat"], c["lon"])
        k1, k2 = claves(c["acceso_1"]), claves(c["acceso_2"])
        cerca = {w: v for w, v in vias.items() if any(dist(nodos[r], p) <= RADIO for r in v["nodos"] if r in nodos)}
        v1 = {w for w, v in cerca.items() if coincide(v["nombre"], k1)}
        v2 = {w for w, v in cerca.items() if coincide(v["nombre"], k2)}
        comunes = []
        for w1 in v1:
            for w2 in v2:
                if w1 == w2:
                    continue
                for r in set(vias[w1]["nodos"]) & set(vias[w2]["nodos"]):
                    if r in nodos:
                        comunes.append((dist(nodos[r], p), r, w1, w2))
        r_ = {"codigo": c["codigo"], "acceso_1": c["acceso_1"], "acceso_2": c["acceso_2"],
              "d_tls_red_al_punto_uoct": round(c["d_tls"], 1),
              "vias_osm_acceso_1": sorted({f'{cerca[w]["nombre"]} ({cerca[w]["highway"]})' for w in v1}),
              "vias_osm_acceso_2": sorted({f'{cerca[w]["nombre"]} ({cerca[w]["highway"]})' for w in v2})}
        if comunes:
            d, nodo, w1, w2 = min(comunes)
            en_red = osm_en_red.get(nodo)
            d_tls, tls = tls_cerca(*nodos[nodo])
            r_.update({"cruce_osm": nodo, "d_punto_a_cruce_osm_m": round(d, 1),
                       "highway": [vias[w1]["highway"], vias[w2]["highway"]],
                       "semaforo_en_osm": any(dist(nodos[s], nodos[nodo]) <= 40 for s in senal),
                       "nodo_en_red": en_red.getID() if en_red else None,
                       "semaforo_en_red": bool(en_red and en_red.getType().startswith("traffic_light")),
                       "tls_red_mas_cercano_al_cruce_osm": tls, "d_tls_red_a_cruce_osm_m": round(d_tls, 1)})
            if en_red and d_tls <= 30:
                r_["clase"] = "coordenada_corrida"
            else:
                r_["clase"] = "fuera_de_red"
        else:
            r_["clase"] = "sin_cruce_osm"
            # recinto o mitad de cuadra: semáforo OSM sobre la calle principal más cercano al punto
            cand = [(dist(nodos[s], p), s) for s in senal
                    if any(s in vias[w]["nodos"] for w in v1 | v2)]
            if cand:
                d, s = min(cand)
                en_red = osm_en_red.get(s)
                r_.update({"semaforo_osm_en_la_calle": s, "d_punto_a_semaforo_osm_m": round(d, 1),
                           "semaforo_osm_en_red": en_red.getID() if en_red else None})
        salida.append(r_)

    destino = os.path.join(a.scenario, "revision_cruces_sin_nodo.json")
    json.dump(salida, open(destino, "w", encoding="utf-8"), indent=1, ensure_ascii=False)
    print(f"\n{'código':8s} {'clase':19s} {'d UOCT→OSM':>10s} {'d OSM→TLS red':>13s}  cruce")
    for r in sorted(salida, key=lambda r: (r["clase"], r["codigo"])):
        d1 = r.get("d_punto_a_cruce_osm_m", r.get("d_punto_a_semaforo_osm_m", ""))
        d2 = r.get("d_tls_red_a_cruce_osm_m", "")
        print(f"{r['codigo']:8s} {r['clase']:19s} {str(d1):>10s} {str(d2):>13s}  {r['acceso_1']} / {r['acceso_2']}")
    print(f"\nOK -> {destino}")


if __name__ == "__main__":
    main()
