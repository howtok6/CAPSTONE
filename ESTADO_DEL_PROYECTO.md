# Estado Actual del Proyecto de Tesis

**Proyecto:** Control adaptativo de semáforos mediante aprendizaje por refuerzo multi-agente  
**Subtítulo:** Evaluación comparativa frente a estrategias clásicas de control en una red a nivel comunal de Santiago de Chile  
**Escenario:** comunas completas de **Las Condes y Providencia**: 594 semáforos en la red depurada, ubicados con el inventario UOCT 2023 (decisión del 17-nov-2026, validada el 18-nov). MAPPO se evalúa solo en Providencia (206 semáforos). El eje Alameda → Providencia → Apoquindo fue el escenario anterior; sus resultados quedan en la sección 6 del registro anterior, al final de este archivo.  
**Autores:** Gabriel Ignacio Cárdenas Valdés y Benjamín Quiroz  
**Programa:** Ingeniería en Informática, DUOC UC  
**Fecha de corte:** 2 de diciembre de 2026. La primera parte (§A a §F) es el estado vigente; desde «Registro anterior» queda, sin cambios, el informe del 22-oct (actualizado el 5-nov), que describe el eje como MVP.  
**Entorno de ejecución:** Windows 11 nativo (Python 3.13 / SUMO 1.27.1 / libsumo / PyTorch 2.8.0); app Flutter 3.47, backend Go 1.25, Docker Desktop.  
**Ramas:** `escenario-las-condes-providencia` (app «Vía», backend, simulación y docs; pendiente de fusión a `master`). Desde el 3-dic-2026 el repositorio se ordena en `frontend/`, `backend/` y `simulacion/` (ver `README.md`); `dev-benja` queda como historia de la app. Repositorio público `github.com/howtok6/CAPSTONE`.

---

## A. Resumen

La parte experimental está **cerrada**: escenario calibrado y validado con velocidades reales de TomTom,
cinco controladores clásicos y aprendidos evaluados con 10 réplicas en valle y punta tarde, MAPPO en
Providencia y dos pruebas de robustez. **Las hipótesis H1 y H3 no se cumplen** (detalle en §C): el mejor IPPO
empata con Webster en demora en punta tarde y queda por encima en valle, aunque reduce colas y timeLoss; MAPPO
no mejora a IPPO.

El **producto «Vía»** funciona de punta a punta: app Flutter (celular y navegador), backend Go y simulación en
vivo del área. Recomienda rutas según la hora con los tiempos de la simulación, muestra el próximo semáforo y
puede exponerse por internet para la demo. Lo que queda es de cierre: decidir cómo reportar H1/H3, figuras
finales, informe, script maestro y fusión a `master` (§F).

| Área | Estado |
|---|---|
| 🟢 Escenario Las Condes + Providencia | Red depurada (594 semáforos), demanda EOD 2012 por área, validada con TomTom en punta tarde, valle y punta mañana |
| 🟢 Controladores y evaluación | Tiempo fijo, Webster, voraz, Max-Pressure ajustado, IPPO (3 semillas) y MAPPO (Providencia, 3 semillas); 10 réplicas, IC 95 % y Wilcoxon pareado |
| 🟢 Robustez | Cierre de la pista central de Av. Providencia y alza súbita del 30 % |
| 🟢 App «Vía» + backend + simulación en vivo | Funcionando en celular y navegador; demo remota por ngrok; guía para levantarlo en otro PC |
| 🟡 Informe final y cierre | Presentación final y borrador de informe en `Presentacion/` y `docs/informe/`; faltan figuras v2, decisión de reporte de H1/H3, script maestro y fusión |
| ⚪ Terreno y transparencia UOCT | Sin mediciones de terreno (`data/terreno/mediciones.csv` vacío); la solicitud a la UOCT quedó en pausa (18-nov) |

## B. Objetivos específicos

| N.º | Objetivo | Estado | Dónde está |
|:---:|:---|:---:|:---|
| **OE1** | Escenario microscópico calibrado (≥ 8 intersecciones) | 🟢 | Red de Las Condes + Providencia con semáforos UOCT (`docs/datos/13`), depurada y validada con TomTom: en punta tarde sesgo +0,6 km/h, MAE 8,7 km/h, índice de congestión 0,69 vs 0,71 (`docs/datos/14`, §3–§6). Demanda EOD a escala 0,18 y speedFactor 0,7. Punta mañana: se usan los resultados de la tarde, respaldado con la captura del 1-dic (`docs/datos/14`, §9). Sin terreno ni datos UOCT de tiempos |
| **OE2** | Controladores de referencia | 🟢 | Tiempo fijo, Webster coordinado, voraz y Max-Pressure ajustado (`src/tsc/controllers/`, `scripts/controladores/ajustar_baselines.py`) |
| **OE3** | Formulación Dec-POMDP | 🟢 | Implementada en `src/tsc/rl_env.py`; especificación formal en `docs/decisiones/15-especificacion-dec-pomdp.md` |
| **OE4** | Dos configuraciones MARL (independiente y CTDE) | 🟢 | IPPO v2 en el área (3 semillas) y MAPPO con crítico centralizado en Providencia (3 semillas). Variantes de recompensa: no se hicieron (§F) |
| **OE5** | Evaluación comparativa con réplicas y prueba estadística | 🟢 | 10 réplicas por controlador en valle y punta tarde, misma red y mismas réplicas; IC 95 % y Wilcoxon pareado (`docs/datos/14`, §7) |
| **OE6** | Robustez ante perturbaciones | 🟢 | Cierre de pista y alza del 30 %, 5 réplicas pareadas (`docs/datos/14`, §7) |
| **OE7** | Informe, repositorio reproducible y defensa | 🟡 | Presentación final (`Presentacion/`), borradores del informe (`docs/informe/`), guías en `docs/`. Faltan informe final, script maestro y fusión a `master` |

## C. Hipótesis (valle y punta tarde, 10 réplicas, red actual)

Métrica primaria `delay_all` (s por vehículo, incluye a los que siguen en la red o esperan entrar). Media ± IC 95 %;
p = Wilcoxon pareado por réplica. Tablas completas en `docs/datos/14-depuracion-y-validacion-tomtom.md`, §7.

| Controlador | Valle | vs Webster | Punta tarde | vs Webster |
|---|---:|---:|---:|---:|
| Tiempo fijo | 335 ± 15 | +64,3 % | 631 ± 17 | +14,7 % |
| **Webster** | **204 ± 13** | — | **550 ± 17** | — |
| Voraz | 254 ± 11 | +24,5 % | 598 ± 21 | +8,8 % |
| Max-Pressure ajustado | 223 ± 12 | +9,5 % | 599 ± 19 | +8,9 % |
| IPPO s0 | 241 ± 13 | +18,4 % | 572 ± 25 | +3,9 % (p 0,19) |
| IPPO s1 | 268 ± 19 | +31,7 % | 574 ± 16 | +4,3 % |
| IPPO s2 | 249 ± 14 | +22,0 % | 553 ± 18 | +0,5 % (p 0,85) |

* **H1 (MARL reduce la demora ≥ 10 % frente a Webster en punta, p < 0,05): no se cumple.** El mejor IPPO (s2)
  empata con Webster en punta tarde y en valle todos los IPPO quedan 18–32 % arriba. IPPO sí gana en cola media
  (−26 % en punta tarde con s2) y en timeLoss (−16 %), pero termina menos viajes que Webster.
* **H2 (la ventaja sobre Max-Pressure es menor que sobre tiempo fijo y se concentra cerca de la saturación): sin
  contraste formal.** Lectura directa de la tabla, sin prueba pareada: IPPO s2 queda −12,4 % frente a tiempo fijo
  y −7,7 % frente a Max-Pressure en punta tarde, y en valle −25,7 % frente a fijo pero +11,7 % frente a
  Max-Pressure. La ventaja sobre Max-Pressure solo aparece en el perfil más cargado, lo que va en la dirección de
  H2. No hay régimen sobresaturado validado para confirmarlo (la punta mañana propia no es creíble, §9 del doc 14).
* **H3 (MAPPO supera a IPPO): no se cumple.** Controlando los 206 semáforos de Providencia (resto en tiempo
  fijo; 3 semillas × 10 réplicas, n = 30): MAPPO vs IPPO +8,6 % en valle (p < 0,001) y +0,3 % en punta tarde
  (p 0,79). El crítico centralizado no mejora y aumenta la variación entre semillas.
* **Robustez:** con el cierre de la pista central de Av. Providencia todos pierden entre 2 y 6 % (el voraz, el
  más robusto, +1,9 %); con el alza súbita del 30 % todos suben 16–18 % en demora total. Ninguna perturbación
  cambia el orden; IPPO s2 y Webster siguen empatados.

## D. Producto «Vía»: app, backend y simulación

| Pieza | Rama y carpeta | Qué hace |
|---|---|---|
| Simulación en vivo | `escenario-las-condes-providencia`, `simulacion/servicio/` | SUMO del área con Webster coordinado a velocidad real; semáforos, tráfico por calle y viajes simulados A → B; ajustes de velocidad (1x/3x/5x) y horario |
| Backend Go | misma rama, `backend/via-api/` | API `/v1` para la app: rutas (OSRM) con desvíos y ranking según la simulación por hora, tráfico por tramos, «salir a / llegar a», búsqueda de lugares (Nominatim), viajes GPS y simulados. Contrato en `docs/integracion-app/endpoints.md` |
| App «Vía» (Flutter) | misma rama, `frontend/` | Mapa 3D low poly, lupa «¿A dónde vas?» con destinos recientes compartidos con «Proponer ruta», hasta 3 rutas por los minutos simulados y km con tráfico, próximo semáforo, capas, tema claro/oscuro, recorridos de demostración. En celular y en navegador (vista web desde 900 px) |

Estado reciente (30-nov a 2-dic): rutas alternativas que evitan el tráfico al tocar el mapa, hora de salida
estilo Google Maps, lupa y capas, Configuración, ícono nuevo, vista web, historial común de destinos y rehacer una
ruta sin acumularla. Ver `frontend/README.md` (historial de cambios).

## E. Cómo levantarlo y probarlo

* **Todo en un PC nuevo:** [`docs/integracion-app/levantar-en-otro-pc.md`](docs/integracion-app/levantar-en-otro-pc.md)
  (clonar las dos ramas, `docker compose up -d --build`, `scripts/demo-web.ps1`; alternativa sin Docker en tres
  terminales; red local, APK y demo por internet).
* **App web:** `powershell -ExecutionPolicy Bypass -File .\scripts\demo-web.ps1` → http://localhost:8090.
* **Demo remota (celular por internet):** `.\scripts\demo-remota.ps1` con el dominio de ngrok en `.ngrok-dominio`
  (archivo local, fuera de git).
* **Experimentos:** `simulacion/experimentos/README.md` y `docs/datos/13` §6 («Reproducir»).

Pruebas automatizadas (2-dic-2026, todas pasan): `tsc-thesis` 36 (pytest), `simulacion` 8 (pytest), `backend`
7 paquetes (`go test ./...`) y la app 62 (`flutter test`, más `flutter analyze` sin problemas).

## F. Pendiente para el cierre

1. **Decidir cómo reportar H1/H3**: reportar el empate en demora tal cual, con las ganancias en cola y timeLoss, o
   probar una recompensa de cola o presión si hay tiempo (las variantes de recompensa de OE4 no se hicieron).
2. **Figuras v2** del área (`scripts/analisis/resumen_area.py`) e **informe final**.
3. **Reproducibilidad**: script maestro, `requirements.txt` completo (hoy `torch` y `ray[rllib]` van comentados como
   instalación aparte) y entorno virtual.
4. **Fusionar** `escenario-las-condes-providencia` a `master` (master solo tiene, desde el 17-nov, dos cambios al
   encabezado de este archivo, ya incorporados).
5. Validar con el profesor guía cómo quedan H1/H3 y el recorte de MAPPO a Providencia.
6. Opcional: calibrar la demanda propia de la mañana (escala ~0,13) y revisar a mano los 21 cruces UOCT sin nodo en
   la red (`docs/datos/14`, §8); borrar `simulacion\experimentos\.venv` (CUDA, ~4–5 GB), que no se usa.

---

# Registro anterior (corte del 22-oct-2026, actualizado el 5-nov)

> Lo que sigue es el informe de estado anterior, sin cambios salvo el nivel de los títulos. Describe el eje
> Alameda → Providencia → Apoquindo como MVP y la demanda sintética; las referencias «§6.6» y similares apuntan a
> las secciones numeradas de este registro.

> **Nota de revisión (22-oct-2026).** Esta versión corrige afirmaciones del informe del 14-oct que el código y los
> archivos de resultados no respaldaban: la demanda se describía como «calibrada» (son perfiles sintéticos), H1 y H2
> se daban por validadas (no se han contrastado sobre el corredor real), el enrutamiento GNN se presentaba como
> operativo (no está entrenado) y el escenario figuraba con 37 semáforos (tiene 36). El avance global se reestima
> de ~75 % a ~45 %. Cada corrección se verificó contra el repositorio el 22-oct.

### 1. Resumen Ejecutivo y Nivel de Madurez

El proyecto cierra el **mes 2 de 6** del cronograma del anteproyecto (inicio 23-ago-2026) con un avance global estimado
del **~45 %**. Va al día respecto del anteproyecto, con deuda en calibración de demanda y adelanto parcial en el
entorno de aprendizaje.

La infraestructura está sólida: **13/13 pruebas automatizadas pasan** (verificado el 22-oct), la red real del eje
**Alameda-Providencia** (520 arcos, 36 semáforos) está depurada y los tres controladores clásicos funcionan con un arnés
de medición único. La brecha principal pasó del aprendizaje a la demanda: **desde el 5-nov hay una política entrenada en
el eje**, pero sobre demanda sintética sin validar (§6.6). 34/34 pruebas pasan (5-nov).

#### Semáforo de Estado del Proyecto
* 🟢 **Pipeline de simulación, métricas y controladores clásicos:** completado y verificado (13/13 pytest).
* 🟢 **Red vial real (`scenarios/alameda_providencia`):** depurada; `diagnose_net.py` la declara APTA (sin semáforos de fase única ni arcos críticos).
* 🟡 **Demanda:** 4 perfiles **sintéticos direccionados** generados (valle, punta mañana, punta tarde, sobresaturado). **No calibrados** contra datos observados.
* 🟡 **Infraestructura RL (PettingZoo / SB3 / IPPO):** primer IPPO entrenado en la red del eje (5-nov, punta tarde, demanda sintética; ver §6.6). Falta repetirlo con demanda validada y en los demás perfiles.
* ⚪ **MAPPO (Ray RLlib / CTDE) y pruebas de robustez:** no iniciados.

#### Trabajo exploratorio fuera del alcance del anteproyecto
Se desarrollaron componentes que no forman parte de los objetivos y que **no deben reportarse como avance**:
1. **Telemetría Waze** (`WazeRouteCalculator`, cliente no oficial): una sola muestra, 16-sep-2026 18:47, en 12 ejes. Útil como referencia exploratoria; no es fuente citable de calibración.
2. **Desvíos dinámicos (*rerouting*)** en `runner.py`: apagados por defecto. Si se activan, cada controlador enfrenta una demanda distinta y se rompe el diseño comparativo.
3. **`GNNRouter`** (`torch_geometric`): lee densidad, colas y velocidades vía TraCI, pero **no tiene entrenamiento** (sin optimizador ni carga de pesos), por lo que opera con pesos aleatorios.

El enrutamiento dinámico queda fuera del alcance según la sección 6.2 del anteproyecto. Se propone moverlo a trabajo futuro.
Desde el 22-oct, Waze se usa solo como referencia de tiempo de viaje consultada a mano (`docs/decisiones/08-decision-tiempos-semaforicos.md`).

#### Fuente de los tiempos semafóricos (decisión del 22-oct)
Ubicación de semáforos desde OpenStreetMap. Tiempos estimados con Webster, anclados en una muestra de terreno de
13 cruces × 3 franjas (`docs/datos/09-protocolo-terreno.md`, datos en `simulacion/experimentos/data/terreno/`) y calibrados por tiempo de
viaje por tramo. No se compran programaciones a la UOCT por ahora.

---

### 2. Matriz de Cumplimiento de Objetivos Específicos

| N.º | Objetivo Específico | Producto Verificable | Estado | Avance | Detalle / Situación actual |
|:---:|:---|:---|:---:|:---:|:---|
| **OE1** | Construir y calibrar escenario microscópico de Santiago ($\ge 8$ intersecciones) en SUMO con datos públicos. | Red `.net.xml`, matriz de demanda y rutas `.rou.xml` versionadas con reporte de calibración. | 🟡 En progreso | 60 % | Red `scenarios/alameda_providencia` (36 semáforos) depurada y APTA. Perfiles de demanda generados con `randomTrips.py` y pesos heurísticos; **falta calibrar o validar contra datos observados** y emitir el reporte de calibración. |
| **OE2** | Implementar tres controladores de referencia: Tiempo Fijo, Webster y Max-Pressure. | Módulos ejecutables con pruebas unitarias sobre conmutación de fases. | 🟢 Completado | 100 % | `FixedTimeController`, `WebsterController` (plan para los 36 semáforos de Alameda-Providencia), `MaxPressureController` y `GreedyController` en `src/tsc/controllers/`, con pruebas. |
| **OE3** | Formular control como Dec-POMDP (observación, acción, recompensa por intersección). | Especificación formal documentada e implementada en PettingZoo. | 🟢 Casi completo | 85 % | Implementado en `src/tsc/rl_env.py` (sumo-rl + SuperSuit, parameter sharing, recompensas `wait`, `queue`, `pressure`, `speed`). Falta la especificación formal escrita para el informe. |
| **OE4** | Entrenar y ajustar al menos dos configuraciones de agentes MARL (independiente y CTDE). | Políticas entrenadas, curvas de aprendizaje y registro de hiperparámetros. | 🟡 En progreso | 45 % | IPPO entrenado en el eje (64 semáforos, punta tarde, 2 millones de muestras, 2 semillas con observación por fase; §6.6). Falta demanda validada, los demás perfiles y las variantes de recompensa; MAPPO no iniciado. |
| **OE5** | Evaluar comparativamente todos los controladores con réplicas independientes y test estadístico. | Protocolo experimental, tablas de resultados con IC 95 % y Wilcoxon pareado. | 🟡 En progreso | 55 % | Batería de 4 perfiles × 10 réplicas en el eje con baselines ajustados e IPPO (§6.6), sobre demanda sintética. Falta repetirla con demanda validada y, si alcanza, con más réplicas. |
| **OE6** | Analizar la robustez de la política aprendida ante perturbaciones no vistas en entrenamiento. | Batería de escenarios de perturbación y análisis de degradación. | 🔴 Inicial | 5 % | Ya hay política aprendida (§6.6); falta correr las perturbaciones. El perfil `sobresaturado` existe pero hoy no estresa la red (ver §6.5). |
| **OE7** | Documentar hallazgos, limitaciones y condiciones de ventaja del enfoque aprendido. | Informe final de tesis, repositorio reproducible y presentación de defensa. | 🟡 En progreso | 25 % | Anteproyecto entregado (DOCX y PDF), guías técnicas `docs/00` a `06`. Informe final no iniciado. |

*Los porcentajes son una estimación de juicio a partir de lo que existe en el repositorio, no una medición.*

---

### 3. Estado de Contraste de Hipótesis

Ninguna hipótesis está contrastada todavía. Todas se formulan sobre el corredor real; la única evidencia disponible
proviene de la grilla sintética.

* **H1:** *«Un controlador MARL reduce la demora media en $\ge 10\,\%$ respecto de tiempo fijo optimizado con Webster en hora punta ($p < 0.05$).»*  
  * **Actualización del 5-nov: señal favorable en el eje, aún sin contrastar.** Con demanda sintética de punta tarde, IPPO queda en 86–87 s de demora frente a 186,6 s de Webster ajustado, −54 % (§6.6). No contrasta H1 porque la demanda no está validada.
  * **Estado anterior (grilla):** En la grilla 4×4 (demanda sintética baja, 8 semillas), PPO entrenado 8 000 pasos obtuvo 31,58 s frente a 36,57 s de Webster (−13,6 %). Falta repetirlo en el corredor real, en hora punta y con una política entrenada en serio.
* **H2:** *«La ventaja de MARL sobre Max-Pressure es menor que sobre tiempo fijo y se concentra cerca de la saturación.»*  
  * **Actualización del 5-nov: señal favorable en el eje, aún sin contrastar.** Frente a Max-Pressure ajustado, IPPO pasa de +3 % en valle a entre −55 % y −58 % en sobresaturado, y su ventaja es menor que sobre tiempo fijo (§6.6). Falta demanda validada.
  * **Estado anterior (grilla):** En la grilla, la ventaja de PPO sobre Max-Pressure (−4,4 %) fue menor que sobre tiempo fijo (−33,6 %), lo que es coherente con la primera mitad de H2. La segunda mitad (concentración cerca de la saturación) no se ha medido: solo se probó demanda baja.
* **H3:** *«Esquemas CTDE (MAPPO) superan al aprendizaje independiente (IPPO) a costa de mayor costo computacional.»*  
  * **Estado: no evaluada.** Requiere MAPPO.

**Sobre la significancia.** El valor p = 0,0078 que aparece en la grilla es el mínimo posible de la prueba de Wilcoxon
bilateral con 8 semillas (2/256): se obtiene con cualquier diferencia consistente, sea grande o pequeña. Conforme al
anteproyecto, los resultados deben reportarse con tamaño de efecto e intervalo de confianza, no solo con el valor p.

---

### 4. Auditoría Técnica del Código y Repositorio

#### 4.1 Estructura del Software
Reorganizada el 29-oct-2026 por categoría e importancia. *(Rutas actualizadas el 3-dic-2026; la estructura vigente está en `README.md`.)*
```
C:\Users\Gabriel\Desktop\TESIS\
├── README.md                             # Portada y mapa del repositorio
├── ESTADO_DEL_PROYECTO.md                # Este informe
├── docs/
│   ├── 00-INDICE.md                      # Índice de la documentación
│   ├── anteproyecto/                     # 01 (texto plano) + DOCX/PDF entregados
│   ├── informe/                          # Borrador del informe final (1.4)
│   ├── decisiones/                       # 02, 07, 08, 10, 11 — decisiones registradas
│   ├── entorno/                          # 03, 04, 05 — montaje, stack y visualización
│   ├── datos/                            # 06, 09 — fuentes de datos y protocolo de terreno
│   └── uml/                              # Actores y casos de uso (PlantUML + SVG/PNG)
├── capstone/                             # Evidencias del ramo (APT122), fuera de la tesis
│   ├── fase1/                            # Autoevaluaciones y diario de reflexión
│   └── generadores/                      # Scripts que rellenan esas plantillas
└── simulacion/experimentos/                           # Código y experimentos
    ├── data/terreno/                     # Mediciones de terreno (CSV)
    ├── data/waze/                        # Muestra Waze (exploratoria, no citable)
    ├── models/                           # Políticas guardadas (no versionado en git)
    ├── results/                          # Salidas JSON de baselines
    ├── scenarios/                        # Escenarios SUMO
    │   ├── eje_comunal/                  # Red del MVP: Matucana → Apoquindo, 64 semáforos en el eje
    │   ├── alameda_providencia/          # Tramo poniente (36 semáforos), perfiles de demanda
    │   ├── apoquindo/                    # Tramo oriente
    │   ├── providencia/                  # Red desaconsejada (cuadras cortas)
    │   └── grid4x4/                      # Red sintética de verificación
    ├── scripts/                          # Pipeline: construir, diagnosticar, simular, entrenar, comparar
    │   └── exploratorio/                 # Waze, rerouting y descarga Overpass (fuera de alcance)
    ├── src/tsc/                          # Librería central (controladores, arnés, entorno RL)
    └── tests/                            # Pruebas automatizadas (pytest)
```

#### 4.2 Resultados de Pruebas Automatizadas
Ejecución en PowerShell el 22-oct-2026 (`python -m pytest -q` desde `simulacion/experimentos/`):
```
13 passed, 2 warnings in 41.93s
```
Incluye las 12 pruebas de `tests/` (`test_pipeline.py` y `test_demand_and_network.py`) más `scripts/exploratorio/test_waze_obs.py`,
que pytest recoge desde la raíz. Pruebas relevantes:
* `test_alameda_providencia_net_exists`: red real presente y legible.
* `test_demand_profiles_exist`: los 4 archivos de perfil existen y superan 100 KB.
* `test_fixed_controller_runs_on_valle_profile`: tiempo fijo simula sobre la red real con el perfil valle.
* `test_maxpressure_beats_fixed_time`: Max-Pressure supera a tiempo fijo.
* `test_webster_cycle_grows_with_demand`: el ciclo de Webster crece con el grado de saturación.
* `test_min_green_is_respected`: el verde mínimo se respeta como restricción dura.

#### 4.3 Estado del control de versiones
* 29-oct-2026: repositorio reorganizado por categoría (documentos, evidencias del ramo, datos y scripts exploratorios) y modelo de casos de uso agregado en `docs/uml/`; 27 pruebas pasan tras el cambio.
* Repositorio remoto: `github.com/howtok6/CAPSTONE`, rama `master` (las ramas `main` y `dev-benja` contienen las evidencias de Fase 1 y el mockup de la app, con historia separada).
* Trabajo del 14-oct respaldado el 22-oct en los commits `eb7aa17` (código, escenario y resultados) y `7c80729` (documentación).
* `models/` sigue excluido de git; los JSON de `results/` se agregaron forzados y los nuevos resultados deben agregarse igual o ajustarse el `.gitignore`.
* `requirements.txt` no incluye `torch`, `torch_geometric` ni `WazeRouteCalculator`, que el código importa. Los pines se verificaron en Python 3.11/3.12; hoy se ejecuta en 3.13 sin entorno virtual.

---

### 5. Diagnóstico de las Redes de Simulación

Mediante `scripts/red/diagnose_net.py` se auditó la topología y viabilidad de cada escenario:

| Escenario | Arcos | Semáforos | Semáforos de fase única (< 2 fases verdes) | Arcos críticos (< 25 m entre semáforos distintos) | Veredicto |
|---|:---:|:---:|:---:|:---:|:---|
| **`grid4x4`** | 48 | 12 | 0 | 0 | 🟢 **APTA** (verificación unitaria). |
| **`alameda_providencia`** | 520 | 36 | 0 (fase de viraje corregida) | 0 (arcos internos de semáforos agrupados) | 🟢 **APTA** — tramo poniente del eje del MVP. |
| **`apoquindo`** | 749 | 42 | 1 (`GS_252964499`) | 2 (arcos de 22,3 m) | 🟡 **Requiere netedit** — tramo oriente del eje del MVP. |
| **`providencia`** | 788 | 72 | 5 | 3 | 🔴 **Desaconsejada** (alta densidad y acoplamiento); única red que cubre el tramo central. |

*Semáforos contados el 22-oct como elementos `tlLogic` en cada `net.net.xml`; las cifras previas de 43 y 75 provenían de diagnósticos anteriores.*

**Advertencia sobre teletransportes.** `sumo_env.py` y `diagnose_net.py` ejecutan SUMO con `--time-to-teleport -1`:
el teletransporte está desactivado por diseño para que los bloqueos se vean, así que «0 teletransportes» se cumple
siempre y no prueba que la red esté sana. Los indicadores útiles son los vehículos detenidos al final de la corrida y la
**cola de inserción** (vehículos cargados que no logran entrar a la red).

**Decisión de escenario (22-oct-2026), registrada en `docs/decisiones/07-decision-escenario.md`.** El proyecto pasa a nivel
comunal y el MVP se centra en el eje Apoquindo → Providencia → Alameda. Ninguna red existente cubre el eje completo:
**`alameda_providencia` no incluye la Alameda** (su extremo poniente está en Plaza Baquedano), llega por el oriente
hasta −70,611, y `apoquindo` empieza en −70,598, por lo que faltan ~1,2 km de Av. Providencia (entre Pedro de Valdivia y
Tobalaba, aprox.). Los límites del MVP son los comunales: la Alameda desde Matucana (límite con Estación Central) hasta
Baquedano, toda Av. Providencia y toda Av. Apoquindo hasta Camino El Alba. Quedan abiertos tres puntos: cómo construir la red del eje
completo, cuántos semáforos controla el agente y la validación con el profesor guía, porque el anteproyecto contempla un
corredor de 8–12 intersecciones. `diagnose_net.py` se modificó para no marcar los arcos cortos dentro de un mismo semáforo
agrupado (*joined TLS*); el criterio debe explicarse en la metodología.

---

### 6. Resultados Cuantitativos Registrados

Todos los resultados de esta sección son **pruebas de sanidad del arnés**, no resultados de tesis: usan demanda
sintética, pocas semillas y, en el caso del agente, un entrenamiento de apenas 8 000 pasos.

#### 6.1 Benchmark Sintético Grilla 4×4 (8 semillas pareadas, 1 hora simulada)

| Controlador | Demora Media (s) | vs. Fixed | Espera Media (s) | Cola Media (veh) | Throughput (veh/h) |
|:---|:---:|:---:|:---:|:---:|:---:|
| **`fixed`** | $47.57 \pm 0.12$ | — | $27.10 \pm 0.11$ | $22.57 \pm 0.11$ | $2899.1 \pm 1.7$ |
| **`greedy`** | $38.28 \pm 0.36$ | $-19.5\,\%$ | $17.79 \pm 0.23$ | $16.94 \pm 0.23$ | $2904.1 \pm 1.7$ |
| **`webster`** | $36.57 \pm 0.17$ | $-23.1\,\%$ | $17.19 \pm 0.13$ | $14.23 \pm 0.11$ | $2904.4 \pm 1.8$ |
| **`maxpressure`** | $33.05 \pm 0.20$ | $-30.5\,\%$ | $15.56 \pm 0.14$ | $14.65 \pm 0.16$ | $2907.9 \pm 1.6$ |
| **`ppo_8k`** | $31.58 \pm 0.05$ | $-33.6\,\%$ | $13.12 \pm 0.04$ | $9.51 \pm 0.05$ | $2912.5 \pm 1.4$ |

Todas las diferencias contra `fixed` dan p = 0,0078 (Wilcoxon pareado), que es el mínimo posible con 8 semillas.
PPO reduce más de 50 % la espera y la cola porque su recompensa *es* la variación de la espera (`diff-waiting-time`):
al comparar hay que declarar qué optimiza cada controlador.

#### 6.2 Baselines en Escenario Real Apoquindo (3 semillas, demanda sintética)

| Controlador | Demora Media (s) | vs. Fixed | Espera Media (s) | Cola Media (veh) | Throughput (veh/h) |
|:---|:---:|:---:|:---:|:---:|:---:|
| **`fixed`** | $130.94 \pm 0.85$ | — | $78.86 \pm 0.74$ | $103.55 \pm 0.18$ | $4725.7 \pm 3.5$ |
| **`webster`** | $97.09 \pm 2.96$ | $-25.9\,\%$ | $46.72 \pm 2.60$ | $50.16 \pm 0.81$ | $4704.3 \pm 7.5$ |
| **`greedy`** | $95.81 \pm 1.60$ | $-26.8\,\%$ | $42.84 \pm 1.19$ | $49.09 \pm 1.53$ | $4705.7 \pm 39.3$ |
| **`maxpressure`** | **$84.33 \pm 0.91$** | **$-35.6\,\%$** | **$35.28 \pm 0.50$** | **$35.88 \pm 1.05$** | **$4765.0 \pm 16.4$** |

#### 6.3 Muestra Exploratoria de Congestión en Santiago (Waze)
`scripts/exploratorio/analyze_santiago_congestion.py` tomó **una sola muestra** el 16-sep-2026 a las 18:47 mediante
`WazeRouteCalculator` (cliente no oficial). Sirve como referencia de orden de magnitud, no como dato de calibración ni
fuente citable:
* **Alameda (Este-Oeste):** 11,11 km/h; 30,7 min para 5,68 km → índice de congestión 4,50.
* **Providencia (Este-Oeste):** 12,91 km/h → índice 3,87.
* **Alameda (Oeste-Este):** 15,76 km/h → índice 3,17.
* **Apoquindo:** 19,55–21,90 km/h → índice 2,28–2,56.

Para validar el escenario se recomiendan fuentes repetibles: tiempos típicos de Google por franja horaria y GPS de
buses de DTPM (ver `docs/datos/06-fuentes-de-datos.md`).

#### 6.4 Prueba de Humo en Alameda-Providencia (perfil valle, 2 semillas)
Corrida multi-controlador sobre el corredor Alameda-Providencia (36 semáforos, 520 arcos) con el perfil sintético
`valle`. Archivo: `results/alameda_providencia_valle_baselines.json`.

| Controlador | Demora Media (s) | vs. Fixed | Espera Media (s) | Cola Media (veh) | Throughput (veh/h) |
|:---|:---:|:---:|:---:|:---:|:---:|
| **`fixed`** | $73.85 \pm 2.71$ | — | $45.42 \pm 2.12$ | $29.82 \pm 0.54$ | $1116.0 \pm 0.0$ |
| **`webster`** | $54.97 \pm 1.12$ | $-25.6\,\%$ | $25.01 \pm 0.49$ | $15.98 \pm 0.85$ | $1200.0 \pm 35.3$ |
| **`greedy`** | $47.51 \pm 2.41$ | $-35.7\,\%$ | $17.96 \pm 1.55$ | $14.48 \pm 0.57$ | $1227.0 \pm 29.4$ |
| **`maxpressure`** | **$41.71 \pm 0.18$** | **$-43.5\,\%$** | **$13.94 \pm 0.16$** | **$10.90 \pm 1.14$** | **$1272.0 \pm 11.8$** |

**Limitaciones de esta corrida:**
* **2 semillas** por controlador: el «±» no tiene interpretación de intervalo de confianza y no es posible aplicar Wilcoxon.
* Entre 186 y 213 vehículos terminados por corrida; el *throughput* es exactamente 6 × ese número, lo que indica una ventana de medición de ~10 minutos.
* `phase_switches` vale 0 para todos los controladores, incluido Max-Pressure, que necesariamente conmuta: **el contador no está registrando** y debe corregirse antes de la batería final.

La dirección del resultado (Max-Pressure < greedy < Webster < tiempo fijo) es coherente con la grilla y con Apoquindo,
pero la magnitud (−43,5 %) no debe citarse hasta repetirla con 10–30 semillas y 1 h simulada.

#### 6.5 Perfiles Sintéticos de Demanda Horaria
Generados con `scripts/demanda/build_demand_profiles.py`, que invoca `randomTrips.py` con pesos de origen y destino fijados a
mano (80 / 15 / 5 entre los tercios poniente, centro y oriente de la red) y períodos de inserción fijos. **No hay un
paso de calibración contra datos observados.** Prueba de salud de 1 200 s:

| Perfil | Período | Cargados (aprox.) | Insertados | Sin insertar | Velocidad | Demora (*TimeLoss*) |
|:---|:---:|:---:|:---:|:---:|:---:|:---:|
| **`valle`** | 2,00 s | 600 | 600 | 0 % | 27,8 km/h | 86,4 s |
| **`punta_manana`** | 0,85 s | ~1 412 | 1 325 | ~6 % | 26,1 km/h | 136,6 s |
| **`punta_tarde`** | 0,72 s | ~1 667 | 1 490 | ~11 % | 21,1 km/h | 234,9 s |
| **`sobresaturado`** | 0,55 s | ~2 182 | 1 841 | ~16 % | 21,0 km/h | 231,2 s |

*«Cargados» = 1 200 s / período; `--validate` puede descartar algunos viajes, por lo que es una cota superior.*

**Hallazgo.** El perfil sobresaturado muestra *menos* demora que punta tarde. La causa es que los vehículos que no
logran entrar a la red no se cuentan en *TimeLoss*: la saturación queda fuera de la red, no dentro. Antes de usar estos
perfiles para comparar controladores hay que medir la cola de inserción y el retardo de salida (`depart_delay`) e
incluirlos en las métricas, o ajustar los períodos. Mientras tanto, el perfil `sobresaturado` no sirve como prueba de
estrés.

---

### 6.6 Primer entrenamiento en el eje comunal (5-nov-2026)

Red `eje_comunal`, 64 semáforos controlados, 2 000 000 de muestras (~43 h simuladas), Adam, recompensa `wait`.
**El agente se entrenó solo con punta tarde.** Evaluación: 10 demandas por perfil no vistas al entrenar, pareadas entre
controladores, 1 h simulada. Max-Pressure y Webster se ajustaron antes solo con demandas de entrenamiento. Datos en
`results/eje_comunal_<perfil>_baselines.json`; condiciones en `docs/decisiones/11-decision-agente.md`.
**La demanda es sintética: estas cifras muestran que el agente aprende, no son resultados de tesis.**

Demora media incluyendo no terminados (s), con los IC 95 % en el texto de los resultados:

| Perfil | `fixed` | `webster` | `maxpressure` | `greedy` | IPPO semilla 0 | IPPO semilla 1 | IPPO vs. mejor baseline |
|:---|:---:|:---:|:---:|:---:|:---:|:---:|:---:|
| **Valle** | 199,4 | 100,5 | **74,4** | 92,2 | 76,7 | 76,9 | +3,1 % y +3,4 % |
| **Punta mañana** | 775,2 | 438,6 | 226,4 | 217,6 | 178,2 | **166,0** | −18,1 % y −23,7 % |
| **Punta tarde** | 400,4 | 186,6 | 122,0 | 110,2 | 87,1 | **86,2** | −21,0 % y −21,8 % |
| **Sobresaturado** | 550,0 | 324,4 | 240,8 | 150,2 | **101,9** | 109,3 | −32,1 % y −27,3 % |

El p = 0,0020 de las comparaciones con el mejor baseline es el mínimo posible con 10 pares y no distingue tamaños de
efecto; por eso se reportan los porcentajes. Punta tarde en detalle (IC 95 %): `fixed` 400,4 ± 6,4; `webster` 186,6 ±
6,4; `maxpressure` 122,0 ± 14,2; `greedy` 110,2 ± 1,8; IPPO 87,1 ± 1,2 y 86,2 ± 1,0.

**Lectura:**
* **Generalización:** el agente rinde bien en perfiles que no vio. Solo en valle queda levemente detrás del mejor
  baseline; con la red descargada, Max-Pressure hace casi lo mismo sin aprender nada.
* **La ventaja crece con la congestión:** frente a Max-Pressure va de +3 % en valle a entre −55 % y −58 % en sobresaturado. Es coherente
  con H2, pero hay que repetirlo con demanda validada.
* **Observación por fase:** en punta tarde, las dos semillas convergen a lo mismo (86–87 s). La estándar, con una
  semilla, da 216,6 ± 38,0 s e inestable (119–303 s entre réplicas), con bloqueos en parte de ellas.
* **Ajuste de baselines:** Max-Pressure bajó de 219 a 111 s en demandas de entrenamiento al usar conteo de vehículos sin
  histéresis, y Webster de 330 a 179 s al medir los flujos con el voraz en vez de tiempo fijo. Los barridos están en
  `results/ajuste_eje_comunal_punta_tarde*.json` y se ejecutaron con `scripts/controladores/ajustar_baselines.py`.
* **Max-Pressure es el más variable** (IC 95 % de ±14 s en punta tarde, frente a ±2 s del voraz). Se ajustó solo en punta
  tarde y en 3 demandas, y el voraz, pensado como control de sanidad, sigue por delante en tres perfiles.
* **Punta mañana** da más demora que punta tarde con menos demanda. La cola se concentra en Av. Providencia y Av. Nueva
  Providencia (141 vehículos en cola frente a 64, con el voraz y una demanda): el perfil carga ese par de vías. Debe
  revisarse al validar la demanda.
* **Verificación del arnés:** la misma regla voraz en `tsc.runner` y en sumo-rl da 109,4 s y 110,3 s (+0,8 %, 3
  réplicas; `scripts/agente/verificar_paridad.py`). Las diferencias entre controladores no vienen del arnés.
* **Comparabilidad:** los adaptativos tenían ámbar efectivo de 5 s y controlaban los 86 semáforos. Ahora tienen ámbar de 3
  s y controlan los mismos 64 que el agente. Las tablas §6.1–§6.4 son anteriores a este cambio.

---

### 7. Deuda Técnica

#### 7.1 Corregida en la sesión del 14-oct-2026
1. ✅ **`scripts/exploratorio/evaluate_waze_rerouting.py`:** `res.get('mean_delay_s')` reemplazado por `res.get('time_loss_mean')`.
2. ✅ **Codificación en Windows:** `sys.stdout.reconfigure(encoding='utf-8')` y `\u2192` reemplazado por `->` en `diagnose_net.py`, `build_webster.py`, `run_baselines.py`, `eval_rl.py` y `train_rl.py`.
3. ✅ **`map_alameda.osm` corrupto:** eliminado; `download_highway_osm.py` ahora envía `User-Agent` y usa timeouts.
4. ✅ **Residuos (`docs/index.bleve/`, logs):** `.gitignore` en la raíz del repositorio.
5. ✅ **Fase única en Providencia con Condell** (`cluster_133350020_482819423_5741781400`): corregida a dos fases verdes (`GrGGGGGrGGGG` pasante y `rGrrrrGrrrrr` viraje protegido).
6. ✅ **`diagnose_net.py`:** distingue arcos cortos dentro de un mismo semáforo agrupado.
7. ✅ **Generador de perfiles** `scripts/demanda/build_demand_profiles.py`.
8. ✅ **Parámetro `--profile`** en `run_baselines.py`, `train_rl.py` y `eval_rl.py`.
9. ✅ **`GNNRouter`:** reemplazados los datos simulados por lectura vía TraCI. *Nota: la red sigue sin entrenarse.*
10. ✅ **Pruebas:** `tests/test_demand_and_network.py` agregado.

#### 7.2 Pendiente (detectada en la revisión del 22-oct-2026)
1. ⏳ **Contador `phase_switches`** devuelve 0 para todos los controladores.
2. ⏳ **Métrica de cola de inserción y `depart_delay`** ausente de la validación de perfiles; distorsiona punta tarde y sobresaturado.
3. ⏳ **Calibración de demanda** inexistente; los perfiles son sintéticos.
4. ⏳ **Red del eje completo y número de semáforos a controlar** (decisión de alcance registrada el 22-oct en `docs/decisiones/07-decision-escenario.md`).
5. ⏳ **`requirements.txt` incompleto** (`torch`, `torch_geometric`, `WazeRouteCalculator`) y ejecución sin entorno virtual en Python 3.13.
6. ⏳ **Componentes exploratorios** (Waze, *rerouting*, GNN) por mover a trabajo futuro o documentar como fuera de alcance.
7. ✅ **Respaldo en git** del trabajo del 14-oct (resuelto el 22-oct: commits `eb7aa17` y `7c80729`).

---

### 8. Hoja de Ruta Priorizada

**Plazo confirmado el 24-oct: entrega en diciembre de 2026** (el plan asume el 13-dic). Plan detallado en el documento
«Plan de cierre de la tesis — entrega en diciembre 2026». Recortes declarados: 10 semillas (20 en la evaluación final
si alcanza), MAPPO solo en el tramo de Providencia, dos variantes de recompensa y dos perturbaciones de robustez.
**La regla de corte se adelanta al 22 de noviembre.** Datos de la tesis en GeoPackage + GeoParquet + DuckDB
(`docs/decisiones/10-decision-base-de-datos.md`).

#### Próximas semanas (fin de octubre – noviembre)
1. ✅ Commit y push del trabajo pendiente.
2. ✅ Corregir este informe de estado.
3. ✅ **Registrar la decisión de escenario** (`docs/decisiones/07-decision-escenario.md`). Pendiente: validarla con el profesor guía.
3b. ✅ **Construir la red del eje completo** (24-oct): `scenarios/eje_comunal`, APTA; 1 130 arcos, 64 semáforos sobre el eje y 22 en transversales (`docs/decisiones/07`).
3c. **Terreno de tiempos semafóricos** según `docs/datos/09-protocolo-terreno.md` (13 cruces, 4 días hábiles; versión mínima: valle y punta tarde). Listo cuando `scripts/terreno/procesar_terreno.py` entrega ≥3 ciclos completos por cruce y franja.
4. ✅ **Arreglar `phase_switches`** (24-oct): se cuenta observando la red, no al controlador; funciona con tiempo fijo, Max-Pressure y el agente.
5. ✅ **Medir la cola de inserción** (24-oct): nueva métrica primaria `delay_all_mean`, que incluye a los vehículos que siguen en la red o esperan entrar al cierre; también `vehicles_running_end` y `vehicles_pending_end`. Pendiente verificar que los cuatro perfiles quedan ordenados de valle a sobresaturado.
6. ✅ **Fijar el alcance de control** (24-oct): el agente controla los 64 semáforos del eje (`tls_eje.json`); las transversales quedan en tiempo fijo. Optimizador configurable: Adam por defecto, RMSprop como alternativa; tasa de aprendizaje lineal decreciente (`docs/decisiones/11-decision-agente.md`).
6b. ✅ **Plan Webster para la red del eje** (27-oct): ciclo común por avenida, onda verde según el perfil y ciclo real ajustado al objetivo (`docs/decisiones/08`). Provisional: con la demanda sintética los ciclos quedan en el mínimo (40–49 s); se regenera por perfil (`build_webster.py --profile`).
7. ✅ **Baselines completos** (5-nov): 4 perfiles × 4 controladores × 10 réplicas × 1 h, más IPPO, sobre demanda sintética (§6.6). Se repite cuando la demanda esté validada.
8. ✅ **Primer IPPO en red real** (5-nov, perfil punta tarde): supera a tiempo fijo, de modo que la regla de corte del 22-nov queda cumplida de forma provisional, sujeta a repetirlo con demanda validada (§6.6).
8b. ✅ **Ajustar los baselines** (5-nov): Max-Pressure y Webster, solo con demandas de entrenamiento (`scripts/controladores/ajustar_baselines.py`).
8c. ✅ **Visualización e informe de la comparativa** (7-nov): diagramas espacio-tiempo de colas (`scripts/analisis/medir_colas_eje.py`), videos cuadro a cuadro de la simulación (`scripts/analisis/video_comparativo.py`, en `simulacion/experimentos/results/video/`) e informe Word `docs/informe/informe-comparativa-controladores-2026-11-07.docx`, que se regenera con `docs/informe/generador/`.
9. **Validación de demanda** con tiempos típicos por franja y, si llegan, datos de UOCT o DTPM.
10. **Completar `requirements.txt`** y crear un entorno virtual.

#### Después
* **MAPPO con crítico centralizado** (Ray RLlib; en Windows está en beta, considerar WSL2 en esa fase).
* **Batería de robustez (OE6):** cierre de carril, alza súbita del 30 % en un acceso, pérdida de sensores.
* **Batería final:** 30 semillas pareadas por controlador y perfil.
* **Redacción del informe final,** reproducibilidad del repositorio (script maestro) y videos comparativos con `record_run.py`.
