#!/usr/bin/env python3
"""Simulaciones fijas de la app «Vía»: dos recorridos grabados en SUMO para la presentación.

La app los reproduce desde frontend/assets/simulaciones_fijas/, sin backend ni simulación en
vivo, en el celular y en la web. Son resultados de simulación (Las Condes + Providencia, punta
tarde, demanda de evaluación s00, semilla 0), no mediciones en la calle.

1. «desvios» (rutas que esquivan la congestión). Control actual de la simulación en vivo (plan
   Webster). Dos autos salen juntos del mismo origen al mismo destino:
     - «Sin Vía» toma la ruta más rápida con las calles vacías y no la cambia;
     - «Con Vía» parte por la misma ruta y cada CADA_DESVIO_S compara lo que le queda con la
       mejor ruta según la congestión del momento (tiempos de viaje medidos en la simulación,
       suavizados); si ahorra al menos AHORRO_MIN_S y AHORRO_MIN_FRAC, se desvía.
2. «semaforos» (semáforos que se adaptan). Misma demanda y semilla, dos corridas: el programa
   de tiempo fijo de la red (el de hoy) y el agente IPPO de la tesis en los 487 semáforos que
   controla. Un auto hace la misma ruta en ambas; se graban sus semáforos, las colas en cada
   acceso y cada decisión del agente en los semáforos de su ruta.

libsumo admite una simulación por proceso: cada corrida es un proceso.

    python scripts/app/simulaciones_fijas.py explorar desvios
    python scripts/app/simulaciones_fijas.py explorar semaforos --control fijo     (y ippo, webster)
    python scripts/app/simulaciones_fijas.py generar desvios --par <par>
    python scripts/app/simulaciones_fijas.py generar semaforos --par <par> --control fijo
    python scripts/app/simulaciones_fijas.py generar semaforos --par <par> --control ippo
    python scripts/app/simulaciones_fijas.py unir --par <par>

`generar semaforos` deja cada corrida en results/simulaciones_fijas/ y `unir` arma el archivo de
la app con las dos.
"""
from __future__ import annotations

import argparse
import json
import math
import os
import sys
import time
import types
import warnings
from collections import defaultdict, deque

warnings.filterwarnings("ignore")
sys.path[:0] = [e.path for e in os.scandir(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")) if e.is_dir()]  # subcarpetas de scripts/
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "src"))

if __name__ == "__main__":
    os.environ.setdefault("LIBSUMO_AS_TRACI", "1")

if sys.platform == "win32":
    try:
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
        sys.stderr.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass

RAIZ = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
ESCENARIO = os.path.join(RAIZ, "scenarios", "las_condes_providencia")
SALIDA_APP = os.path.abspath(os.path.join(RAIZ, "..", "..", "frontend", "assets", "simulaciones_fijas"))
PARCIALES = os.path.join(RAIZ, "results", "simulaciones_fijas")
MODELO_IPPO = os.path.join(RAIZ, "models", "las_condes_providencia", "ppo_fase_wait_adam_eod_mixto_s2.zip")

PERFIL = "eod_punta_tarde"
SEMILLA = 0
FIN = 3600
INICIO_S = 1200          # segundo simulado en que salen los autos (la punta ya está formada)
LIMITE_S = 2300          # tope del recorrido grabado
FACTOR_VELOCIDAD = 0.70  # el de la demanda (vType «auto»: normc(0.70, 0.10)); fijo para comparar

# Desvíos
CADA_TIEMPOS_S = 10      # muestreo de tiempos de viaje para el ruteo
SUAVIZADO = 0.2          # peso de la muestra nueva en el promedio móvil (~50 s de memoria)
CADA_DESVIO_S = 60
PRIMER_DESVIO_S = 30     # primera revisión, después de salir
ENTRE_DESVIOS_S = 120    # después de un desvío no se vuelve a cambiar antes de esto
AHORRO_MIN_S = 60
AHORRO_MIN_FRAC = 0.10
FACTOR_LOCAL = 1.6       # peso extra de las calles locales al elegir el desvío
TIPOS_LOCALES = ("highway.residential", "highway.unclassified", "highway.living_street",
                 "highway.service", "narrow")
ETIQUETA = ""
ESPERA_FINAL_S = 300     # grabando desvíos: segundos que se sigue grabando tras llegar el auto con Vía
VEL_MINIMA_MS = 3 / 3.6  # piso de velocidad para el tiempo de viaje de una calle detenida (como exportar_tiempos_app)

# Tráfico que se dibuja
CADA_TRAFICO_S = 15
VENTANA_TRAFICO_S = 30
CADA_MUESTRA_S = 5
MARGEN_GRADOS = 0.006    # ~600 m alrededor de las rutas
TIPOS_PRINCIPALES = ("highway.primary", "highway.secondary", "highway.tertiary", "highway.trunk",
                     "highway.primary_link", "highway.secondary_link", "highway.tertiary_link")
# Mismos umbrales que el backend (internal/servicios: fluido ≥ 0,55; moderado 0,30-0,55), sobre la
# velocidad libre efectiva (límite × factor de velocidad de la demanda).
FLUIDO, MODERADO = 0.55, 0.30

# Pares origen-destino candidatos: (nombre origen, (lat, lon), nombre destino, (lat, lon))
PARES = {
    "manuel_montt_tomas_moro": ("Av. Providencia con Manuel Montt", (-33.428811, -70.620355),
                                "Av. Apoquindo con Tomás Moro", (-33.408396, -70.551794)),
    "manuel_montt_escuela_militar": ("Av. Providencia con Manuel Montt", (-33.428811, -70.620355),
                                     "Escuela Militar", (-33.41380, -70.58370)),
    "pedro_de_valdivia_apumanque": ("Av. Providencia con Pedro de Valdivia", (-33.42520, -70.61320),
                                    "Apumanque", (-33.40995, -70.56690)),
    "los_leones_padre_hurtado": ("Av. Providencia con Los Leones", (-33.42180, -70.60930),
                                 "Padre Hurtado con Av. Las Condes", (-33.394198, -70.545483)),
    "seminario_escuela_militar": ("Av. Providencia con Seminario", (-33.43560, -70.63000),
                                  "Escuela Militar", (-33.41380, -70.58370)),
    "tobalaba_bilbao_tomas_moro": ("Tobalaba con Bilbao", (-33.431779, -70.584766),
                                   "Av. Apoquindo con Tomás Moro", (-33.408396, -70.551794)),
    "tobalaba_seminario": ("Metro Tobalaba", (-33.41800, -70.60150),
                           "Av. Providencia con Seminario", (-33.43560, -70.63000)),
    "escuela_militar_manuel_montt": ("Escuela Militar", (-33.41380, -70.58370),
                                     "Av. Providencia con Manuel Montt", (-33.428811, -70.620355)),
    "manuel_montt_padre_hurtado": ("Av. Providencia con Manuel Montt", (-33.428811, -70.620355),
                                   "Padre Hurtado con Av. Las Condes", (-33.394198, -70.545483)),
    "bilbao_manuel_montt_tobalaba": ("Bilbao con Manuel Montt", (-33.43450, -70.61560),
                                     "Tobalaba con Bilbao", (-33.431779, -70.584766)),
}

# En orden: el nombre largo de la Alameda antes que el «Avenida» genérico.
NOMBRES_CORTOS = {"Avenida Libertador Bernardo O'Higgins": "Alameda", "Avenida ": "Av. "}


# ----------------------------------------------------------------------------- utilidades puras
def acortar(nombre: str) -> str:
    import html
    nombre = html.unescape(nombre or "")
    for largo, corto in NOMBRES_CORTOS.items():
        nombre = nombre.replace(largo, corto)
    return nombre


def categoria(senal: str) -> str:
    """Color que ve el conductor para un carácter de estado de SUMO: g, y, r u o (apagado)."""
    if senal in "Gg":
        return "g"
    if senal in "yYu":
        return "y"
    if senal in "rRs":
        return "r"
    return "o"


def nivel(velocidad_ms: float | None, libre_ms: float) -> str:
    """0 sin autos, 1 fluido, 2 moderado, 3 congestionado (velocidad sobre la libre efectiva)."""
    if velocidad_ms is None or libre_ms <= 0:
        return "0"
    razon = velocidad_ms / libre_ms
    if razon >= FLUIDO:
        return "1"
    if razon >= MODERADO:
        return "2"
    return "3"


def colores_por_segundo(cambios: list, link: int, desde: float, hasta: float) -> str:
    """Un carácter por segundo en [desde, hasta) con el color del enlace `link`.

    `cambios` es [(tiempo, estado)] ordenado; el estado vale desde ese segundo en adelante."""
    out = []
    j = 0
    actual = "o"
    t = desde
    while j < len(cambios) and cambios[j][0] <= desde:
        estado = cambios[j][1]
        actual = categoria(estado[link]) if link < len(estado) else "o"
        j += 1
    n = int(round(hasta - desde))
    for k in range(n):
        t = desde + k
        while j < len(cambios) and cambios[j][0] <= t:
            estado = cambios[j][1]
            actual = categoria(estado[link]) if link < len(estado) else "o"
            j += 1
        out.append(actual)
    return "".join(out)


def r5(v: float) -> int:
    """Coordenada en enteros de 1e-5 grados (~1 m): el JSON queda mucho más chico."""
    return int(round(v * 1e5))


# ----------------------------------------------------------------------------- red
class Red:
    """La red de SUMO leída con sumolib: geometría, candidatos y semáforos de una ruta."""

    def __init__(self):
        import sumolib
        t0 = time.time()
        self.net = sumolib.net.readNet(os.path.join(ESCENARIO, "net.net.xml"), withPrograms=False)
        print(f"red leída en {time.time() - t0:.0f} s", flush=True)

    def lonlat(self, x: float, y: float) -> tuple[float, float]:
        return self.net.convertXY2LonLat(x, y)

    def candidatos(self, lat: float, lon: float, cuantos: int = 4, radio: float = 150) -> list[str]:
        x, y = self.net.convertLonLat2XY(lon, lat)
        cerca = [(e, d) for e, d in self.net.getNeighboringEdges(x, y, radio)
                 if e.allows("passenger") and e.getFunction() != "internal"]
        return [e.getID() for e, _ in sorted(cerca, key=lambda p: p[1])[:cuantos]]

    def nombre(self, arco: str) -> str:
        return acortar(self.net.getEdge(arco).getName()) if self.net.hasEdge(arco) else ""

    def largo(self, arcos: list[str]) -> float:
        return sum(self.net.getEdge(e).getLength() for e in arcos)

    def forma(self, arco: str) -> list[list[float]]:
        puntos = []
        for x, y in self.net.getEdge(arco).getShape():
            lon, lat = self.lonlat(x, y)
            puntos.append([round(lat, 5), round(lon, 5)])
        return puntos

    def trazado(self, arcos: list[str]) -> list[list[float]]:
        out: list[list[float]] = []
        for e in arcos:
            for p in self.forma(e):
                if not out or out[-1] != p:
                    out.append(p)
        return out

    def semaforos_de_ruta(self, arcos: list[str]) -> list[dict]:
        """Semáforos que cruza la ruta, en orden: id, enlace que usa, arco de entrada y posición."""
        out, vistos, recorrido = [], set(), 0.0
        for i, e in enumerate(arcos[:-1]):
            arco = self.net.getEdge(e)
            recorrido += arco.getLength()
            for c in arco.getConnections(self.net.getEdge(arcos[i + 1])):
                tid = c.getTLSID()
                if tid and tid not in vistos:
                    vistos.add(tid)
                    nodo = arco.getToNode()
                    lon, lat = self.lonlat(*nodo.getCoord())
                    calle = self.nombre(e)
                    cruces = sorted({self.nombre(a.getID()) for a in nodo.getIncoming()
                                     if self.nombre(a.getID()) and self.nombre(a.getID()) != calle})
                    out.append({
                        "id": tid,
                        "link": c.getTLLinkIndex(),
                        "arco": e,
                        "calle": calle,
                        "cruce": cruces[0] if cruces else "",
                        "nombre": " × ".join([calle] + cruces[:1]) if calle else (cruces[0] if cruces else tid),
                        "lat": round(lat, 5),
                        "lon": round(lon, 5),
                        "dist_m": round(recorrido),
                    })
                    break
        return out

    def calles_region(self, trazados: list[list[list[float]]], arcos_ruta: set[str]) -> list[str]:
        """Arcos de calles principales cerca de las rutas, más los de las rutas."""
        lats = [p[0] for t in trazados for p in t]
        lons = [p[1] for t in trazados for p in t]
        s, n = min(lats) - MARGEN_GRADOS, max(lats) + MARGEN_GRADOS
        w, e = min(lons) - MARGEN_GRADOS, max(lons) + MARGEN_GRADOS
        out = []
        for arco in self.net.getEdges():
            if arco.getFunction() == "internal" or not arco.allows("passenger"):
                continue
            if arco.getID() not in arcos_ruta and arco.getType() not in TIPOS_PRINCIPALES:
                continue
            x, y = arco.getShape()[len(arco.getShape()) // 2]
            lon, lat = self.lonlat(x, y)
            if s <= lat <= n and w <= lon <= e:
                out.append(arco.getID())
        return out


# ----------------------------------------------------------------------------- grabación
class Auto:
    def __init__(self, vid: str, nombre: str, arcos: list[str]):
        self.vid = vid
        self.nombre = nombre
        self.rutas = [(0, list(arcos))]  # (segundo desde la salida común, arcos)
        self.salida: int | None = None
        self.llegada: int | None = None
        self.pos: list[int] = []   # lat, lon intercalados (1e-5 grados); 0, 0 fuera de la red
        self.vel: list[int] = []   # km/h
        self.calle: list = []      # [segundo, nombre] cuando cambia
        self.detenido_s = 0
        self.paradas = 0
        self._andando = False
        self.km = 0.0

    def resumen(self) -> dict:
        return {
            "salida_s": self.salida,
            "llegada_s": self.llegada,
            "duracion_s": None if self.llegada is None or self.salida is None else self.llegada - self.salida,
            "detenido_s": self.detenido_s,
            "paradas": self.paradas,
            "km": round(self.km, 2),
        }


def agregar_auto(conn, auto: Auto) -> None:
    conn.route.add("ruta_" + auto.vid, auto.rutas[0][1])
    conn.vehicle.add(auto.vid, "ruta_" + auto.vid, typeID="auto", depart="now",
                     departLane="best", departPos="free")
    conn.vehicle.setSpeedFactor(auto.vid, FACTOR_VELOCIDAD)


def ruta_libre(red: Red, conn, clave: str) -> list[str] | None:
    """Ruta más rápida con las calles vacías (antes de cargar tiempos de viaje)."""
    _, (olat, olon), _, (dlat, dlon) = PARES[clave]
    mejor = None
    for o in red.candidatos(olat, olon):
        for d in red.candidatos(dlat, dlon):
            if o == d:
                continue
            r = conn.simulation.findRoute(o, d)
            if r.edges and (mejor is None or r.travelTime < mejor.travelTime):
                mejor = r
    return list(mejor.edges) if mejor else None


class Grabador:
    """Graba cada segundo desde INICIO_S: autos, semáforos (cambios de estado) y tráfico."""

    def __init__(self, red: Red, conn, autos: list[Auto], *, region: list[str] | None = None):
        import numpy as np
        self.np = np
        self.red, self.conn = red, conn
        self.autos = {a.vid: a for a in autos}
        self.tls = list(conn.trafficlight.getIDList())
        self.cambios: dict[str, list] = defaultdict(list)
        self._ultimo: dict[str, str] = {}
        self.region = region or []
        self.libres = np.array([red.net.getEdge(a).getSpeed() * FACTOR_VELOCIDAD for a in self.region])
        self._muestras: deque = deque(maxlen=VENTANA_TRAFICO_S // CADA_MUESTRA_S)
        self.niveles: list[str] = []
        self.colas_de: dict[str, tuple] = {}     # tid -> (carriles de la ruta, {arco: carriles})
        self.colas: dict[str, list] = defaultdict(list)
        self.k = -1  # segundo grabado (0 = INICIO_S + 1)

    def vigilar_colas(self, semaforos: list[dict]) -> None:
        """Mide cada CADA_MUESTRA_S la cola del acceso de la ruta y la mayor de los otros."""
        for s in semaforos:
            tid, arco = s["id"], s["arco"]
            ruta, otros = set(), defaultdict(set)
            for enlace in self.conn.trafficlight.getControlledLinks(tid):
                if not enlace:
                    continue
                carril = enlace[0][0]
                a = self.conn.lane.getEdgeID(carril)
                (ruta if a == arco else otros[a]).add(carril)
            self.colas_de[tid] = (sorted(ruta), {a: sorted(c) for a, c in otros.items()})

    def cola(self, tid: str) -> tuple[int, int, str]:
        """Autos detenidos en el acceso de la ruta y en el acceso transversal con más cola.

        Los otros accesos con el mismo nombre que la calle de la ruta (el sentido contrario,
        una calzada lateral) suelen tener verde junto con ella: no cuentan como transversal,
        salvo que no haya ninguna otra."""
        ruta, otros = self.colas_de[tid]
        halt = self.conn.lane.getLastStepHaltingNumber
        en_ruta = sum(halt(c) for c in ruta)
        calle = self.red.nombre(self.conn.lane.getEdgeID(ruta[0])) if ruta else ""
        candidatos = [(sum(halt(c) for c in carriles), self.red.nombre(a)) for a, carriles in otros.items()]
        cruzan = [c for c in candidatos if c[1] != calle] or candidatos
        if not cruzan:
            return en_ruta, 0, ""
        mejor, nombre = max(cruzan, key=lambda c: (c[0], bool(c[1])))
        return en_ruta, mejor, nombre

    def paso(self) -> None:
        conn = self.conn
        t = conn.simulation.getTime()
        for tid in self.tls:
            estado = conn.trafficlight.getRedYellowGreenState(tid)
            if self._ultimo.get(tid) != estado:
                self._ultimo[tid] = estado
                self.cambios[tid].append((t, estado))
        if self.region and int(t) % CADA_MUESTRA_S == 0 and t >= INICIO_S - VENTANA_TRAFICO_S:
            e = conn.edge
            n = self.np.array([e.getLastStepVehicleNumber(a) for a in self.region], dtype=float)
            v = self.np.array([e.getLastStepMeanSpeed(a) for a in self.region], dtype=float)
            self._muestras.append((v * n, n))
            if t > INICIO_S:
                for tid in self.colas_de:
                    en_ruta, otra, nombre = self.cola(tid)
                    self.colas[tid].append([int(t - INICIO_S - 1), en_ruta, otra, nombre])
        if t <= INICIO_S:
            return
        self.k = k = int(t - INICIO_S - 1)
        salieron = set(conn.simulation.getDepartedIDList())
        llegaron = set(conn.simulation.getArrivedIDList())
        for a in self.autos.values():
            if a.vid in salieron and a.salida is None:
                a.salida = k
            if a.vid in llegaron and a.llegada is None:
                a.llegada = k
            if a.salida is not None and a.llegada is None:
                x, y = conn.vehicle.getPosition(a.vid)
                lon, lat = self.red.lonlat(x, y)
                v = conn.vehicle.getSpeed(a.vid)
                a.pos += [r5(lat), r5(lon)]
                a.vel.append(int(round(v * 3.6)))
                a.km += v / 1000
                if v < 0.5:
                    a.detenido_s += 1
                    if a._andando:
                        a.paradas += 1
                    a._andando = False
                elif v > 2:
                    a._andando = True
                calle = self.red.nombre(conn.vehicle.getRoadID(a.vid))
                if calle and (not a.calle or a.calle[-1][1] != calle):
                    a.calle.append([k, calle])
            else:
                a.pos += [0, 0]
                a.vel.append(0)
        if self.region and k % CADA_TRAFICO_S == 0 and self._muestras:
            sv = sum(m[0] for m in self._muestras)
            sn = sum(m[1] for m in self._muestras)
            niveles = []
            for i in range(len(self.region)):
                vel = sv[i] / sn[i] if sn[i] > 0 else None
                niveles.append(nivel(vel, self.libres[i]))
            self.niveles.append("".join(niveles))

    def terminado(self) -> bool:
        return all(a.llegada is not None for a in self.autos.values())

    def colores(self, tid: str, link: int) -> str:
        return colores_por_segundo(self.cambios.get(tid, []), link, INICIO_S + 1, INICIO_S + 1 + self.k + 1)


class Desviador:
    """Tiempos de viaje suavizados de toda la red y revisión de la ruta del auto «Con Vía»."""

    def __init__(self, conn, red: Red):
        self.conn = conn
        self.arcos = [e for e in conn.edge.getIDList() if not e.startswith(":")]
        # Tope: una calle detenida mide velocidad 0 y tiempo infinito; se usa VEL_MINIMA_MS.
        self.tope = {e: conn.lane.getLength(e + "_0") / VEL_MINIMA_MS for e in self.arcos}
        # Las calles locales pesan más al elegir la ruta: su tiempo vacío no incluye la espera
        # para entrar a una avenida (cruces sin semáforo), y un navegador prefiere las avenidas.
        self.factor = {e: (FACTOR_LOCAL if red.net.hasEdge(e) and red.net.getEdge(e).getType() in TIPOS_LOCALES
                           else 1.0) for e in self.arcos}
        self.tt: dict[str, float] = {}

    def peso(self, e: str) -> float:
        return self.tt.get(e, 0.0) * self.factor.get(e, 1.0)

    def medir(self, e: str) -> float:
        return min(self.conn.edge.getTraveltime(e), self.tope[e])

    def muestrear(self) -> None:
        if not self.tt:
            self.tt = {e: self.medir(e) for e in self.arcos}
            return
        for e in self.arcos:
            self.tt[e] = (1 - SUAVIZADO) * self.tt[e] + SUAVIZADO * self.medir(e)

    def cargar(self) -> None:
        c = self.conn.edge
        for e in self.arcos:
            c.adaptTraveltime(e, self.peso(e))

    def costo(self, arcos: list[str], ponderado: bool = False) -> float:
        if ponderado:
            return sum(self.peso(e) for e in arcos)
        return sum(self.tt.get(e, 0.0) for e in arcos)

    def revisar(self, red: Red, auto: Auto, k: int) -> dict | None:
        """Si hay una ruta que ahorra lo suficiente, la toma y devuelve el evento."""
        c = self.conn.vehicle
        if len(auto.rutas) > 1 and k - auto.rutas[-1][0] < ENTRE_DESVIOS_S:
            return None
        ruta = list(c.getRoute(auto.vid))
        i = c.getRouteIndex(auto.vid)
        if i < 0 or i >= len(ruta) - 2 or c.getRoadID(auto.vid) != ruta[i]:
            return None
        resto = ruta[i:]
        r = self.conn.simulation.findRoute(ruta[i], ruta[-1])
        nueva = list(r.edges)
        if not nueva or nueva == resto:
            return None
        antes, despues = self.costo(resto), self.costo(nueva)
        ahorro = antes - despues
        ahorro_ponderado = self.costo(resto, True) - self.costo(nueva, True)
        umbral = max(AHORRO_MIN_S, AHORRO_MIN_FRAC * antes)
        if ahorro < umbral or ahorro_ponderado < umbral:
            return None
        c.setRoute(auto.vid, nueva)
        auto.rutas.append((k, ruta[:i] + nueva))
        x, y = c.getPosition(auto.vid)
        lon, lat = red.lonlat(x, y)

        def por_calle(arcos, ajenos):
            grupos: dict[str, list] = defaultdict(lambda: [0.0, 0.0])
            for e in arcos:
                if e in ajenos:
                    continue
                nombre = red.nombre(e)
                if not nombre:
                    continue
                grupos[nombre][0] += red.net.getEdge(e).getLength()
                grupos[nombre][1] += self.tt.get(e, 0.0)
            return grupos

        evitadas = por_calle(resto, set(nueva))
        tomadas = por_calle(nueva, set(resto))
        evita = sorted(({"calle": n, "km": round(l / 1000, 2), "kmh": round(3.6 * l / max(tt, 1), 1),
                         "min": round(tt / 60, 1)} for n, (l, tt) in evitadas.items() if l >= 80),
                       key=lambda d: -d["min"])[:3]
        toma = sorted(({"calle": n, "km": round(l / 1000, 2)} for n, (l, _) in tomadas.items() if l >= 80),
                      key=lambda d: -d["km"])[:3]
        return {
            "t": k,
            "auto": auto.vid,
            "tipo": "desvio",
            "lat": r5(lat),
            "lon": r5(lon),
            "calle_actual": red.nombre(ruta[i]),
            "ahorro_s": round(ahorro),
            "resto_antes_s": round(antes),
            "resto_despues_s": round(despues),
            "evita": evita,
            "toma": toma,
            "ruta": len(auto.rutas) - 1,
        }


# ----------------------------------------------------------------------------- corridas
def demanda() -> str:
    return os.path.join(ESCENARIO, "demand", "eval", f"routes_{PERFIL}_s{SEMILLA:02d}.rou.xml")


def guardar(ruta: str, datos) -> None:
    os.makedirs(os.path.dirname(ruta), exist_ok=True)
    with open(ruta, "w", encoding="utf-8") as f:
        json.dump(datos, f, ensure_ascii=False, separators=(",", ":"))
    print(f"-> {ruta} ({os.path.getsize(ruta) / 1024:.0f} KB)", flush=True)


def leer(ruta: str):
    with open(ruta, encoding="utf-8") as f:
        return json.load(f)


def progreso(t: float, t0: float, autos: list[Auto]) -> None:
    if int(t) % 300 == 0:
        listos = sum(a.llegada is not None for a in autos)
        print(f"  t={int(t):5d} s  {time.time() - t0:6.0f} s reales  autos que llegaron: {listos}/{len(autos)}",
              flush=True)


def calles_json(red: Red, region: list[str]) -> list[dict]:
    return [{"f": [[r5(p[0]), r5(p[1])] for p in red.forma(a)], "n": red.nombre(a)} for a in region]


def rutas_json(red: Red, auto: Auto) -> list[dict]:
    return [{"desde_s": k, "trazado": [[r5(p[0]), r5(p[1])] for p in red.trazado(arcos)],
             "km": round(red.largo(arcos) / 1000, 2)} for k, arcos in auto.rutas]


def auto_json(red: Red, auto: Auto, rol: str) -> dict:
    d = {"id": rol, "nombre": auto.nombre, "pos": auto.pos, "vel": auto.vel, "calle": auto.calle,
         "rutas": rutas_json(red, auto), **auto.resumen()}
    if auto.llegada is None:
        d["km_restantes"] = round(max(0.0, red.largo(auto.rutas[-1][1]) / 1000 - auto.km), 1)
    return d


def semaforos_json(grab: Grabador, semaforos: list[dict]) -> list[dict]:
    out = []
    for s in semaforos:
        d = {k: s[k] for k in ("id", "nombre", "calle", "cruce", "dist_m")}
        d.update({"lat": r5(s["lat"]), "lon": r5(s["lon"]), "colores": grab.colores(s["id"], s["link"])})
        if s["id"] in grab.colas:
            d["colas"] = grab.colas[s["id"]]
        out.append(d)
    return out


def encuadre(trazados: list) -> list:
    lats = [p[0] for t in trazados for p in t]
    lons = [p[1] for t in trazados for p in t]
    return [[min(lats), min(lons)], [max(lats), max(lons)]]


def extremos(clave: str) -> dict:
    o_nom, (olat, olon), d_nom, (dlat, dlon) = PARES[clave]
    return {"origen": {"nombre": o_nom, "lat": r5(olat), "lon": r5(olon)},
            "destino": {"nombre": d_nom, "lat": r5(dlat), "lon": r5(dlon)}}


def correr_desvios(claves: list[str], grabar: bool) -> None:
    from tsc.controllers import WebsterController
    from tsc.sumo_env import SumoSimulation

    red = Red()
    previo = {}
    explorado = os.path.join(PARCIALES, f"explorar_desvios{ETIQUETA}.json")
    if grabar and os.path.exists(explorado):
        previo = leer(explorado)
    sim = SumoSimulation(os.path.join(ESCENARIO, "net.net.xml"), demanda(), end=FIN, seed=SEMILLA)
    eventos: list[dict] = []
    with sim:
        WebsterController(os.path.join(ESCENARIO, f"webster_plan_{PERFIL}.json")).setup(sim)
        conn = sim.conn
        pares, autos = {}, []
        for clave in claves:
            arcos = ruta_libre(red, conn, clave)
            if not arcos:
                print(f"{clave}: sin ruta", flush=True)
                continue
            sin, con = Auto(f"sin_via_{clave}", "Sin Vía", arcos), Auto(f"con_via_{clave}", "Con Vía", arcos)
            pares[clave] = (sin, con)
            autos += [sin, con]
        region = []
        if grabar:
            clave = claves[0]
            conocidas = set(pares[clave][0].rutas[0][1])
            for arcos in previo.get(clave, {}).get("rutas_con_via", []):
                conocidas |= set(arcos)
            trazados = [red.trazado(pares[clave][0].rutas[0][1])]
            trazados += [red.trazado(a) for a in previo.get(clave, {}).get("rutas_con_via", [])]
            region = red.calles_region(trazados, conocidas)
            print(f"región: {len(region)} calles", flush=True)
        grab = Grabador(red, conn, autos, region=region)
        desv = Desviador(conn, red)
        t0 = time.time()
        while sim.time < FIN:
            t = int(sim.time)
            if t == INICIO_S:
                for a in autos:
                    agregar_auto(conn, a)
            if t >= INICIO_S - 300 and t % CADA_TIEMPOS_S == 0:
                desv.muestrear()
            if t > INICIO_S and (t - INICIO_S - PRIMER_DESVIO_S) % CADA_DESVIO_S == 0:
                cargado = False
                for clave, (sin, con) in pares.items():
                    if con.salida is None or con.llegada is not None:
                        continue
                    if not cargado:
                        desv.cargar()
                        cargado = True
                    ev = desv.revisar(red, con, grab.k)
                    if ev:
                        ev["auto"] = "con_via"
                        ev["par"] = clave
                        eventos.append(ev)
                        print(f"  {clave}: desvío en t+{ev['t']} s, ahorra {ev['ahorro_s']} s "
                              f"(evita {[e['calle'] for e in ev['evita']]}, toma {[e['calle'] for e in ev['toma']]})",
                              flush=True)
            sim.step()
            grab.paso()
            progreso(sim.time, t0, autos)
            if t > INICIO_S and (grab.terminado() or t - INICIO_S > LIMITE_S):
                break
            if grabar and pares:
                # Grabando: si el auto con Vía llegó y el otro sigue en un taco, basta con
                # mostrarlo unos minutos más.
                sin, con = pares[claves[0]]
                if con.llegada is not None and sin.llegada is None and grab.k - con.llegada >= ESPERA_FINAL_S:
                    break

    filas = {}
    print(f"\n{'par':32s} {'sin Vía':>9s} {'con Vía':>9s} {'ahorro':>7s} {'desvíos':>7s} {'km sin/con':>11s}")
    for clave, (sin, con) in pares.items():
        rs, rc = sin.resumen(), con.resumen()
        ds, dc = rs["duracion_s"], rc["duracion_s"]
        ahorro = None if ds is None or dc is None else ds - dc
        n = sum(1 for e in eventos if e["par"] == clave)
        print(f"{clave:32s} {fmt_min(ds):>9s} {fmt_min(dc):>9s} {fmt_min(ahorro):>7s} {n:7d} "
              f"{rs['km']:5.1f}/{rc['km']:<5.1f}")
        filas[clave] = {"sin_via": rs, "con_via": rc, "desvios": n,
                        "rutas_con_via": [arcos for _, arcos in con.rutas[1:]]}
    if not grabar:
        guardar(explorado, filas)
        return

    clave = claves[0]
    sin, con = pares[clave]
    for e in eventos:
        e.pop("par", None)
    semaforos, vistos = [], set()
    for a in (sin, con):
        for _, arcos in a.rutas:
            for s in red.semaforos_de_ruta(arcos):
                if s["id"] not in vistos:
                    vistos.add(s["id"])
                    semaforos.append(s)
    rs, rc = sin.resumen(), con.resumen()
    duracion = 1 + max(x for x in (rs["llegada_s"], rc["llegada_s"], grab.k) if x is not None)
    todos = [red.trazado(arcos) for a in (sin, con) for _, arcos in a.rutas]
    datos = {
        "version": 1,
        "id": "desvios",
        "titulo": "Rutas que esquivan la congestión",
        "resumen_corto": "Un auto con Vía cambia de ruta según la congestión; otro sigue la ruta habitual.",
        "perfil": "Punta tarde",
        "control": "Plan Webster (el de la simulación en vivo)",
        "fuente": f"SUMO, Las Condes + Providencia, demanda EOD punta tarde (réplica de evaluación s{SEMILLA:02d}), "
                  f"semilla {SEMILLA}; los autos salen en el segundo {INICIO_S} de la hora simulada.",
        "inicio_sim_s": INICIO_S,
        "duracion_s": duracion,
        **extremos(clave),
        "encuadre": [[r5(p) for p in q] for q in encuadre(todos)],
        "calles": calles_json(red, region),
        "mundos": [{
            "id": "base",
            "nombre": "Punta tarde",
            "trafico": {"cada_s": CADA_TRAFICO_S, "niveles": grab.niveles},
            "semaforos": semaforos_json(grab, semaforos),
            "autos": [auto_json(red, sin, "sin_via"), auto_json(red, con, "con_via")],
            "decisiones": {},
        }],
        "eventos": eventos,
        "nota": ("Vía revisa la ruta cada minuto con la congestión simulada de ese momento; no sabe cómo seguirá "
                 "el tráfico. "
                 + ("En esta corrida el auto sin Vía queda detenido en un taco bloqueado: la simulación de la tesis "
                    "no saca autos de los bloqueos (sin teletransporte), así que ese auto no llega en lo grabado."
                    if rs["llegada_s"] is None else "")).strip(),
        "parametros": {"cada_desvio_s": CADA_DESVIO_S, "ahorro_min_s": AHORRO_MIN_S,
                       "ahorro_min_frac": AHORRO_MIN_FRAC, "factor_velocidad": FACTOR_VELOCIDAD},
    }
    guardar(os.path.join(SALIDA_APP, "desvios.json"), datos)


def fmt_min(s) -> str:
    return "—" if s is None else f"{s / 60:.1f} min"


def correr_semaforos(claves: list[str], control: str, grabar: bool) -> None:
    import numpy as np

    from tsc.rl_env import accion_real, controlled_tls, make_parallel_env

    red = Red()
    tls_ids = controlled_tls(ESCENARIO, "auto")
    env = make_parallel_env(
        net_file=os.path.join(ESCENARIO, "net.net.xml"), route_file=demanda(), reward="nula",
        num_seconds=FIN, seed=SEMILLA, tls_ids=tls_ids, obs="fase" if control == "ippo" else "estandar",
        delta_time=5, min_green=10, max_green=60,
    )
    inner = env.unwrapped.env
    if control != "ippo":
        inner.fixed_ts = True  # los semáforos siguen el programa de la red
    modelo = None
    if control == "ippo":
        from stable_baselines3 import PPO

        import tsc.mappo  # noqa: F401  (registra la política de MAPPO para PPO.load)
        modelo = PPO.load(MODELO_IPPO, device="cpu")
    obs, _ = env.reset()
    conn = inner.sumo
    if control == "webster":
        from tsc.controllers import WebsterController
        from tsc.sumo_env import TrafficLight
        shim = types.SimpleNamespace(conn=conn, time=conn.simulation.getTime(),
                                     tls={t: TrafficLight(t, conn) for t in conn.trafficlight.getIDList()})
        WebsterController(os.path.join(ESCENARIO, f"webster_plan_{PERFIL}.json")).setup(shim)

    autos, semaforos = [], {}
    for clave in claves:
        arcos = ruta_libre(red, conn, clave)
        if not arcos:
            print(f"{clave}: sin ruta", flush=True)
            continue
        a = Auto(f"auto_{clave}", "Tiempo fijo" if control == "fijo" else "Vía adaptativo", arcos)
        autos.append(a)
        semaforos[a.vid] = red.semaforos_de_ruta(arcos)
    region = []
    if grabar:
        arcos = autos[0].rutas[0][1]
        region = red.calles_region([red.trazado(arcos)], set(arcos))
        print(f"región: {len(region)} calles, {len(semaforos[autos[0].vid])} semáforos en la ruta", flush=True)
    grab = Grabador(red, conn, autos, region=region)
    if grabar:
        grab.vigilar_colas(semaforos[autos[0].vid])

    paso_original = inner._sumo_step

    def paso():
        if int(conn.simulation.getTime()) == INICIO_S:
            for a in autos:
                agregar_auto(conn, a)
        paso_original()
        grab.paso()

    inner._sumo_step = paso

    decisiones: dict[str, list] = defaultdict(list)
    if control == "ippo" and grabar:
        en_ruta = [s for s in semaforos[autos[0].vid] if s["id"] in inner.traffic_signals]
        aplicar_original = inner._apply_actions

        def aplicar(actions):
            antes = {}
            for s in en_ruta:
                ts = inner.traffic_signals[s["id"]]
                if ts.time_to_act:
                    antes[s["id"]] = (ts.green_phase, ts.time_since_last_phase_change)
            aplicar_original(actions)
            if grab.k < 0 or autos[0].llegada is not None:
                return
            for s in en_ruta:
                if s["id"] not in antes:
                    continue
                ts = inner.traffic_signals[s["id"]]
                fase0, desde_cambio = antes[s["id"]]
                fase1 = ts.green_phase

                def sirve(f):
                    estado = ts.green_phases[f].state
                    return int(s["link"] < len(estado) and estado[s["link"]] in "Gg")

                cola_ruta, cola_otra, otra = grab.cola(s["id"])
                decisiones[s["id"]].append([grab.k, sirve(fase0), sirve(fase1), int(fase0 != fase1),
                                            max(0, desde_cambio - ts.yellow_time), cola_ruta, cola_otra, otra])

        inner._apply_actions = aplicar

    t0 = time.time()
    obs_dim = modelo.observation_space.shape[0] if modelo else 0
    while env.agents:
        actions = {}
        if modelo is not None:
            agentes = list(obs)
            lote = np.zeros((len(agentes), obs_dim), dtype=np.float32)
            for i, agente in enumerate(agentes):
                lote[i, : len(obs[agente])] = obs[agente]
            salidas, _ = modelo.predict(lote, deterministic=True)
            actions = {a: accion_real(salidas[i], env.action_space(a).n) for i, a in enumerate(agentes)}
        obs, _, term, trunc, _ = env.step(actions)
        t = conn.simulation.getTime()
        if int(t) % 300 < 5:
            progreso(int(t) - int(t) % 300, t0, autos)
        if t > INICIO_S and (grab.terminado() or t - INICIO_S > LIMITE_S):
            break
        if all(trunc.values()):
            break

    filas = {}
    print(f"\n{'par':32s} {control:>10s} {'detenido':>9s} {'paradas':>7s} {'km':>5s}")
    for a in autos:
        r = a.resumen()
        clave = a.vid[len("auto_"):]
        print(f"{clave:32s} {fmt_min(r['duracion_s']):>10s} {fmt_min(r['detenido_s']):>9s} {r['paradas']:7d} {r['km']:5.1f}")
        filas[clave] = r
    if not grabar:
        guardar(os.path.join(PARCIALES, f"explorar_semaforos_{control}{ETIQUETA}.json"), filas)
        env.close()
        return
    a = autos[0]
    clave = a.vid[len("auto_"):]
    mundo = {
        "id": control,
        "nombre": "Programa fijo (hoy)" if control == "fijo" else ("Plan Webster" if control == "webster"
                                                                   else "Vía adaptativo (IPPO)"),
        "trafico": {"cada_s": CADA_TRAFICO_S, "niveles": grab.niveles},
        "semaforos": semaforos_json(grab, semaforos[a.vid]),
        "autos": [auto_json(red, a, control)],
        "decisiones": dict(decisiones),
        "region": region,
        "calles": calles_json(red, region),
        "k_final": grab.k,
    }
    guardar(os.path.join(PARCIALES, f"semaforos_{clave}_{control}.json"), mundo)
    env.close()


def unir(clave: str, controles: list[str]) -> None:
    mundos = [leer(os.path.join(PARCIALES, f"semaforos_{clave}_{c}.json")) for c in controles]
    if any(m["region"] != mundos[0]["region"] for m in mundos):
        raise SystemExit("las corridas no tienen la misma región: ¿misma ruta?")
    calles = mundos[0]["calles"]
    duracion = 1 + max(max(a["llegada_s"] if a["llegada_s"] is not None else m["k_final"] for a in m["autos"])
                       for m in mundos)
    for m in mundos:
        for k in ("region", "calles", "k_final"):
            m.pop(k)
    trazado = mundos[0]["autos"][0]["rutas"][0]["trazado"]
    base, prueba = mundos[0]["autos"][0], mundos[-1]["autos"][0]
    # Cómo le fue a cada control en las rutas exploradas: el caso grabado es uno de ellos.
    nota = ("Caso ilustrativo. En la evaluación completa de la tesis (punta tarde, 10 réplicas) los semáforos "
            "de Vía reducen la demora media un 2,6 % frente al programa fijo y empatan con el plan Webster.")
    exp = [os.path.join(PARCIALES, f"explorar_semaforos_{c}.json") for c in controles]
    if all(os.path.exists(p) for p in exp):
        a, b = leer(exp[0]), leer(exp[-1])
        pares = [(a[k]["duracion_s"], b[k]["duracion_s"]) for k in a
                 if k in b and a[k]["duracion_s"] and b[k]["duracion_s"]]
        if pares:
            mejores = [x - y for x, y in pares if y < x]
            nota = (f"Caso ilustrativo, elegido entre {len(a)} rutas probadas: en las {len(pares)} donde ambos autos "
                    f"llegaron, Vía fue más rápido en {len(mejores)}"
                    + (f" (entre {min(mejores) / 60:.0f} y {max(mejores) / 60:.0f} min menos)".replace(".", ",")
                       if mejores else "")
                    + ". " + nota[len("Caso ilustrativo. "):])
    datos = {
        "version": 1,
        "id": "semaforos",
        "titulo": "Semáforos que se adaptan al tráfico",
        "resumen_corto": "La misma ruta y el mismo tráfico con el programa fijo de hoy y con los semáforos de Vía.",
        "perfil": "Punta tarde",
        "control": " vs ".join(m["nombre"] for m in mundos),
        "fuente": f"SUMO, Las Condes + Providencia, demanda EOD punta tarde (réplica de evaluación s{SEMILLA:02d}), "
                  f"semilla {SEMILLA}; agente IPPO de la tesis (ppo_fase_wait_adam_eod_mixto_s2) en 487 semáforos. "
                  f"El auto sale en el segundo {INICIO_S} de la hora simulada.",
        "inicio_sim_s": INICIO_S,
        "duracion_s": duracion,
        **extremos(clave),
        "encuadre": [[p for p in q] for q in encuadre([trazado])],
        "calles": calles,
        "mundos": mundos,
        "eventos": [],
        "nota": nota,
        "comparacion": {"base": base["duracion_s"], "via": prueba["duracion_s"]},
    }
    guardar(os.path.join(SALIDA_APP, "semaforos.json"), datos)


def main() -> None:
    global INICIO_S, FACTOR_LOCAL, ETIQUETA
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("accion", choices=["explorar", "generar", "unir"])
    ap.add_argument("demo", nargs="?", choices=["desvios", "semaforos"], default="semaforos")
    ap.add_argument("--par", help="par origen-destino (ver PARES); explorar usa todos si se omite")
    ap.add_argument("--control", choices=["fijo", "webster", "ippo"], default="fijo")
    ap.add_argument("--controles", default="fijo,ippo", help="unir: corridas a juntar, la base primero")
    ap.add_argument("--inicio", type=int, default=INICIO_S, help="segundo simulado en que salen los autos")
    ap.add_argument("--factor-local", type=float, default=FACTOR_LOCAL)
    ap.add_argument("--etiqueta", default="", help="sufijo de los archivos de explorar (para comparar variantes)")
    args = ap.parse_args()
    INICIO_S, FACTOR_LOCAL, ETIQUETA = args.inicio, args.factor_local, args.etiqueta
    if args.accion == "unir":
        unir(args.par, args.controles.split(","))
        return
    claves = [args.par] if args.par else list(PARES)
    grabar = args.accion == "generar"
    if grabar and not args.par:
        raise SystemExit("generar necesita --par")
    if args.demo == "desvios":
        correr_desvios(claves, grabar)
    else:
        correr_semaforos(claves, args.control, grabar)


if __name__ == "__main__":
    main()
