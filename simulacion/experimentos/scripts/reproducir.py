#!/usr/bin/env python3
"""Script maestro: reproduce la tesis en Las Condes + Providencia, de la red a las figuras.

    python scripts/reproducir.py --verificar            # minutos: entorno, pruebas y figuras desde los resultados guardados
    python scripts/reproducir.py --listar               # etapas, qué corren y cuánto tardan
    python scripts/reproducir.py --etapas demanda,webster --ensayo   # muestra las órdenes sin correrlas
    python scripts/reproducir.py                        # todo (≈ 2 días en un PC de 8 núcleos)
    python scripts/reproducir.py --desde ippo           # retoma desde una etapa

Se corre desde simulacion/experimentos/. Cada etapa llama a los scripts de scripts/<etapa>/ con
la configuración final de la tesis (doc 13, doc 14 y ESTADO_DEL_PROYECTO.md):

    red          inventario UOCT 2023 -> red SUMO de las comunas (OSM) -> depuración (594 semáforos)
    demanda      EOD 2012, escala 0,18 y speedFactor 0,7 (validados con TomTom); valle y punta
                 tarde, 3 réplicas de entrenamiento y 10 de evaluación
    webster      plan de Webster coordinado por perfil
    lineas_base  tiempo fijo, Webster y voraz, 10 réplicas (un proceso por controlador)
    maxpressure  ajuste de Max-Pressure con demandas de entrenamiento y corrida con 10 réplicas
    ippo         IPPO (obs por fase, recompensa de espera) con 3 semillas × 3M muestras sobre el
                 conjunto mixto valle + punta tarde; evaluación con 10 réplicas
    mappo        H3: IPPO vs MAPPO solo en los 206 semáforos de Providencia (tanda_mappo_prov.py)
    robustez     cierre de pista en Av. Providencia y alza del 30 %, 5 réplicas pareadas
    analisis     tablas y figuras finales (resumen_area.py)
    app          tabla de tiempos por calle para el backend de «Vía» (Webster e IPPO s2)

Los resultados van a results/ y models/ y REEMPLAZAN a los que haya. Los de la tesis están en git
(results/las_condes_providencia_*.json y models/las_condes_providencia/*.zip), así que se pueden
recuperar con `git checkout -- results models` o comparar con `git diff --stat`.

La punta mañana no entra: usa los resultados de la punta tarde (doc 14, §9).
Requisitos: Python 3.12 o 3.13 y `pip install -r requirements.txt` (SUMO viene como paquete).
"""
from __future__ import annotations

import argparse
import concurrent.futures as cf
import datetime as dt
import glob
import json
import os
import shutil
import subprocess
import sys
import time

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))  # simulacion/experimentos
ESC = "las_condes_providencia"
S = os.path.join("scenarios", ESC)
PERFILES = ["eod_valle", "eod_punta_tarde"]
CLASICOS = ["fixed", "webster", "greedy"]
SEMILLAS = [0, 1, 2]
LOGS = os.path.join("logs", "reproducir")
PY = sys.executable

ETAPAS = {
    "red": "Red SUMO y semáforos UOCT (descarga OSM y el PDF de la UOCT; ~1 h)",
    "demanda": "Demanda EOD de valle y punta tarde (~20 min)",
    "webster": "Planes de Webster por perfil (~1 h)",
    "lineas_base": "Tiempo fijo, Webster y voraz, 10 réplicas (~3 h en paralelo)",
    "maxpressure": "Ajuste y corrida de Max-Pressure (~5 h)",
    "ippo": "Entrenamiento IPPO 3 × 3M y evaluación (~10 h)",
    "mappo": "H3 en Providencia: IPPO y MAPPO 3 × 3M y evaluación (~14 h)",
    "robustez": "Cierre de pista y alza del 30 % (~4 h)",
    "analisis": "Tablas y figuras finales (~1 min)",
    "app": "Tabla de tiempos de la app (~3 h)",
}


# --------------------------------------------------------------------------- utilidades
class Corredor:
    def __init__(self, ensayo: bool, nucleos: int):
        self.ensayo, self.nucleos = ensayo, nucleos
        os.makedirs(os.path.join(RAIZ, LOGS), exist_ok=True)

    def nota(self, texto: str) -> None:
        linea = f"{dt.datetime.now():%d-%m %H:%M:%S} {texto}"
        print(linea, flush=True)
        if not self.ensayo:
            with open(os.path.join(RAIZ, LOGS, "avance.txt"), "a", encoding="utf-8") as f:
                f.write(linea + "\n")

    def correr(self, nombre: str, orden: list[str], entorno: dict | None = None) -> None:
        texto = " ".join(f'"{x}"' if " " in x else x for x in orden)
        if self.ensayo:
            print(f"  [{nombre}] {texto}" + (f"   (con {entorno})" if entorno else ""))
            return
        log = os.path.join(RAIZ, LOGS, f"{nombre}.log")
        inicio = time.time()
        env = {**os.environ, "PYTHONIOENCODING": "utf-8", **(entorno or {})}
        with open(log, "w", encoding="utf-8") as f:
            r = subprocess.run(orden, cwd=RAIZ, stdout=f, stderr=subprocess.STDOUT, env=env)
        self.nota(f"{nombre}: código {r.returncode} en {(time.time() - inicio) / 60:.0f} min (log {log})")
        if r.returncode != 0:
            raise SystemExit(f"Falló {nombre}; ver {log}")

    def en_paralelo(self, trabajos: list[tuple]) -> None:
        """trabajos: (nombre, orden) o (nombre, orden, entorno); hasta --nucleos a la vez."""
        if self.ensayo or self.nucleos <= 1:
            for t in trabajos:
                self.correr(*t)
            return
        with cf.ThreadPoolExecutor(self.nucleos) as ex:
            for fut in cf.as_completed([ex.submit(self.correr, *t) for t in trabajos]):
                fut.result()


def py(script: str, *args) -> list[str]:
    return [PY, "-u", os.path.join("scripts", *script.split("/")), *map(str, args)]


def juntar(destino: str, fuentes: list[str], ensayo: bool) -> None:
    """Reemplaza en `destino` las filas de los controladores que traen las fuentes."""
    if ensayo:
        print(f"  [juntar] {', '.join(fuentes)} -> {destino}")
        return
    filas = json.load(open(os.path.join(RAIZ, destino), encoding="utf-8")) if os.path.exists(os.path.join(RAIZ, destino)) else []
    for f in fuentes:
        nuevas = json.load(open(os.path.join(RAIZ, f), encoding="utf-8"))
        nombres = {r["controller"] for r in nuevas}
        filas = [r for r in filas if r["controller"] not in nombres] + nuevas
    json.dump(filas, open(os.path.join(RAIZ, destino), "w", encoding="utf-8"), indent=2)


def res(perfil: str, sufijo: str = "") -> str:
    return os.path.join("results", f"{ESC}_{perfil}_baselines{sufijo}.json")


# --------------------------------------------------------------------------- etapas
def red(c: Corredor) -> None:
    c.correr("uoct", py("red/importar_uoct.py", "--out", "data/uoct"))
    c.correr("comunas", py("red/build_comunas.py", "--comunas", "Las Condes,Providencia", "--out", S,
                           "--uoct", "data/uoct/semaforos_uoct_rm_2023.geojson",
                           "--etiquetas-uoct", "LAS CONDES,PROVIDENCIA,VITACURA/LAS CONDES"))
    c.correr("depuracion", py("red/depurar_red_area.py", "--scenario", S))
    c.correr("tls_providencia", py("red/listar_tls_comuna.py", "--scenario", S, "--comuna", "PROVIDENCIA"))


def demanda(c: Corredor) -> None:
    c.correr("demanda", py("demanda/build_demand_area.py", "--scenario", S, "--escala", 0.18, "--speed-factor", 0.7,
                           "--profiles", ",".join(PERFILES), "--train-replicas", 3, "--eval-replicas", 10))


def webster(c: Corredor) -> None:
    c.en_paralelo([(f"webster_{p}", py("controladores/build_webster.py", "--scenario", S, "--profile", p))
                   for p in PERFILES])


def lineas_base(c: Corredor) -> None:
    c.en_paralelo([(f"base_{p}_{k}", py("controladores/run_baselines.py", "--scenario", S, "--profile", p,
                                        "--seeds", 10, "--controllers", k, "--out", res(p, f"_{k}")))
                   for p in PERFILES for k in CLASICOS])
    for p in PERFILES:
        juntar(res(p), [res(p, f"_{k}") for k in CLASICOS], c.ensayo)


def maxpressure(c: Corredor) -> None:
    c.en_paralelo([(f"ajuste_mp_{p}", py("controladores/ajustar_baselines.py", "--scenario", S, "--profile", p,
                                         "--solo", "maxpressure", "--replicas", 2, "--workers", max(1, c.nucleos // 2)))
                   for p in PERFILES])
    for p in PERFILES:
        extra = ["--tambien", "eod_punta_tarde_cierre,eod_punta_tarde_alza"] if p == "eod_punta_tarde" else []
        c.correr(f"elegir_mp_{p}", py("controladores/elegir_maxpressure.py", "--scenario", S, "--perfil", p, *extra))
    c.en_paralelo([(f"base_{p}_maxpressure", py("controladores/run_baselines.py", "--scenario", S, "--profile", p,
                                                "--seeds", 10, "--controllers", "maxpressure",
                                                "--out", res(p, "_maxpressure")))
                   for p in PERFILES])
    for p in PERFILES:
        juntar(res(p), [res(p, "_maxpressure")], c.ensayo)


def modelo(s: int, alcance: str = "") -> str:
    return os.path.join("models", ESC, f"ppo_fase_wait_adam_eod_mixto{alcance}_s{s}.zip")


def ippo(c: Corredor) -> None:
    # conjunto mixto: réplicas de entrenamiento de valle y punta tarde intercaladas (t00..t05)
    train = os.path.join(RAIZ, S, "demand", "train")
    if c.ensayo:
        print(f"  [mixto] {train}/routes_eod_mixto_t00..t05.rou.xml")
    else:
        k = 0
        for j in range(3):
            for p in PERFILES:
                shutil.copyfile(os.path.join(train, f"routes_{p}_t{j:02d}.rou.xml"),
                                os.path.join(train, f"routes_eod_mixto_t{k:02d}.rou.xml"))
                k += 1
    c.en_paralelo([(f"entrena_ippo_s{s}", py("agente/train_rl.py", "--scenario", S, "--profile", "eod_mixto",
                                             "--obs", "fase", "--seed", s, "--steps", 3_000_000,
                                             "--checkpoint-every", 500_000))
                   for s in SEMILLAS])
    os.makedirs(os.path.join(RAIZ, "results", "ippo_v2"), exist_ok=True)
    c.en_paralelo([(f"evalua_ippo_s{s}_{p}", py("agente/eval_rl.py", "--scenario", S, "--profile", p,
                                                "--model", modelo(s), "--seeds", 10, "--name", f"ippo_mixto_s{s}",
                                                "--merge-into", os.path.join("results", "ippo_v2", f"{p}_s{s}.json")))
                   for p in PERFILES for s in SEMILLAS])
    for p in PERFILES:
        juntar(res(p), [os.path.join("results", "ippo_v2", f"{p}_s{s}.json") for s in SEMILLAS], c.ensayo)


def mappo(c: Corredor) -> None:
    c.correr("mappo_providencia", py("tandas/tanda_mappo_prov.py", "--scenario", S, "--pasos", 3_000_000,
                                     "--semillas", "0,1,2", "--replicas", 10, "--nucleos", c.nucleos))


def robustez(c: Corredor) -> None:
    base = "eod_punta_tarde"
    c.correr("robustez_preparar", py("tandas/robustez.py", "--scenario", S, "--perfil", base, "--replicas", 5))
    cierre = os.path.abspath(os.path.join(RAIZ, S, "robustez_cierre.add.xml"))
    for caso in ("cierre", "alza"):
        p = f"{base}_{caso}"
        entorno = {"TSC_SUMO_EXTRA": f"-a {cierre}" if caso == "cierre" else ""}
        trabajos = [(f"base_{p}_{k}", py("controladores/run_baselines.py", "--scenario", S, "--profile", p, "--seeds", 5,
                                         "--controllers", k, "--out", res(p, f"_{k}")), entorno)
                    for k in CLASICOS + ["maxpressure"]]
        trabajos += [(f"evalua_ippo_s{s}_{p}", py("agente/eval_rl.py", "--scenario", S, "--profile", p, "--model", modelo(s),
                                                  "--seeds", 5, "--name", f"ippo_mixto_s{s}",
                                                  "--merge-into", os.path.join("results", "ippo_v2", f"{p}_s{s}.json")),
                      entorno) for s in SEMILLAS]
        c.en_paralelo(trabajos)
        juntar(res(p), [res(p, f"_{k}") for k in CLASICOS + ["maxpressure"]]
               + [os.path.join("results", "ippo_v2", f"{p}_s{s}.json") for s in SEMILLAS], c.ensayo)
    # base pareada: las mismas 5 primeras réplicas de la punta tarde, sin perturbación
    if c.ensayo:
        print(f"  [base5] réplicas 0-4 de {res(base)} -> {res(base + '_base5')}")
    else:
        filas = [r for r in json.load(open(os.path.join(RAIZ, res(base)), encoding="utf-8"))
                 if r["seed"] < 5 and not r["controller"].endswith(("_red19nov", "_defecto"))]
        json.dump(filas, open(os.path.join(RAIZ, res(base + "_base5")), "w", encoding="utf-8"), indent=2)


def analisis(c: Corredor) -> None:
    c.correr("resumen_area", py("analisis/resumen_area.py", "--scenario", S))


def app(c: Corredor) -> None:
    c.correr("tiempos_app", py("app/exportar_tiempos_app.py", "--armar", "--manana-como-tarde", "--replicas", 3,
                               "--trabajadores", c.nucleos, "--scenario", S, "--model", modelo(2),
                               "--salida", os.path.join("..", "..", "backend", "via-api", "datos", "tiempos_area.json")))


FUNCIONES = {"red": red, "demanda": demanda, "webster": webster, "lineas_base": lineas_base,
             "maxpressure": maxpressure, "ippo": ippo, "mappo": mappo, "robustez": robustez,
             "analisis": analisis, "app": app}


# --------------------------------------------------------------------------- verificación rápida
def verificar(c: Corredor) -> int:
    """Entorno, pruebas y figuras desde los resultados guardados. No simula la tesis completa."""
    malos = 0
    print(f"Python {sys.version.split()[0]} ({PY})")
    for mod in ("sumolib", "libsumo", "traci", "sumo_rl", "gymnasium", "pettingzoo", "supersuit",
                "stable_baselines3", "torch", "numpy", "pandas", "scipy", "matplotlib", "pyproj", "shapely"):
        try:
            m = __import__(mod)
            print(f"  ok  {mod} {getattr(m, '__version__', '')}")
        except Exception as e:  # noqa: BLE001
            malos += 1
            print(f"  FALTA {mod}: {e}")
    sumo = shutil.which("sumo")
    try:
        import sumo as _s  # paquete eclipse-sumo
        sumo = sumo or os.path.join(_s.SUMO_HOME, "bin", "sumo")
    except ImportError:
        pass
    print(f"  {'ok ' if sumo else 'FALTA'} binario de SUMO: {sumo}")
    malos += not sumo
    faltan = [f for f in [os.path.join(S, "net.net.xml"), os.path.join(S, "tls_eje.json"), res("eod_valle"),
                          res("eod_punta_tarde"), modelo(2)] if not os.path.exists(os.path.join(RAIZ, f))]
    for f in faltan:
        print(f"  FALTA {f}")
    malos += len(faltan)
    r = subprocess.run([PY, "-m", "pytest", "tests", "-q"], cwd=RAIZ)
    malos += r.returncode != 0
    if not faltan:
        analisis(c)
    print("\nVerificación " + ("OK" if not malos else f"con {malos} problema(s)"))
    return 1 if malos else 0


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0],
                                 formatter_class=argparse.RawDescriptionHelpFormatter, epilog=__doc__.split("\n", 2)[2])
    ap.add_argument("--etapas", default=",".join(ETAPAS), help="etapas a correr, separadas por coma")
    ap.add_argument("--desde", choices=list(ETAPAS), help="corre desde esta etapa hasta el final")
    ap.add_argument("--nucleos", type=int, default=min(6, os.cpu_count() or 1),
                    help="procesos simultáneos (cada simulación usa un núcleo)")
    ap.add_argument("--ensayo", action="store_true", help="muestra las órdenes sin correrlas")
    ap.add_argument("--listar", action="store_true")
    ap.add_argument("--verificar", action="store_true", help="entorno + pruebas + figuras desde los resultados guardados")
    a = ap.parse_args()
    os.chdir(RAIZ)
    if a.listar:
        for k, v in ETAPAS.items():
            print(f"  {k:12s} {v}")
        return
    c = Corredor(a.ensayo, a.nucleos)
    if a.verificar:
        sys.exit(verificar(c))
    etapas = list(ETAPAS)[list(ETAPAS).index(a.desde):] if a.desde else a.etapas.split(",")
    desconocidas = [e for e in etapas if e not in ETAPAS]
    if desconocidas:
        sys.exit(f"Etapas desconocidas: {desconocidas}. Ver --listar")
    if sys.platform == "win32" and not a.ensayo:
        import ctypes
        ctypes.windll.kernel32.SetThreadExecutionState(0x80000000 | 0x00000001)  # que el PC no se suspenda
    for e in etapas:
        c.nota(f"== {e}: {ETAPAS[e]}")
        FUNCIONES[e](c)
    c.nota("TODO OK")


if __name__ == "__main__":
    main()
