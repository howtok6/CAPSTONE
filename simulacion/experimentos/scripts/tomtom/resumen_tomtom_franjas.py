"""Resume capturas TomTom (scripts/tomtom/tomtom_muestreo.py) por estrato, con el criterio del doc 14 (sección 3).

Uso:
    python scripts/tomtom/resumen_tomtom_franjas.py data/tomtom/las_condes_providencia/flujo_20261118_1857.json [...]

Por captura y estrato: n, velocidad actual media, velocidad libre TomTom media, índice v/v libre (mediana),
% de arcos atascados (v/v libre < 0,25), índice medio y confianza media. Solo lee las capturas locales; no
imprime ni guarda datos crudos por punto.
"""
from __future__ import annotations

import json
import os
import statistics as st
import sys

ESTRATOS = ["troncal", "secundaria", "terciaria", "todos"]


def resumir(ruta: str) -> dict:
    d = json.load(open(ruta, encoding="utf-8"))
    meta, puntos = d["_meta"], [p for p in d["puntos"] if p.get("v_actual_kmh") and p.get("v_libre_kmh")]
    filas = {}
    for e in ESTRATOS:
        ps = puntos if e == "todos" else [p for p in puntos if p["estrato"] == e]
        r = [p["v_actual_kmh"] / p["v_libre_kmh"] for p in ps]
        filas[e] = {
            "n": len(ps),
            "v_actual": st.mean(p["v_actual_kmh"] for p in ps),
            "v_libre": st.mean(p["v_libre_kmh"] for p in ps),
            "indice_mediana": st.median(r),
            "indice_medio": st.mean(r),
            "atascados_pct": 100 * sum(x < 0.25 for x in r) / len(r),
        }
    return {"archivo": os.path.basename(ruta), "hora": meta["hora_local"], "franja": meta["franja"],
            "ok": meta["ok"], "consultas": meta["consultas"],
            "confianza": st.mean(p["confianza"] for p in puntos), "estratos": filas}


def main() -> None:
    res = [resumir(a) for a in sys.argv[1:]]
    for r in res:
        print(f"\n{r['hora']}  {r['franja']}  ({r['ok']}/{r['consultas']}, confianza {r['confianza']:.2f})")
        print(f"  {'estrato':<11}{'n':>4}{'v act':>8}{'v libre':>9}{'v/vl med':>10}{'v/vl media':>12}{'atasc %':>9}")
        for e, f in r["estratos"].items():
            print(f"  {e:<11}{f['n']:>4}{f['v_actual']:>8.1f}{f['v_libre']:>9.1f}"
                  f"{f['indice_mediana']:>10.2f}{f['indice_medio']:>12.3f}{f['atascados_pct']:>9.1f}")


if __name__ == "__main__":
    main()
