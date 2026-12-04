#!/usr/bin/env python3
"""Tablas y figuras finales del escenario por área (por defecto, Las Condes + Providencia).

    python scripts/analisis/resumen_area.py --scenario scenarios/las_condes_providencia

Versión 2 (4-dic-2026): solo los controladores vigentes, todos en la red actual
(depurada, con la corrección de verdes inseguros), en valle y punta tarde, que son los
perfiles validados con TomTom. La punta mañana usa los resultados de la punta tarde
(doc 14, §9); con --perfiles se puede agregar como corrida exploratoria.

Lee:
    results/<escenario>_<perfil>_baselines.json       líneas base e IPPO, 10 réplicas
    results/<escenario>_<perfil>_providencia.json     H3: IPPO vs MAPPO en Providencia
    results/<escenario>_eod_punta_tarde_{base5,cierre,alza}_baselines.json   robustez
    models/<escenario>/*_log/progress.csv              curvas de aprendizaje

Escribe:
    results/<escenario>_resumen.md     tablas por perfil: media ± IC 95 %, % y p (Wilcoxon
                                       pareado por réplica) frente a Webster, H3 y robustez
    results/<escenario>_resumen.json   lo mismo en datos
    results/figuras_<escenario>/       demora_por_perfil.png, mejora_vs_webster.png,
                                       metricas_<perfil>.png, h3_providencia.png,
                                       robustez.png, aprendizaje.png

Métrica principal: demora media por vehículo incluyendo a los que no terminaron
(`delay_all_mean`). Los resultados de redes anteriores (`*_red19nov`, `maxpressure_defecto`)
quedan en los mismos archivos como registro y no entran (usar --controladores para verlos).
"""
from __future__ import annotations

import argparse
import csv
import glob
import json
import math
import os
import statistics
import sys

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402

try:
    from scipy.stats import wilcoxon
except ImportError:  # sin scipy las tablas salen sin p
    wilcoxon = None

if sys.platform == "win32":
    try:
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass

TITULOS = {"eod_valle": "Valle", "eod_punta_tarde": "Punta tarde",
           "eod_punta_manana": "Punta mañana (exploratoria)", "eod_sobresaturado": "Sobresaturado"}
VIGENTES = ["fixed", "webster", "greedy", "maxpressure", "ippo_mixto_s0", "ippo_mixto_s1", "ippo_mixto_s2"]
CLASICOS = ["fixed", "webster", "greedy", "maxpressure"]
REFERENCIA = "webster"
NOMBRES = {"fixed": "Tiempo fijo", "webster": "Webster", "greedy": "Voraz",
           "maxpressure": "Max-Pressure ajustado"}
# Paleta categórica de referencia (skill dataviz), en orden fijo: el color sigue al
# controlador en todos los gráficos. Las tres semillas de IPPO comparten tono (violeta).
COLOR = {"fixed": "#8a8984", "webster": "#2a78d6", "greedy": "#eda100", "maxpressure": "#1baf7a",
         "ippo_mixto_s0": "#6250d6", "ippo_mixto_s1": "#8f83e3", "ippo_mixto_s2": "#3d2fa3",
         "ippo": "#6250d6", "mappo": "#e34948"}
PALETA_EXTRA = ["#eb6834", "#e87ba4", "#008300", "#e34948"]
TINTA, TINTA_2, GRILLA, FONDO = "#0b0b0b", "#52514e", "#e4e3df", "#fcfcfb"
T95 = {2: 12.71, 3: 4.30, 4: 3.18, 5: 2.78, 6: 2.57, 7: 2.45, 8: 2.36, 9: 2.31, 10: 2.26}
METRICAS = [("delay_all_mean", "Demora media (s/veh)\nincluye no terminados"),
            ("time_loss_mean", "timeLoss de viajes\nterminados (s/veh)"),
            ("queue_mean", "Cola media en la red\n(vehículos detenidos)"),
            ("vehicles_finished", "Viajes terminados\nen la hora")]


def ic95(xs):
    n = len(xs)
    return T95.get(n, 2.045 if n <= 30 else 1.96) * statistics.stdev(xs) / math.sqrt(n) if n >= 2 else float("nan")


def nombre(c: str) -> str:
    if c in NOMBRES:
        return NOMBRES[c]
    return (c.replace("ippo_mixto_s", "IPPO s").replace("ippo_providencia_s", "IPPO s")
            .replace("mappo_providencia_s", "MAPPO s").replace("ippo_", "IPPO "))


def es(x: float, dec: int = 0) -> str:
    """Número con coma decimal y punto de miles, como en los documentos de la tesis."""
    s = f"{x:,.{dec}f}"
    return s.replace(",", "§").replace(".", ",").replace("§", ".")


def pct(x: float) -> str:
    """Porcentaje con signo explícito (+3,9 % / −10,8 %)."""
    return ("+" if x > 0 else "") + es(x, 1).replace("-", "−") + " %"


def pval(p) -> str:
    if p is None or (isinstance(p, float) and math.isnan(p)):
        return "—"
    return "< 0,001" if p < 0.001 else es(p, 3)


def estilo(ax):
    ax.set_facecolor(FONDO)
    for lado in ("top", "right"):
        ax.spines[lado].set_visible(False)
    for lado in ("left", "bottom"):
        ax.spines[lado].set_color(GRILLA)
    ax.tick_params(colors=TINTA_2, labelsize=9)
    ax.yaxis.label.set_color(TINTA_2)
    ax.xaxis.label.set_color(TINTA_2)
    ax.grid(axis="y", color=GRILLA, linewidth=0.8)
    ax.set_axisbelow(True)


def leer(ruta):
    return json.load(open(ruta, encoding="utf-8")) if os.path.exists(ruta) else None


def por_controlador(filas, controladores=None):
    out = {}
    for r in filas:
        c = r["controller"]
        if controladores is None or c in controladores:
            out.setdefault(c, {})[r["seed"]] = r
    return out


def resumir(runs: dict) -> dict:
    """runs: {semilla: fila}. Media e IC 95 % de cada métrica."""
    d = {"n": len(runs)}
    for m, _ in METRICAS + [("vehicles_pending_end", ""), ("vehicles_running_end", ""), ("throughput", "")]:
        xs = [r[m] for r in runs.values() if r.get(m) is not None and not (isinstance(r[m], float) and math.isnan(r[m]))]
        if xs:
            d[m] = statistics.fmean(xs)
            d[m + "_ic95"] = ic95(xs)
    return d


def pareado(a: dict, b: dict, m: str = "delay_all_mean"):
    """% de cambio de a frente a b y p de Wilcoxon, sobre las réplicas comunes."""
    comunes = sorted(set(a) & set(b))
    xa, xb = [a[s][m] for s in comunes], [b[s][m] for s in comunes]
    if not comunes:
        return float("nan"), None, 0
    cambio = 100 * (statistics.fmean(xa) / statistics.fmean(xb) - 1)
    p = None
    if wilcoxon and len(comunes) >= 5 and any(x != y for x, y in zip(xa, xb)):
        p = float(wilcoxon(xa, xb).pvalue)
    return cambio, p, len(comunes)


def guardar(fig, ruta):
    fig.savefig(ruta, dpi=160, facecolor=FONDO)
    plt.close(fig)


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--scenario", default="scenarios/las_condes_providencia")
    ap.add_argument("--perfiles", default="eod_valle,eod_punta_tarde",
                    help="perfiles a incluir (eod_punta_manana es exploratorio: doc 14, §9)")
    ap.add_argument("--controladores", default=",".join(VIGENTES),
                    help="controladores de las tablas principales; 'todos' incluye los de redes anteriores")
    a = ap.parse_args()
    esc = os.path.basename(os.path.normpath(a.scenario))
    figs = os.path.join("results", f"figuras_{esc}")
    os.makedirs(figs, exist_ok=True)
    plt.rcParams.update({"font.size": 10, "axes.titlesize": 11, "axes.titleweight": "bold",
                         "axes.titlecolor": TINTA, "figure.facecolor": FONDO})
    filtro = None if a.controladores == "todos" else a.controladores.split(",")

    # ------------------------------------------------------------- datos principales
    runs, res = {}, {}
    for p in a.perfiles.split(","):
        filas = leer(os.path.join("results", f"{esc}_{p}_baselines.json"))
        if filas:
            runs[p] = por_controlador(filas, filtro)
            res[p] = {c: resumir(r) for c, r in runs[p].items()}
    if not res:
        sys.exit(f"No hay resultados en results/{esc}_<perfil>_baselines.json")
    orden = [c for c in (filtro or VIGENTES) if any(c in r for r in res.values())]
    orden += sorted({c for r in res.values() for c in r} - set(orden))
    color = {c: COLOR.get(c, PALETA_EXTRA[i % len(PALETA_EXTRA)]) for i, c in enumerate(orden)}
    perfiles = [(p, TITULOS.get(p, p)) for p in res]

    salida = {"perfiles": {}, "h3": {}, "robustez": {}}
    md = [f"# Resultados finales: {esc}\n",
          "Generado por `scripts/analisis/resumen_area.py` (versión 2, 4-dic-2026). Todos los controladores "
          "corrieron en la red actual y con las mismas réplicas de demanda. Métrica primaria: `delay_all` "
          "(demora media por vehículo, incluye a los que siguen en la red o esperan entrar). Media ± IC 95 % "
          "(t de Student); p = Wilcoxon pareado por réplica frente a Webster. Negativo = mejor.\n"]

    # ------------------------------------------------------------- tablas por perfil
    for p, titulo in perfiles:
        r = res[p]
        ref = runs[p].get(REFERENCIA)
        md.append(f"\n## {titulo} ({max(d['n'] for d in r.values())} réplicas)\n")
        md.append("| Controlador | delay_all (s) | vs Webster | p | timeLoss (s) | Cola media | Terminados |")
        md.append("|---|---:|---:|---:|---:|---:|---:|")
        salida["perfiles"][p] = {}
        for c in orden:
            if c not in r:
                continue
            d = r[c]
            cambio, pv, _ = pareado(runs[p][c], ref) if ref and c != REFERENCIA else (float("nan"), None, 0)
            d["vs_webster_pct"], d["p_wilcoxon"] = cambio, pv
            salida["perfiles"][p][c] = d
            negrita = "**" if c == REFERENCIA else ""
            md.append(f"| {negrita}{nombre(c)}{negrita} | {es(d['delay_all_mean'])} ± {es(d['delay_all_mean_ic95'])} | "
                      f"{'—' if math.isnan(cambio) else pct(cambio)} | {pval(pv)} | "
                      f"{es(d['time_loss_mean'])} ± {es(d['time_loss_mean_ic95'])} | "
                      f"{es(d['queue_mean'])} ± {es(d['queue_mean_ic95'])} | {es(d['vehicles_finished'])} |")
        # ganancias de IPPO en cola y timeLoss frente a Webster (lectura de H1)
        for c in [x for x in orden if x.startswith("ippo") and x in r]:
            for m in ("queue_mean", "time_loss_mean"):
                cambio, pv, _ = pareado(runs[p][c], ref, m) if ref else (float("nan"), None, 0)
                salida["perfiles"][p][c][f"vs_webster_{m}_pct"] = cambio
                salida["perfiles"][p][c][f"p_{m}"] = pv

    # ------------------------------------------------------------- H3: Providencia
    h3_md = []
    for p in a.perfiles.split(","):
        filas = leer(os.path.join("results", f"{esc}_{p}_providencia.json"))
        if not filas:
            continue
        rp = por_controlador(filas)
        fijo = runs.get(p, {}).get("fixed") or por_controlador(leer(os.path.join("results", f"{esc}_{p}_baselines.json")), ["fixed"]).get("fixed", {})

        def juntar(prefijo):
            # n = semillas × réplicas; la clave pareada es (semilla del modelo, réplica)
            return {(c[-2:], s): f for c, rs in rp.items() if c.startswith(prefijo) for s, f in rs.items()}

        ippo, mappo = juntar("ippo_providencia"), juntar("mappo_providencia")
        if not ippo or not mappo:
            continue
        def por_replica(runs_):
            # frente a tiempo fijo se promedian las semillas del modelo en cada réplica (n = 10),
            # para no contar tres veces la misma corrida de tiempo fijo
            out = {}
            for (_, s), f in runs_.items():
                out.setdefault(s, []).append(f["delay_all_mean"])
            return {s: {"delay_all_mean": statistics.fmean(v)} for s, v in out.items()}

        cm, pm, n = pareado(mappo, ippo)
        ci, pi, _ = pareado(por_replica(ippo), fijo)
        cmf, pmf, _ = pareado(por_replica(mappo), fijo)
        di, dm = resumir(ippo), resumir(mappo)
        salida["h3"][p] = {"n": n, "ippo": di, "mappo": dm, "mappo_vs_ippo_pct": cm, "p": pm,
                           "ippo_vs_fijo_pct": ci, "p_ippo_fijo": pi, "mappo_vs_fijo_pct": cmf, "p_mappo_fijo": pmf,
                           "por_semilla": {}}
        for sem in sorted({k[0] for k in ippo}):
            a_ = {k: v for k, v in mappo.items() if k[0] == sem}
            b_ = {k: v for k, v in ippo.items() if k[0] == sem}
            c_, p_, _ = pareado(a_, b_)
            salida["h3"][p]["por_semilla"][sem] = {"mappo_vs_ippo_pct": c_, "p": p_}
        h3_md.append(f"| {TITULOS.get(p, p)} | {es(di['delay_all_mean'])} ± {es(di['delay_all_mean_ic95'])} | "
                     f"{es(dm['delay_all_mean'])} ± {es(dm['delay_all_mean_ic95'])} | {pct(cm)} | {pval(pm)} | "
                     f"{pct(ci)} (p {pval(pi)}) | {pct(cmf)} (p {pval(pmf)}) |")
    if h3_md:
        n = next(iter(salida["h3"].values()))["n"]
        md.append(f"\n## H3: IPPO vs MAPPO controlando los 206 semáforos de Providencia (n = {n})\n")
        md.append("El resto del área queda en tiempo fijo. MAPPO vs IPPO: pareado por semilla del modelo y réplica "
                  "(n = 3 × 10). Frente a tiempo fijo: promedio de las semillas en cada réplica (n = 10).\n")
        md.append("| Perfil | IPPO | MAPPO | MAPPO vs IPPO | p | IPPO vs tiempo fijo | MAPPO vs tiempo fijo |")
        md.append("|---|---:|---:|---:|---:|---:|---:|")
        md += h3_md

    # ------------------------------------------------------------- robustez
    base = leer(os.path.join("results", f"{esc}_eod_punta_tarde_base5_baselines.json"))
    if base:
        rb = por_controlador(base, filtro)
        md.append("\n## Robustez (punta tarde, 5 réplicas pareadas con la misma base)\n")
        md.append("Δ sobre `delay_all` (s/veh) y, para el alza, también sobre la demora total "
                  "(`delay_all` × vehículos considerados), porque el alza agrega vehículos.\n")
        md.append("| Controlador | Base | Cierre de pista | Δ cierre | p | Alza del 30 % | Δ alza | p | Δ demora total (alza) |")
        md.append("|---|---:|---:|---:|---:|---:|---:|---:|---:|")
        pert = {}
        for nombre_p in ("cierre", "alza"):
            f = leer(os.path.join("results", f"{esc}_eod_punta_tarde_{nombre_p}_baselines.json"))
            if f:
                pert[nombre_p] = por_controlador(f, filtro)
        for c in orden:
            if c not in rb:
                continue
            fila = f"| {nombre(c)} | {es(resumir(rb[c])['delay_all_mean'])}"
            salida["robustez"][c] = {"base": resumir(rb[c])}
            for nombre_p in ("cierre", "alza"):
                rr = pert.get(nombre_p, {}).get(c)
                if rr:
                    cambio, pv, _ = pareado(rr, rb[c])
                    salida["robustez"][c][nombre_p] = {**resumir(rr), "delta_pct": cambio, "p": pv}
                    fila += f" | {es(resumir(rr)['delay_all_mean'])} | {pct(cambio)} | {pval(pv)}"
                    if nombre_p == "alza":
                        tot = lambda rs: statistics.fmean(f["delay_all_mean"] * f["vehicles_considered"] for f in rs.values())
                        dt = 100 * (tot(rr) / tot(rb[c]) - 1)
                        salida["robustez"][c][nombre_p]["delta_demora_total_pct"] = dt
                        fila += f" | {pct(dt)}"
                else:
                    fila += " | — | — | —" + (" | —" if nombre_p == "alza" else "")
            md.append(fila + " |")
        md.append("\nCon n = 5 el p mínimo posible del Wilcoxon bilateral es 0,0625.")

    open(os.path.join("results", f"{esc}_resumen.md"), "w", encoding="utf-8").write("\n".join(md) + "\n")
    json.dump(salida, open(os.path.join("results", f"{esc}_resumen.json"), "w", encoding="utf-8"),
              indent=1, ensure_ascii=False, default=str)

    # ------------------------------------------------------------- figura: demora por perfil
    fig, ax = plt.subplots(figsize=(9, 4.8))
    estilo(ax)
    ancho = 0.8 / len(orden)
    for i, c in enumerate(orden):
        xs, ys, er = [], [], []
        for j, (p, _) in enumerate(perfiles):
            d = res[p].get(c)
            if d:
                xs.append(j - 0.4 + ancho * (i + 0.5))
                ys.append(d["delay_all_mean"])
                er.append(d.get("delay_all_mean_ic95", 0))
        ax.bar(xs, ys, width=ancho, color=color[c], edgecolor=FONDO, linewidth=1.5, label=nombre(c), zorder=2)
        ax.errorbar(xs, ys, yerr=er, fmt="none", ecolor=TINTA_2, elinewidth=1, capsize=2, zorder=3)
    for j, (p, _) in enumerate(perfiles):  # línea de Webster como referencia en cada grupo
        w = res[p].get(REFERENCIA)
        if w:
            ax.hlines(w["delay_all_mean"], j - 0.42, j + 0.42, colors=COLOR["webster"], linestyles="--", linewidth=1, zorder=4)
    ax.set_xticks(range(len(perfiles)))
    ax.set_xticklabels([f"{t}\n(n = {max(d['n'] for d in res[p].values())} réplicas)" for p, t in perfiles], color=TINTA)
    ax.set_ylabel("Demora media (s por vehículo)")
    ax.set_title("Demora media por vehículo en Las Condes + Providencia (media ± IC 95 %)", loc="left")
    ax.legend(ncol=4, frameon=False, fontsize=9, loc="upper left", bbox_to_anchor=(0, -0.16))
    fig.tight_layout()
    guardar(fig, os.path.join(figs, "demora_por_perfil.png"))

    # ------------------------------------------------------------- figura: cambio frente a Webster
    otros = [c for c in orden if c != REFERENCIA]
    fig, ax = plt.subplots(figsize=(9, 4.6))
    estilo(ax)
    ancho = 0.8 / len(otros)
    for i, c in enumerate(otros):
        xs, ys, ps = [], [], []
        for j, (p, _) in enumerate(perfiles):
            d = salida["perfiles"][p].get(c)
            if d and not math.isnan(d.get("vs_webster_pct", float("nan"))):
                xs.append(j - 0.4 + ancho * (i + 0.5))
                ys.append(d["vs_webster_pct"])
                ps.append(d.get("p_wilcoxon"))
        ax.bar(xs, ys, width=ancho, color=color[c], edgecolor=FONDO, linewidth=1.5, label=nombre(c), zorder=2)
        for x, y, pv in zip(xs, ys, ps):
            marca = "" if pv is not None and pv < 0.05 else "\n(n.s.)"
            ax.annotate(f"{('+' if y > 0 else '') + es(y, 0).replace('-', '−')} %{marca}", (x, y), xytext=(0, 3), textcoords="offset points",
                        ha="center", va="bottom", fontsize=7.5, color=TINTA_2)
    ax.axhline(0, color=COLOR["webster"], linewidth=1.2)
    ax.axhline(-10, color=TINTA_2, linewidth=0.8, linestyle=":")
    ax.annotate("meta de H1: −10 %", (len(perfiles) - 0.55, -10), xytext=(0, -11), textcoords="offset points",
                fontsize=8, color=TINTA_2, ha="right")
    ax.set_xticks(range(len(perfiles)))
    ax.set_xticklabels([t for _, t in perfiles], color=TINTA)
    ax.set_ylabel("Cambio en la demora frente a Webster (%)")
    ax.set_title("Demora frente a Webster (0 = igual; negativo = mejor; n.s. = p ≥ 0,05)", loc="left")
    ax.set_ylim(min(-14, ax.get_ylim()[0]), ax.get_ylim()[1] * 1.12)
    ax.legend(ncol=3, frameon=False, fontsize=9, loc="upper left", bbox_to_anchor=(0, -0.08))
    fig.tight_layout()
    guardar(fig, os.path.join(figs, "mejora_vs_webster.png"))

    # ------------------------------------------------------------- figuras: métricas por perfil
    for p, titulo in perfiles:
        cs = [c for c in orden if c in res[p]]
        fig, axs = plt.subplots(1, len(METRICAS), figsize=(13, 0.45 * len(cs) + 1.9), sharey=True)
        for ax, (m, etiqueta) in zip(axs, METRICAS):
            estilo(ax)
            ax.grid(axis="y", visible=False)
            ax.grid(axis="x", color=GRILLA, linewidth=0.8)
            ys = list(range(len(cs)))[::-1]
            vals = [res[p][c].get(m, float("nan")) for c in cs]
            errs = [res[p][c].get(m + "_ic95", 0) for c in cs]
            ax.barh(ys, vals, height=0.62, color=[color[c] for c in cs], edgecolor=FONDO, linewidth=1.5, zorder=2)
            ax.errorbar(vals, ys, xerr=errs, fmt="none", ecolor=TINTA_2, elinewidth=1, capsize=2, zorder=3)
            for y, v, e in zip(ys, vals, errs):
                ax.annotate(es(v), (v + e, y), xytext=(5, 0), textcoords="offset points", va="center",
                            fontsize=8, color=TINTA)
            ax.set_title(etiqueta, loc="left", fontsize=9.5)
            ax.margins(x=0.24)
        axs[0].set_yticks(list(range(len(cs)))[::-1])
        axs[0].set_yticklabels([nombre(c) for c in cs], color=TINTA)
        n = max(d["n"] for d in res[p].values())
        fig.suptitle(f"{titulo}: métricas por controlador (n = {n} réplicas, media ± IC 95 %)", x=0.01, ha="left",
                     fontweight="bold", color=TINTA)
        fig.tight_layout()
        guardar(fig, os.path.join(figs, f"metricas_{p}.png"))

    # ------------------------------------------------------------- figura: H3
    if salida["h3"]:
        ps = list(salida["h3"])
        fig, ax = plt.subplots(figsize=(7.5, 4.4))
        estilo(ax)
        for k, (clave, etiqueta) in enumerate([("ippo", "IPPO (independiente)"), ("mappo", "MAPPO (crítico centralizado)")]):
            xs = [j - 0.18 + 0.36 * k for j in range(len(ps))]
            ys = [salida["h3"][p][clave]["delay_all_mean"] for p in ps]
            er = [salida["h3"][p][clave]["delay_all_mean_ic95"] for p in ps]
            ax.bar(xs, ys, width=0.34, color=COLOR[clave], edgecolor=FONDO, linewidth=1.5, label=etiqueta, zorder=2)
            ax.errorbar(xs, ys, yerr=er, fmt="none", ecolor=TINTA_2, elinewidth=1, capsize=3, zorder=3)
        for j, p in enumerate(ps):
            h = salida["h3"][p]
            top = max(h["ippo"]["delay_all_mean"], h["mappo"]["delay_all_mean"]) + 25
            ax.annotate(f"MAPPO {pct(h['mappo_vs_ippo_pct'])} (p {pval(h['p'])})", (j, top),
                        ha="center", fontsize=8.5, color=TINTA)
        ax.set_xticks(range(len(ps)))
        ax.set_xticklabels([TITULOS.get(p, p) for p in ps], color=TINTA)
        ax.set_ylabel("Demora media (s por vehículo)")
        n = salida["h3"][ps[0]]["n"]
        ax.set_title(f"H3: MAPPO vs IPPO en los 206 semáforos de Providencia (n = {n})", loc="left")
        ax.set_ylim(0, ax.get_ylim()[1] * 1.08)
        ax.legend(frameon=False, fontsize=9, loc="upper left")
        fig.tight_layout()
        guardar(fig, os.path.join(figs, "h3_providencia.png"))

    # ------------------------------------------------------------- figura: robustez
    if salida["robustez"]:
        cs = [c for c in orden if c in salida["robustez"]]
        fig, ax = plt.subplots(figsize=(9, 4.4))
        estilo(ax)
        estados = [("base", "Base", 0.35), ("cierre", "Cierre de pista en Av. Providencia", 0.7),
                   ("alza", "Alza súbita del 30 %", 1.0)]
        ancho = 0.8 / len(estados)
        for k, (clave, etiqueta, alfa) in enumerate(estados):
            xs, ys, er = [], [], []
            for j, c in enumerate(cs):
                d = salida["robustez"][c].get(clave)
                if d:
                    xs.append(j - 0.4 + ancho * (k + 0.5))
                    ys.append(d["delay_all_mean"])
                    er.append(d.get("delay_all_mean_ic95", 0))
            ax.bar(xs, ys, width=ancho, color=[color[c] for c in cs][:len(xs)], alpha=alfa, edgecolor=FONDO,
                   linewidth=1.2, zorder=2, label=etiqueta)
            ax.errorbar(xs, ys, yerr=er, fmt="none", ecolor=TINTA_2, elinewidth=0.8, capsize=1.5, zorder=3)
        ax.set_xticks(range(len(cs)))
        ax.set_xticklabels([nombre(c) for c in cs], color=TINTA, fontsize=8.5)
        ax.set_ylabel("Demora media (s por vehículo)")
        ax.set_title("Robustez en punta tarde: base, cierre de pista y alza de demanda (5 réplicas)", loc="left")
        leg = ax.legend(frameon=False, fontsize=9, loc="upper left", bbox_to_anchor=(0, -0.1), ncol=3)
        for h in leg.legend_handles:
            h.set_color(TINTA_2)
        fig.tight_layout()
        guardar(fig, os.path.join(figs, "robustez.png"))

    # ------------------------------------------------------------- figura: curvas de aprendizaje
    curvas = sorted(glob.glob(os.path.join("models", esc, "ppo_*_log", "progress.csv")))
    # solo los modelos del área completa (los de Providencia son de H3)
    curvas = [c for c in curvas if not any(x in os.path.basename(os.path.dirname(c)) for x in ("smoke", "providencia"))]
    if curvas:
        fig, ax = plt.subplots(figsize=(8, 4.2))
        estilo(ax)
        for ruta in curvas:
            xs, ys = [], []
            with open(ruta, encoding="utf-8") as f:
                for fila in csv.DictReader(f):
                    if fila.get("rollout/ep_rew_mean") and fila.get("time/total_timesteps"):
                        xs.append(float(fila["time/total_timesteps"]) / 1e6)
                        ys.append(float(fila["rollout/ep_rew_mean"]))
            sem = os.path.basename(os.path.dirname(ruta)).replace("_log", "")[-2:]
            c = f"ippo_mixto_{sem}"
            ax.plot(xs, ys, linewidth=1.8, color=COLOR.get(c, TINTA_2), label=nombre(c))
        ax.set_xlabel("Muestras de entrenamiento (millones; una por semáforo y decisión)")
        ax.set_ylabel("Recompensa media por episodio")
        ax.set_title("Entrenamiento de IPPO (recompensa: variación de la espera)", loc="left")
        ax.legend(frameon=False, fontsize=9, loc="lower right")
        fig.tight_layout(rect=(0, 0.07, 1, 1))
        fig.text(0.01, 0.015, "Los episodios alternan valle y punta tarde: la curva oscila por la demanda del episodio "
                 "y no sirve por sí sola para juzgar convergencia.", fontsize=8, color=TINTA_2)
        guardar(fig, os.path.join(figs, "aprendizaje.png"))

    # la figura de la versión 1 se reemplaza por mejora_vs_webster.png
    viejo = os.path.join(figs, "mejora_vs_fijo.png")
    print("\n".join(md))
    print(f"\nOK  tablas -> results/{esc}_resumen.md · figuras -> {figs}"
          + (f"\n(queda {viejo} de la versión 1: ya no se genera)" if os.path.exists(viejo) else ""))


if __name__ == "__main__":
    main()
