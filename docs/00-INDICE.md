# Documentos de la tesis

Control adaptativo de semáforos mediante aprendizaje por refuerzo multi-agente
Gabriel Ignacio Cárdenas Valdés y Benjamín Quiroz · Ingeniería en Informática, DUOC UC

Última revisión: 3 de diciembre de 2026. Aquí solo quedan los documentos coherentes con el estado actual del
proyecto (escenario Las Condes + Providencia, app «Vía», backend Go y servicio de simulación). Lo superado está en
[`historico/`](historico/README.md).

## Estado y entregables

| Archivo | Qué es |
|---|---|
| `Documentacion tecnica del proyecto Via.docx` | Toda la documentación vigente en un solo Word, con índice: estado, decisiones, arquitectura, escenario y resultados, componentes, operación y catálogo de scripts y módulos (3-dic-2026). |
| [`../ESTADO_DEL_PROYECTO.md`](../ESTADO_DEL_PROYECTO.md) | Estado vigente: avance por objetivo, hipótesis, producto «Vía» y pendientes para el cierre. |
| `entregables/Presentación Final Capstone Optimizacion Vial.pptx` | Presentación final del proyecto. |
| `entregables/Informe Capstone Optimizacion Vial para las comunas de Las condes y Providencia.docx` | Informe del 3-dic-2026. Está en la carpeta, pero fuera de git. |
| `entregables/anteproyecto/` | Anteproyecto entregado al profesor guía (`.docx` y `.pdf`) y su versión en texto plano (`01-anteproyecto-v1.md`). Es el compromiso inicial: el alcance cambió después a nivel comunal y luego a Las Condes + Providencia. |
| `entregables/capstone-fase1/` | Evidencias del ramo Capstone APT122, fase 1: autoevaluaciones y diario de reflexión. |

## Arquitectura e integración con la app

| Archivo | Qué es |
|---|---|
| [`arquitectura.md`](arquitectura.md) | App, backend Go y simulación: responsabilidades, decisiones y cómo levantarlos. |
| [`integracion-app/levantar-en-otro-pc.md`](integracion-app/levantar-en-otro-pc.md) | Levantar backend, simulación y la app web en un PC nuevo; red local, celular y problemas comunes. |
| [`integracion-app/endpoints.md`](integracion-app/endpoints.md) | Endpoints que usa la app, con ejemplos ejecutables y respuestas esperadas. Prueba de humo en `backend/via-api/pruebas/`. |
| [`integracion-app/simular-recorrido-y-ajustes.md`](integracion-app/simular-recorrido-y-ajustes.md) | Recorridos simulados A → B y ajustes de velocidad y horario para la demo (24 y 25-nov). |
| [`integracion-app/simulaciones-fijas.md`](integracion-app/simulaciones-fijas.md) | Apartado «Simulaciones fijas» para la presentación: desvíos según la congestión y semáforos adaptativos, grabados en SUMO (8-dic). |
| [`../backend/via-api/README.md`](../backend/via-api/README.md) | Contrato de la API `/v1`. |
| [`../simulacion/servicio/README.md`](../simulacion/servicio/README.md) | Servicio de simulación: el proveedor de tráfico del entorno de pruebas. |
| [`../frontend/README.md`](../frontend/README.md) | App «Vía»: cómo ejecutarla y su historial de cambios. |

## Escenario y resultados — `datos/`

| Archivo | Qué es |
|---|---|
| [`datos/13-escenario-las-condes-providencia.md`](datos/13-escenario-las-condes-providencia.md) | Escenario principal desde el 17-nov: inventario UOCT, red de las dos comunas, demanda EOD por área y cómo reproducirlo. |
| [`datos/14-depuracion-y-validacion-tomtom.md`](datos/14-depuracion-y-validacion-tomtom.md) | Depuración de la red, validación contra TomTom, resultados con 10 réplicas, prueba estadística y robustez. |

## Decisiones vigentes — `decisiones/`

| Archivo | Qué decide |
|---|---|
| [`decisiones/15-especificacion-dec-pomdp.md`](decisiones/15-especificacion-dec-pomdp.md) | Especificación formal del problema como Dec-POMDP; IPPO en el área y MAPPO en Providencia (OE3). |
| [`decisiones/02-windows-vs-wsl2.md`](decisiones/02-windows-vs-wsl2.md) | Entorno de ejecución: Windows nativo. |

## Código

El código de los experimentos está en `../simulacion/experimentos/` (su `README.md` explica cómo correrlo); la app en
`../frontend/`, el backend en `../backend/` y el servicio de simulación en `../simulacion/servicio/`. El mapa
completo está en el `README.md` de la raíz.
