# Documentos de la tesis

Control adaptativo de semáforos mediante aprendizaje por refuerzo multi-agente
Gabriel Cárdenas · Ingeniería en Informática, DUOC UC

Última actualización: 18 de noviembre de 2026 (documentos agrupados por categoría; se agregan los de demanda EOD y del escenario Las Condes + Providencia).

Importancia: ★★★ esencial · ★★ referencia de trabajo · ★ consulta ocasional.

## Estado y entregables

| Archivo | Qué es | Importancia |
|---|---|---|
| `../ESTADO_DEL_PROYECTO.md` | Diagnóstico del estado actual, avance por objetivo, resultados preliminares y hoja de ruta. | ★★★ |
| `anteproyecto/Anteproyecto_Tesis_Semaforos_Adaptativos.docx` | Anteproyecto formal entregado al profesor guía. El `.pdf` es la misma versión. | ★★★ |
| `anteproyecto/01-anteproyecto-v1.md` | El mismo anteproyecto en texto plano, para buscar y citar. | ★★ |
| `informe/1.4 Informe -v1.docx` | Borrador del informe final de la tesis. | ★★★ |
| `informe/informe-avance-2026-10-29.md` | Informe de avance del 15 al 29 de octubre: decisiones, cambios técnicos, avance por objetivo y próximos pasos. | ★★ |
| `informe/informe-avance-2026-10-29.docx` | El mismo informe de avance en Word, para entregar o imprimir. | ★★ |

## Arquitectura

| Archivo | Qué es | Importancia |
|---|---|---|
| `arquitectura.md` | App, backend Go y simulación: responsabilidades, decisiones del 4-nov y cómo levantarlos. | ★★★ |
| `../backend/via-api/README.md` | Contrato de la API `/v1` que consume la app. | ★★ |
| `../simulacion/servicio/README.md` | Servicio de simulación: el proveedor de tráfico del entorno de pruebas. | ★★ |

## Integración con la app móvil — `integracion-app/`

| Archivo | Qué es | Importancia |
|---|---|---|
| `integracion-app/avance-2026-11-03.md` | Etapa 1: API de simulación en vivo, panel «Próximo semáforo» de la app, verificación y hallazgo de conectividad de la red. | ★★ |
| `integracion-app/endpoints.md` | Lista de endpoints que usa la app, con ejemplos ejecutables, respuestas esperadas y columna para anotar resultados. Script de humo en `backend/via-api/pruebas/`. | ★★ |
| `integracion-app/simular-recorrido-y-ajustes.md` | Simular recorridos A → B y ajustes de simulación (velocidad y horario) para la demo: qué se hizo, decisiones, limitaciones y cómo correrlo en Mac (24 y 25-nov). | ★★ |
| `integracion-app/levantar-en-otro-pc.md` | Levantar backend, simulación y la app «Vía» web en un PC nuevo: requisitos, clonar, `docker compose`, `scripts/demo-web.ps1`, red local, celular y problemas comunes (2-dic). | ★★★ |

## Decisiones registradas — `decisiones/`

| Archivo | Qué decide | Importancia |
|---|---|---|
| `07-decision-escenario.md` | Nivel comunal; MVP en el eje Alameda → Providencia → Apoquindo dentro de Santiago, Providencia y Las Condes. | ★★★ |
| `08-decision-tiempos-semaforicos.md` | Semáforos desde OSM; tiempos con Webster + terreno + calibración por tiempo de viaje. Por qué Waze no sirve. | ★★★ |
| `15-especificacion-dec-pomdp.md` | Especificación formal del problema como Dec-POMDP (agentes, estado, acciones, observación, recompensa) e IPPO vs MAPPO con crítico centralizado (OE3). | ★★★ |
| `11-decision-agente.md` | PPO con parámetros compartidos, Adam (RMSprop alternativo), 64 semáforos controlados. | ★★★ |
| `10-decision-base-de-datos.md` | GeoPackage + GeoParquet + DuckDB; cuándo pasar a PostGIS. | ★★ |
| `02-windows-vs-wsl2.md` | Entorno: Windows nativo (corrige una recomendación anterior). | ★ |

## Datos — `datos/`

| Archivo | Qué es | Importancia |
|---|---|---|
| `09-protocolo-terreno.md` | Cruces a medir, calendario, procedimiento con video, formato de los CSV. | ★★★ |
| `13-escenario-las-condes-providencia.md` | Escenario principal desde el 17-nov: inventario UOCT, red de las dos comunas, demanda EOD por área y tanda del 18-nov con resultados. | ★★★ |
| `14-depuracion-y-validacion-tomtom.md` | Depuración de la red del área (semáforos, velocidades) y validación contra velocidades reales de TomTom; configuración propuesta de demanda. | ★★★ |
| `12-demanda-eod.md` | Demanda del eje desde la EOD 2012 y tanda de entrenamiento del 11-nov (estudio piloto). | ★★ |
| `06-fuentes-de-datos.md` | Fuentes de flujos, tiempos de viaje y programación semafórica; solicitud de transparencia lista. | ★★ |

## Entorno — `entorno/`

| Archivo | Qué es | Importancia |
|---|---|---|
| `04-entorno-y-stack.md` | Stack capa por capa, resultados de sanidad y trampas encontradas. | ★★ |
| `05-visualizacion.md` | Ver la simulación en vivo y grabar video. | ★ |
| `03-montaje-wsl2.md` | Runbook de WSL2. Solo si se migra (fase MAPPO). | ★ |

## Modelo UML — `uml/`

| Archivo | Qué es | Importancia |
|---|---|---|
| `uml/README.md` | Actores, catálogo de 22 casos de uso trazados a scripts y objetivos, y especificación de los principales. | ★★ |
| `uml/*.svg`, `uml/*.png` | Diagrama de actores, vista general y uno por subsistema (escenario, control, análisis). | ★★ |
| `uml/*.puml`, `uml/gen.py` | Fuentes PlantUML; `gen.py` regenera los cuatro diagramas de casos de uso desde un solo modelo. | ★ |

## Lo que sigue

La hoja de ruta vigente, con criterio de término por paso, está en la sección 8 de `../ESTADO_DEL_PROYECTO.md`.

## El código

Está en `../simulacion/experimentos/`. Su `README.md` explica cómo correr todo.
