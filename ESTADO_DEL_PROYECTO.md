# Estado Actual del Proyecto de Tesis

**Proyecto:** Control adaptativo de semáforos mediante aprendizaje por refuerzo multi-agente  
**Subtítulo:** Evaluación comparativa frente a estrategias clásicas de control en una red a nivel comunal de Santiago de Chile  
**Escenario:** comunas completas de **Las Condes y Providencia**: 594 semáforos en la red depurada, ubicados con el inventario UOCT 2023 (decisión del 17-nov-2026, validada el 18-nov). MAPPO se evalúa solo en Providencia (206 semáforos). El eje Alameda → Providencia → Apoquindo fue el escenario anterior; sus resultados quedan en la sección 6 de `docs/historico/estado-del-proyecto-2026-10-22.md`.  
**Autores:** Gabriel Ignacio Cárdenas Valdés y Benjamín Quiroz  
**Programa:** Ingeniería en Informática, DUOC UC  
**Fecha de corte:** 4 de diciembre de 2026 (cierre de los pendientes de §F). El informe de estado anterior (22-oct, actualizado el 5-nov), que describe el eje como MVP, está en `docs/historico/estado-del-proyecto-2026-10-22.md`.  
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
puede exponerse por internet para la demo. Los pendientes de cierre quedaron hechos el 4-dic (§F): H1/H3 se reportan tal cual, figuras v2,
informe actualizado, script maestro `scripts/reproducir.py` y fusión a `master`. Solo falta validar con el
profesor guía cómo quedan H1/H3 y el recorte de MAPPO a Providencia.

| Área | Estado |
|---|---|
| 🟢 Escenario Las Condes + Providencia | Red depurada (594 semáforos), demanda EOD 2012 por área, validada con TomTom en punta tarde, valle y punta mañana |
| 🟢 Controladores y evaluación | Tiempo fijo, Webster, voraz, Max-Pressure ajustado, IPPO (3 semillas) y MAPPO (Providencia, 3 semillas); 10 réplicas, IC 95 % y Wilcoxon pareado |
| 🟢 Robustez | Cierre de la pista central de Av. Providencia y alza súbita del 30 % |
| 🟢 App «Vía» + backend + simulación en vivo | Funcionando en celular y navegador; demo remota por ngrok; guía para levantarlo en otro PC |
| 🟢 Informe final y cierre | Informe del 3-dic actualizado el 4-dic con la tabla final, H1/H3 y robustez (`docs/entregables/`, fuera de git); figuras v2 (`results/figuras_las_condes_providencia/`); script maestro `scripts/reproducir.py`; fusión a `master`. Falta solo la validación con el profesor guía |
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
| **OE7** | Informe, repositorio reproducible y defensa | 🟢 | Presentación final e informe actualizado el 4-dic (`docs/entregables/`), guías en `docs/`; `scripts/reproducir.py` reproduce la tesis de la red a la tabla de la app y `--verificar` la comprueba en ~2 min; resultados y modelos finales en git; fusionado a `master` |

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
  (clonar, `docker compose up -d --build`, `scripts/demo-web.ps1`; alternativa sin Docker en tres
  terminales; red local, APK y demo por internet).
* **App web:** `powershell -ExecutionPolicy Bypass -File .\scripts\demo-web.ps1` → http://localhost:8090.
* **Demo remota (celular por internet):** `.\scripts\demo-remota.ps1` con el dominio de ngrok en `.ngrok-dominio`
  (archivo local, fuera de git).
* **Experimentos:** `simulacion/experimentos/README.md` y `docs/datos/13` §6 («Reproducir»).

`python scripts/reproducir.py --verificar` (4-dic-2026, desde `simulacion/experimentos/`): entorno, 35 pruebas y tablas y figuras finales en ~2 min, con el Python del sistema.

Pruebas automatizadas (2-dic-2026, todas pasan): `simulacion/experimentos` 36 (pytest; 35 desde el 3-dic, al retirar la prueba exploratoria de Waze), `simulacion/servicio` 8 (pytest), `backend`
7 paquetes (`go test ./...`) y la app 62 (`flutter test`, más `flutter analyze` sin problemas).

## F. Pendiente para el cierre (actualizado el 4-dic-2026)

1. ✅ **Cómo reportar H1/H3: tal cual.** El mejor IPPO empata con Webster en punta tarde (+0,5 %, p 0,85) y queda
   18–32 % arriba en valle; MAPPO no mejora a IPPO. Se informan las ganancias significativas de IPPO en cola media
   (−21 a −26 % en punta tarde, p 0,002) y timeLoss (−15 a −17 %), y que termina 351–820 viajes menos que Webster.
   Las variantes de recompensa de OE4 quedan como trabajo futuro.
2. ✅ **Figuras v2 e informe.** `scripts/analisis/resumen_area.py` v2 (solo controladores vigentes, Wilcoxon frente a
   Webster, H3 y robustez) → `results/las_condes_providencia_resumen.md` y `results/figuras_las_condes_providencia/`
   (`demora_por_perfil`, `mejora_vs_webster`, `metricas_<perfil>`, `h3_providencia`, `robustez`, `aprendizaje`).
   Informe de `docs/entregables/` actualizado con la tabla final, H1/H3 (figura 10) y robustez.
3. ✅ **Reproducibilidad.** Script maestro `simulacion/experimentos/scripts/reproducir.py` (`--listar`, `--ensayo`,
   `--desde`, `--verificar`); `requirements.txt` completo (torch 2.8 CPU fijo, shapely, pypdf, SUMO 1.27.1 fijo; Ray no
   hace falta porque MAPPO está en `src/tsc/mappo.py`); modelos finales (`models/las_condes_providencia/*.zip`, 2 MB)
   en git junto a los resultados. Ya no se usa entorno virtual: el Python del sistema.
4. ✅ **Fusión** `reorganizacion-repo` → `escenario-las-condes-providencia` → `master`, con push.
5. ⏳ Validar con el profesor guía cómo quedan H1/H3 y el recorte de MAPPO a Providencia (Gabriel).
6. ✅ Opcionales: La demanda propia de la mañana a escala 0,13 (34.868 vehículos, como la tarde) mejora la velocidad media frente a TomTom 08:10 (sesgo −0,4 km/h, MAE 9,6) pero sigue con 16 % de arcos atascados (1,7 % real) y correlación 0,32, peor que la simulación de la tarde (0,42): la punta mañana sigue usando la tarde (`docs/datos/14` §9). Los 21 cruces UOCT sin nodo se revisaron contra OSM (`scripts/red/revisar_cruces_sin_nodo.py`,
   `docs/datos/14` §8): 3 son semáforos de la red con la coordenada UOCT corrida que quedan con el programa de OSM
   (0,5 % de la red), sin efecto apreciable; no se corrigió la red. Se borró `simulacion\experimentos\.venv`
   (6,1 GB, solo torch CUDA, sin uso).

El Flutter del PATH ya es 3.47.9 (Dart 3.13.7): `flutter analyze` corre sin problemas.
Resuelto el 4-dic: el auto de la app ya no queda detenido en el taco de Av. Tobalaba en punta tarde; calcula su ruta
con los tacos del momento y, tras 180 s detenido, se adelanta al siguiente tramo libre
(`simulacion/servicio/README.md`, «Tacos bloqueados»). Pruebas del servicio: 9.

8-dic: apartado «Simulaciones fijas» de la app para la presentación (desvíos según la congestión y semáforos adaptativos, grabados en SUMO y reproducidos sin backend, en el celular y en la web): `docs/integracion-app/simulaciones-fijas.md`. Pruebas: app 76, experimentos 40.
