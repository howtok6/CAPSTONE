# Control adaptativo de semáforos mediante aprendizaje por refuerzo multi-agente

Proyecto de título — Ingeniería en Informática, DUOC UC
Gabriel Ignacio Cárdenas Valdés · Entrega: diciembre de 2026

## Qué es

Una plataforma para **comparar formas de controlar los semáforos de Santiago** en una
simulación de tráfico (SUMO): planes de **tiempo fijo**, métodos clásicos (**Webster**,
**voraz**, **Max-Pressure**) y **agentes que aprenden** con aprendizaje por refuerzo
multi-agente (**IPPO**, una red compartida por todos los semáforos).

Los resultados se llevan a una app móvil, **«Vía»**: el usuario marca un recorrido y la app
le muestra las rutas más rápidas según la hora y los semáforos que va a cruzar.

**Escenario principal (desde el 17-nov-2026):** las comunas completas de **Las Condes y
Providencia**, con 603 semáforos ubicados con el inventario oficial de la UOCT y demanda de
la Encuesta Origen-Destino 2012. El eje Alameda → Providencia → Apoquindo quedó como estudio
piloto.

## Cómo se conectan las partes

```mermaid
flowchart LR
    subgraph FUENTES["Datos de entrada"]
        OSM["OpenStreetMap<br/>calles"]
        UOCT["Inventario UOCT 2023<br/>ubicación de semáforos"]
        EOD["EOD 2012 (SECTRA)<br/>viajes en auto"]
        TERRENO["Mediciones de terreno<br/>fases y tiempos"]
    end

    subgraph TESIS["simulacion/experimentos/ · investigación"]
        RED["Red SUMO<br/>scenarios/"]
        DEMANDA["Demanda por perfil<br/>valle · punta mañana · punta tarde"]
        CTRL["Controladores clásicos<br/>tiempo fijo · Webster · voraz · Max-Pressure"]
        IPPO["Agente IPPO<br/>train_rl.py"]
        EVAL["Evaluación pareada<br/>mismo protocolo para todos"]
        RES["results/<br/>tablas, gráficos, videos"]
        RED --> DEMANDA --> CTRL --> EVAL
        DEMANDA --> IPPO --> EVAL --> RES
    end

    subgraph SERVICIOS["Servicios de la app"]
        SIM["simulacion/servicio/<br/>Python + SUMO · :8000<br/>semáforos y tráfico en vivo"]
        BACK["backend/via-api/<br/>Go · API /v1 · :8080"]
        EXT["OSRM y Nominatim<br/>rutas y lugares"]
    end

    APP["App «Vía»<br/>Flutter · frontend/"]
    DOCS["docs/<br/>entregables, escenario,<br/>decisiones, integración"]

    OSM --> RED
    UOCT --> RED
    EOD --> DEMANDA
    TERRENO --> CTRL
    RED -. "red y arnés" .-> SIM
    RES -. "tabla de tiempos<br/>exportar_tiempos_app.py" .-> BACK
    SIM --> BACK
    EXT --> BACK
    BACK -- "HTTP /v1" --> APP
    RES -. "resultados" .-> DOCS
```

## Mapa del repositorio

```
TESIS/
├── frontend/                      App «Vía» (Flutter): móvil y web
├── backend/
│   ├── via-api/                   Backend Go: API /v1 que consume la app (Docker, :8080)
│   └── santiago-traffic-api/      API de tráfico con TomTom (Python, FastAPI): capturas y tablas por comuna
├── simulacion/
│   ├── servicio/                  Simulación en vivo para el backend (Python, FastAPI, SUMO; Docker, :8000)
│   └── experimentos/              Plataforma experimental de la tesis: redes, demanda, controladores, IPPO, resultados
├── scripts/                       Lanzadores de la demo: demo-web.ps1 y demo-remota.ps1
├── docs/                          Documentación vigente (índice en docs/00-INDICE.md)
│   ├── entregables/               Presentación final, informe, anteproyecto y evidencias Capstone fase 1
│   ├── datos/                     Escenario Las Condes + Providencia, validación TomTom y resultados
│   ├── decisiones/                Decisiones vigentes (Dec-POMDP, entorno)
│   ├── integracion-app/           Endpoints, demo y cómo levantarlo en otro PC
│   └── historico/                 Documentos de etapas superadas (eje piloto, WSL2, borradores)
├── docker-compose.yml             Levanta backend y simulación juntos
├── ESTADO_DEL_PROYECTO.md
└── README.md
```

| Sección | Qué es | Qué hace |
|---|---|---|
| [`frontend/`](frontend/README.md) | App «Vía» (Flutter 3.47) | Mapa, búsqueda de destino, rutas alternativas según la simulación, próximo semáforo. Habla solo con el backend |
| [`backend/via-api/`](backend/via-api/README.md) | Backend de la app (Go 1.25, solo biblioteca estándar) | Expone la API `/v1`: lugares, rutas con sus semáforos, próximo semáforo, tráfico y viajes. Recomienda la ruta más rápida según la hora |
| [`backend/santiago-traffic-api/`](backend/santiago-traffic-api/README.md) | API de tráfico con TomTom (Python, FastAPI) | Velocidades y tiempos de TomTom por comuna. Su `.env` (clave de TomTom, fuera de git) lo usan también los scripts de `simulacion/experimentos/scripts/tomtom/` |
| [`simulacion/servicio/`](simulacion/servicio/README.md) | Servicio de simulación (Python, FastAPI, SUMO) | Corre la red en vivo y entrega al backend el color y la cuenta regresiva de cada semáforo y el tráfico por calle. Es el entorno de pruebas; en producción lo reemplazaría una fuente real |
| [`simulacion/experimentos/`](simulacion/experimentos/README.md) | Plataforma experimental de la tesis (Python, SUMO, Stable-Baselines3) | Construye las redes y la demanda, corre los controladores, entrena y evalúa el agente, y produce las tablas y gráficos comparativos |
| `scripts/` | Lanzadores de la demo (PowerShell) | `demo-web.ps1`: compila y sirve la app web. `demo-remota.ps1`: Docker + túnel ngrok para el celular |
| [`docs/`](docs/00-INDICE.md) | Documentación de la tesis | Entregables (presentación final, informe, anteproyecto), arquitectura, escenario y resultados, decisiones vigentes, integración con la app y, aparte, el histórico |
| [`ESTADO_DEL_PROYECTO.md`](ESTADO_DEL_PROYECTO.md) | Informe de estado | Avance por objetivo, resultados y hoja de ruta |

### `simulacion/experimentos/` en detalle

| Carpeta | Contenido |
|---|---|
| `src/tsc/` | La biblioteca. `sumo_env.py` envuelve la simulación; `runner.py` fija el protocolo de medición (calentamiento, muestreo, cierre) igual para todos; `metrics.py` calcula demora, colas y viajes terminados; `controllers/` tiene tiempo fijo, Webster, voraz y Max-Pressure; `rl_env.py` define el entorno multi-agente (observación, acción, recompensa, verde mínimo y máximo); `observations.py`, la observación por fase; `mappo.py`, la variante MAPPO; `demand.py` elige qué demanda usa cada corrida |
| `scripts/` | Los pasos del trabajo, agrupados por etapa (ver tabla siguiente). Se ejecutan desde `simulacion/experimentos/`, p. ej. `python scripts/agente/train_rl.py …` |
| `scenarios/` | Una carpeta por red. **`las_condes_providencia/`**: escenario principal (603 semáforos, 82,8 km²). `eje_comunal/`: eje piloto. `apoquindo/`, `alameda_providencia/`, `providencia/`: corredores anteriores. `grid4x4/`: grilla sintética para pruebas |
| `data/` | `uoct/`: inventario de semáforos de la UOCT (GeoJSON y CSV). `terreno/`: mediciones propias en cruces. `tomtom/`: capturas de validación. `waze/`: muestra exploratoria, fuera de alcance |
| `results/` | Resultados de cada tanda en JSON, tablas (`*_resumen.md`), gráficos (`figuras_*/`), colas espacio-tiempo (`visual/`) y videos comparativos (`video/`) |
| `models/` | Modelos IPPO finales del área, con sus metadatos y curvas de aprendizaje |
| `tests/` | Pruebas del pipeline, la demanda, las métricas, el entorno RL y Webster (`make test`) |

| Carpeta de `scripts/` | Archivos | Para qué |
|---|---|---|
| `red/` | `importar_uoct.py`, `build_comunas.py`, `emparejar_uoct.py`, `depurar_red_area.py`, `fix_tls.py`, `puntos_bloqueo.py`, `listar_tls_area.py`, `listar_tls_comuna.py`, `verificar_cobertura_comunas.py`, `build_santiago.py`, `download_axis_osm.py`, `list_axis_tls.py`, `diagnose_net.py`, `medir_costo_red.py`, `build_grid.py` | Leer el inventario UOCT, armar y depurar la red desde OSM, semaforizar lo que falta, elegir qué semáforos controla el agente y revisar la red |
| `demanda/` | `build_demand_area.py`, `build_demand_eod.py`, `build_demand_profiles.py` | Viajes de la EOD por área o por eje, y perfiles sintéticos, con réplicas de entrenamiento y evaluación |
| `controladores/` | `build_webster.py`, `run_baselines.py`, `baselines_paralelo.ps1`, `ajustar_baselines.py`, `elegir_maxpressure.py` | Planes de Webster por perfil, líneas base con semillas pareadas y ajuste de Max-Pressure |
| `agente/` | `train_rl.py`, `eval_rl.py`, `verificar_paridad.py`, `verificar_entorno_paralelo.py`, `medir_actualizacion_ppo.py` | Entrenar IPPO/MAPPO, evaluarlo con el mismo protocolo que las líneas base y verificar que ambos arneses midan igual |
| `tandas/` | `tanda_area.py`, `tanda_eod.py`, `tanda_mappo_prov.py`, `robustez.py`, `robustez.ps1` | Webster → líneas base → entrenamiento → evaluación → comparación, en paralelo; escenarios de robustez (cierre y alza) |
| `analisis/` | `compare.py`, `resumen_area.py`, `resumen_tanda_eod.py`, `resumen_visual.py`, `resumen_validacion.py`, `medir_colas_eje.py`, `record_run.py`, `video_comparativo.py` | Pruebas estadísticas (Wilcoxon, IC 95 %), tablas, gráficos y videos |
| `tomtom/` | `tomtom_muestreo.py`, `captura_tomtom_franja.ps1`, `comparar_tomtom.py`, `resumen_tomtom_franjas.py` | Capturar velocidades de TomTom por franja y validar la simulación contra ellas |
| `terreno/` | `procesar_terreno.py` | Pasar las mediciones de campo a los CSV de `data/terreno/` |
| `app/` | `exportar_tiempos_app.py` | Exportar la tabla de velocidades por calle que usa el backend para estimar tiempos |

**Reorganización del 3-dic-2026.** La app pasó de la rama `dev-benja` a `frontend/`; `backend/` se dividió en
`via-api/` (Go) y `santiago-traffic-api/`; `simulacion/` pasó a `simulacion/servicio/` y `tsc-thesis/` a
`simulacion/experimentos/`; los scripts se agruparon por etapa. Se retiraron los scripts exploratorios de Waze y
*rerouting* (`scripts/exploratorio/`), `src/tsc/gnn_router.py` y los lanzadores de un solo uso (`tanda_v2_*`,
`pausar_tanda.ps1`, `calibrar_valle.ps1`, `rehacer_base_red_corregida.py`, `lanzar_entrenamiento.ps1`,
`maxpressure_ajustado.ps1`). Siguen en el historial de git (commit `748a93d`); los documentos que los citan
describen cómo se obtuvieron los resultados en su momento. La documentación se agrupó en `docs/`: los entregables en `docs/entregables/` y lo que describe etapas superadas en `docs/historico/` (ver su `README.md`).

### Flujo de un experimento (escenario Las Condes + Providencia)

```mermaid
flowchart TD
    A["importar_uoct.py<br/>3 468 cruces UOCT"] --> B["build_comunas.py<br/>red SUMO de las dos comunas"]
    B --> C["listar_tls_area.py<br/>480 semáforos con agente"]
    B --> D["build_demand_area.py<br/>demanda EOD por perfil, escala 0,25"]
    C --> E["tanda_area.py"]
    D --> E
    E --> F["build_webster.py<br/>plan por perfil"]
    E --> G["train_rl.py<br/>IPPO, 2 semillas"]
    F --> H["run_baselines.py<br/>tiempo fijo · Webster · voraz · Max-Pressure"]
    G --> I["eval_rl.py<br/>mismas réplicas y protocolo"]
    H --> J["compare.py y resumen_area.py"]
    I --> J
    J --> K["results/las_condes_providencia_resumen.md<br/>results/figuras_las_condes_providencia/"]
```

### `backend/via-api/` en detalle

| Carpeta | Contenido |
|---|---|
| `cmd/via-backend/` | Punto de entrada del servidor |
| `internal/api/` | Rutas HTTP `/v1`, middleware y formato de respuestas |
| `internal/servicios/` | Lógica de negocio: rutas con sus semáforos y recomendación según la hora, próximo semáforo, viajes GPS o simulados |
| `internal/proveedores/` | Clientes de OSRM, Nominatim y la simulación, más `historico/`, que estima tiempos con la tabla de la simulación |
| `internal/dominio/`, `internal/geo/`, `internal/almacen/`, `internal/config/` | Tipos del dominio, geometría, almacenamiento en memoria y configuración |
| `datos/` | `tiempos_area.json` (por defecto) y `tiempos_eje.json`: velocidad por calle y franja horaria, exportadas desde `simulacion/experimentos/scripts/app/` |
| `pruebas/` | Pruebas de humo de los endpoints (`via.http`, `probar-endpoints.ps1`) |

## Por dónde empezar

1. [`ESTADO_DEL_PROYECTO.md`](ESTADO_DEL_PROYECTO.md): dónde está el proyecto y qué sigue.
2. [`docs/00-INDICE.md`](docs/00-INDICE.md): índice de toda la documentación.
3. [`docs/datos/13-escenario-las-condes-providencia.md`](docs/datos/13-escenario-las-condes-providencia.md): escenario principal, demanda y últimos resultados.
4. [`simulacion/experimentos/README.md`](simulacion/experimentos/README.md): instalar y correr el pipeline.
5. [`docs/arquitectura.md`](docs/arquitectura.md): app, backend y simulación, y cómo levantarlos.

```bash
# Experimentos
cd simulacion/experimentos
pip install -r requirements.txt     # trae SUMO (eclipse-sumo); versiones fijadas
make test

# Servicios de la app
docker compose up --build           # backend en http://localhost:8080
```

Para levantar todo en otro PC (backend, simulación y la app «Vía» en el navegador), ver
[`docs/integracion-app/levantar-en-otro-pc.md`](docs/integracion-app/levantar-en-otro-pc.md).

## Ramas

| Rama | Contenido |
|---|---|
| `master` | Tesis, backend y simulación (versión anterior a la reorganización) |
| `escenario-las-condes-providencia` | Todo el proyecto: app, backend, simulación, escenario Las Condes + Providencia y resultados (pendiente de fusionar a `master`) |
| `dev-benja` | Historia de la app «Vía» y de `santiago-traffic-api` hasta el 3-dic-2026; hoy viven en `frontend/` y `backend/` |
| `main` | Evidencias de la fase 1 del equipo; historia separada |

Fuera de git, porque se regeneran con los scripts: descargas de OSM, archivos de rutas y
réplicas, microdatos de la EOD, checkpoints y logs de entrenamiento.
