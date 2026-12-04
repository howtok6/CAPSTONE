# Histórico

Documentos que describen etapas superadas del proyecto. Se conservan como registro de cómo se llegó al estado
actual, pero **no** describen el proyecto vigente: para eso, ver [`../00-INDICE.md`](../00-INDICE.md). Se movieron
aquí el 3-dic-2026; sus enlaces internos pueden apuntar a rutas antiguas.

| Archivo | Qué era | Por qué quedó superado |
|---|---|---|
| `estado-del-proyecto-2026-10-22.md` | Segunda mitad de `ESTADO_DEL_PROYECTO.md` («Registro anterior»), corte del 22-oct actualizado el 5-nov | Describe el eje Alameda → Providencia → Apoquindo como MVP y la demanda sintética |
| `decisiones/07-decision-escenario.md` | Paso de corredor a nivel comunal, con MVP en el eje (22-oct) | Desde el 17-nov el escenario son las comunas completas de Las Condes y Providencia |
| `decisiones/10-decision-base-de-datos.md` | GeoPackage + GeoParquet + DuckDB (24-oct) | Nunca se implementó; los datos viven en GeoJSON, CSV y JSON |
| `datos/06-fuentes-de-datos.md` | Fuentes de flujos y tiempos, solicitud de transparencia (24-ago) | Los semáforos salen del inventario UOCT 2023, la validación se hizo con TomTom y la solicitud a la UOCT quedó en pausa |
| `datos/09-protocolo-terreno.md` | Protocolo para medir 13 cruces del eje (22-oct) | Las mediciones no se hicieron y el eje dejó de ser el escenario |
| `datos/12-demanda-eod.md` | Demanda EOD del eje y tanda del 11-nov | Estudio piloto; la demanda vigente es la del área (`../datos/13-escenario-las-condes-providencia.md`) |
| `entorno/03-montaje-wsl2.md` | Runbook de WSL2 (24-ago) | Plan B que no se usó: el entorno es Windows nativo |
| `entorno/05-visualizacion.md` | Ver y grabar la simulación con `sumo-gui` (24-ago) | Basado en la red de Apoquindo |
| `integracion-app/avance-2026-11-03.md` | Etapa 1 de la integración con la app (3-nov) | La API Python se reemplazó por el backend Go y la red del eje por la del área |
| `informes/informe-avance-2026-10-29.{md,docx}` | Informe de avance del 15 al 29-oct | Etapa del eje |
| `informes/informe-comparativa-controladores-2026-11-07.docx`, `figuras/`, `generador/`, `image.png` | Informe comparativo de controladores en el eje, con sus figuras y el generador | Estudio piloto del eje |
| `informes/1.4 Informe -v1.docx`, `informes/1.5 Informe - presentacion sugerida.docx` | Borradores del informe (29-oct y 17-nov) | Reemplazados por el informe y la presentación de `../entregables/` |

Se eliminaron, y siguen en el historial de git (commit `c0c9ddf` o anteriores), la decisión de tiempos
semafóricos (08), la configuración del agente (11), la ficha de entorno y stack (04) y el modelo UML de casos de
uso, porque mezclaban partes vigentes con partes ya desactualizadas.
