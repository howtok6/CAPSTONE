# Vía · App móvil de conducción (Flutter)

«Vía» es la app móvil del proyecto CAPSTONE de control adaptativo de semáforos. Muestra al conductor el próximo
semáforo de su ruta, con la cuenta regresiva para el cambio, y estima el combustible del recorrido. La app vive en
`frontend/`, junto al resto del proyecto (hasta el 3-dic-2026 estaba en la rama `dev-benja`). Habla **solo con el
backend Go** del proyecto (`backend/via-api/`), que a su vez consulta la simulación de tránsito, OSRM y Nominatim.
La arquitectura completa está en `docs/arquitectura.md`.

## Cómo funciona

### La pantalla de conducción

El fondo es un **mapa 3D low poly navegable** de Santiago: se arrastra, se acerca y aleja con dos dedos, se gira
y se inclina. Muestra la ruta elegida, sea una propuesta o un destino de la simulación (en amarillo, con sus
paradas A y B), los semáforos por los que pasa y, durante
un recorrido, el próximo semáforo con el color que tiene en ese momento. El punto azul es el usuario (con un círculo
cuando la ubicación es aproximada) y el punto amarillo, el vehículo de un viaje simulado.

La cámara sigue al usuario (o al vehículo simulado) durante el recorrido. Al mover el mapa con los dedos deja de
seguirlo, y el botón de recentrar (sobre el panel de recorrido) la devuelve. Sin recorrido, al elegir una ruta el
mapa la encuadra completa.

Al abrir, la vista está **limpia**: solo el mapa, el encabezado y dos botones redondos. Lo demás aparece cuando
hace falta.

- **Encabezado** (arriba): solo dos botones redondos, la **lupa** para buscar el destino (izquierda) y el
  **engranaje** de «Configuración» (derecha), donde están la ubicación y los recorridos de demostración.
- **Botones sobre el mapa** (abajo): **capas** a la izquierda, con cuántas están encendidas, y **recentrar** a la
  derecha.
- **Recorrido** (abajo): selector de destino, botón para proponer una ruta, tiempo estimado e
  «Iniciar / Finalizar recorrido». Aparece cuando el usuario eligió una ruta, durante un recorrido o con los
  recorridos de demostración activados.
- **Próximo semáforo** (bajo el encabezado): luces, nombre del cruce, el cambio que viene (por ejemplo
  «Rojo → verde») y los segundos que faltan. Aparece durante un recorrido o con los recorridos de demostración.
- **Indicación de la ruta**: la siguiente maniobra, por ejemplo «↑  Continúa por Av. Alameda», en los mismos casos.
- **Cámara**: vista de conducción (cerca, inclinada y mirando hacia donde avanza el usuario).

El teclado (por ejemplo al buscar con la lupa) se abre **encima** de la app: la vista no se achica ni se mueve.

### Colores

Hay dos paletas, una por tema, definidas en `lib/tema.dart`:

| Color | Oscuro | Claro | Uso |
|---|---|---|---|
| Fondo | `#0B1220` | `#F4F6F9` | Pantalla y hojas |
| Superficie | `#131C2E` | `#FFFFFF` | Tarjetas y paneles |
| Borde | `#2A3854` | `#D5DCE6` | Contornos |
| Texto / secundario | `#E6EBF3` / `#9BA7BC` | `#0E1726` / `#516076` | Títulos / etiquetas |
| Acento | `#38B2EC` | `#0B72B9` | Botones, íconos activos y ruta elegida |
| Verde · ámbar · rojo | `#34C77B` · `#F5B83D` · `#F0626A` | `#17844B` · `#9A6500` · `#C93C44` | Solo tráfico y semáforo |

El acento celeste viene del ícono y ya no se confunde con el ámbar del semáforo ni con el tráfico «moderado» (antes
eran el mismo amarillo). Todo el texto tiene contraste de al menos 4,5:1 sobre la superficie.

### Buscar el destino con la lupa

La lupa se expande en la barra **«¿A dónde vas?»**. Al escribir (desde 3 letras, tras una pausa de 400 ms, o al
presionar buscar) aparecen hasta 5 lugares del Gran Santiago. Tocar uno lo deja como destino y abre el panel de
alternativas, igual que tocar el mapa. Bajo los resultados está **«Proponer ruta con paradas»**, que abre «Proponer
ruta». La flecha cierra la búsqueda. Durante un recorrido la lupa queda desactivada.

### Destinos recientes (un solo historial)

La lupa y «Proponer ruta» comparten el mismo historial (`lib/recientes.dart`). Con el campo vacío, las dos muestran
**«Recientes»**: hasta 6 lugares, el más nuevo primero y sin repetidos (mismo nombre a menos de 100 m). Un lugar
entra cuando se elige de los resultados de una búsqueda, en cualquiera de las dos pantallas, y cuando se confirma una
ruta hacia él («Usar esta ruta» o «Proponer ruta»); «Mi ubicación» no se guarda. Se guarda en el teléfono (o en el
navegador) y «Borrar» lo vacía para las dos. Las dos pantallas buscan igual: mientras se escribe, desde 3 letras y
tras 400 ms, o al presionar buscar, y muestran los lugares con el mismo formato.

### Rutas ★ del selector: rehacer no acumula

Armar otra ruta (con la lupa, tocando el mapa o con «Proponer ruta») **reemplaza la ★ con la que no se inició un
recorrido**: rehacer la ruta no deja la anterior guardada. Quedan las ★ que ya se recorrieron y la última. Una ruta
igual a una ★ ya guardada (mismo origen, destino y largo) la reemplaza en vez de repetirse.

### Capas del mapa

El botón de capas despliega el panel **«Capas del mapa»** en lugar del panel de abajo. Tiene tres interruptores, todos
encendidos al abrir la app:

| Capa | Apagada |
|---|---|
| **Recorridos alternativos** | Solo se muestra la ruta recomendada, con un aviso de cuántas quedaron ocultas |
| **Congestión de tráfico** | La ruta elegida va de un solo color, sin tramos ni leyenda (los km con tráfico siguen a la vista) |
| **Tiempos de semáforo** | Se ocultan el panel «Próximo semáforo» y los semáforos de la ruta en el mapa |

«Listo» o la flecha cierran el panel. Las capas no se guardan al cerrar la app.

### Configuración: ubicación, tema y recorridos de demostración

El engranaje abre **«Configuración»**, con tres secciones:

- **Ubicación:** «Compartir ubicación» muestra cómo se comparte («Exacta», «≈ 500 m», «Sin ubicación» o «Sin
  permiso»). Tocarla abre la hoja para cambiarla (ver «Ubicación: exacta o por rango»).
- **Apariencia:** «Tema» elige **Oscuro** (por defecto, para conducir) o **Claro** (de día). Cada uno tiene su
  paleta (`lib/tema.dart`) y su mapa: el oscuro usa «Noche» (azul noche) y el claro «Maqueta» (gris frío). El
  cambio se ve al instante y se guarda en el teléfono.
- **Recorridos:** el interruptor **«Recorridos de demostración»** activa los destinos de la
simulación de Las Condes y Providencia (o, sin backend, los dos recorridos fijos Bustamante y Forestal) para probar
la app sin moverse. Con ellos vuelven el selector de destinos, el semáforo y la indicación de la ruta.

Parte apagado cada vez que se abre la app. Con un recorrido en curso queda bloqueado hasta finalizarlo. Al
apagarlo, si había un recorrido de demostración elegido, queda la última ruta del usuario o la vista limpia.

### Destino en el mapa y rutas que evitan el tráfico

Sin un recorrido en curso, **tocar el mapa** fija ese punto como destino. La app pide las rutas desde la ubicación
del usuario (o desde Plaza de Armas si no se conoce) y el panel de recorrido se reemplaza por el de alternativas:

- Hasta **3 rutas**. Como OSRM casi nunca da alternativas en viajes urbanos cortos, el backend agrega desvíos por
  calles paralelas y descarta los repetidos, los que dan vueltas y los de más de 1,5 veces el largo.
- Cada una muestra los **minutos según la simulación** y los **km con tráfico**. La primera es la **Recomendada**,
  con el motivo («13 min menos que la siguiente»).
- En el mapa se ven todas; la elegida va **coloreada por tramos**: verde fluido, amarillo moderado, rojo
  congestionado y gris fuera de la red simulada (velocidad simulada sobre la libre: ≥ 55 %, 30–55 %, < 30 %).
- «Usar esta ruta» la agrega al selector con ★, lista para «Iniciar recorrido» o «Simular recorrido». La ✕ descarta.

### Hora de salida

Las rutas se calculan con la **hora del teléfono** («Salir ahora»). El botón **«🕒 Salir ahora ▾»** (en el panel de
alternativas y en «Proponer ruta») abre una hoja como la de Google Maps:

- **Salir a las** o **Llegar a las**, el **día** (hoy y los 6 siguientes) y la **hora** (rueda de 24 h).
- Con «Llegar a las», el backend estima cada ruta a la hora en que habría que salir y la app muestra «Sal a las 18:11».
- **Salir ahora** vuelve a la hora del teléfono. Al cerrar o usar las alternativas, la próxima búsqueda vuelve a
  «Salir ahora».

La simulación tiene datos de 06:00 a 22:00 en días hábiles y de 09:00 a 21:00 los fines de semana. Fuera de esas
horas las rutas se muestran con los minutos sin tráfico y la app sugiere elegir otra hora de salida.

### Ubicación: exacta o por rango

La primera vez que se abre la app pregunta cómo compartir la ubicación:

| Opción | Qué se usa | Para qué alcanza |
|---|---|---|
| **Exacta** | La posición del GPS tal cual | Próximo semáforo y distancia precisos |
| **Aproximada** (250 m, 500 m o 1 km) | El centro de una cuadrícula del tamaño elegido; mientras el usuario se mueve dentro de una celda, la posición no cambia | Ver la zona en el mapa; el próximo semáforo pasa a ser una estimación |
| **Ahora no** | Nada; no se pide permiso | Los recorridos van en demo |

La posición real nunca sale del celular en modo aproximado: la app la ajusta antes de mostrarla y antes de enviarla
al backend (con `precision_m` igual al rango). Después la app pide el permiso al sistema. En Android 12 o más el
diálogo del sistema también ofrece «Precisa» o «Aproximada»; si el sistema solo concede la aproximada, la app la
trata como un rango de 2 km y lo indica en «Configuración». La elección se guarda (`shared_preferences`) y se cambia
en Configuración → «Compartir ubicación». Si el permiso quedó negado de forma permanente, el aviso ofrece ir a los ajustes.

### Tres modos según de dónde salen los datos

| Modo | Cuándo se usa | Semáforo y destinos | Estado del recorrido (panel de abajo) |
|---|---|---|---|
| **Demo** | El backend no responde | Simulados en la app: ciclo verde 30 s, amarillo 5 s y rojo 25 s; destinos fijos (Bustamante y Forestal) | «Recorrido en curso · Demo» |
| **Viaje simulado** | Se inicia un recorrido hacia un destino de la simulación | Un vehículo de la simulación recorre el destino; la app consulta cada segundo su próximo semáforo | «Recorrido en curso · Simulación en vivo» |
| **Viaje simulado libre** | Se inicia una ruta propuesta (★) con «Simular recorrido» activado | Un vehículo de la simulación recorre la ruta más rápida de A a B dentro de Las Condes y Providencia; el mapa dibuja ese camino | «Recorrido en curso · Simulación en vivo» |
| **Viaje GPS** | Se inicia una ruta propuesta (★) con permiso de ubicación | La app envía la ubicación del celular al backend, que responde el próximo semáforo de la ruta y su acceso | «Recorrido en curso · GPS en vivo» |

El encabezado ya no muestra una etiqueta DEMO / EN VIVO: el modo se ve en esa línea durante el recorrido.

La app nunca se bloquea por falta de conexión: si el backend no está, o no hay permiso de ubicación, todo sigue en
modo demo.

En un viaje GPS solo aparecen los semáforos que existen en la red simulada (la franja del eje Alameda →
Providencia → Apoquindo); en calles fuera de ella el panel muestra «Sin semáforos en la ruta».

### Proponer una ruta

1. Toca la lupa y luego «Proponer ruta con paradas» (o el ícono de camino junto al selector de recorrido).
2. El origen viene puesto en tu ubicación (o en Plaza de Armas si no se conoce). Fija el destino (la ruta va directo de A a B, sin paradas intermedias):
   - buscando por nombre (mientras se escribe, con Enter o la lupa), con resultados limitados al Gran Santiago, o
     eligiendo uno de los **recientes** (los mismos de la lupa);
   - o tocando el mapa, y la app le pone nombre al punto.
3. Con origen y destino listos, la ruta se calcula sola. Elige entre la más rápida y sus alternativas.
4. «Proponer ruta» la agrega al selector con ★ (si la ★ anterior no se recorrió, la reemplaza).

Desde ahí, la ruta se dibuja en el mapa principal, su duración se usa en el tiempo estimado y su primera maniobra
en la indicación de la ruta.

| Qué | Servicio | Archivo |
|---|---|---|
| Mapa 3D low poly | Teselas vectoriales de **OpenFreeMap** (datos de OpenStreetMap) con MapLibre y un estilo propio: edificios como bloques de color plano según su altura, sin íconos ni comercios | `lib/mapa_low_poly.dart` |
| Buscar lugares y nombrar el punto tocado | Backend `GET /v1/lugares` (Nominatim) | `lib/rutas_osm.dart` |
| Rutas, alternativas, indicaciones y semáforos de cada ruta | Backend `POST /v1/rutas` (OSRM) | `lib/rutas_osm.dart` |

### Simular un recorrido y ajustes de simulación

Para mostrar la app sin moverse (por ejemplo en una presentación):

1. Propón una ruta con A y B **dentro de Las Condes o Providencia** (Plaza de Armas, el origen por defecto, queda
   fuera del área).
2. Activa **«Simular recorrido»**, bajo el selector: la ruta la hará un auto de la simulación en vez del GPS.
3. En **«Ajustes de simulación»** elige la velocidad (1x, 3x, 5x) y el horario (Valle, Punta mañana, Punta tarde).
   Punta mañana usa los datos de punta tarde, porque la demanda de la mañana no está validada. Cambiar entre valle y
   punta reinicia la simulación por unos segundos.
4. «Iniciar recorrido». Durante el recorrido los ajustes quedan fijos (candado).

En punta tarde el auto puede quedar detenido en un taco bloqueado (Av. Tobalaba): desde el 4-dic, si lleva más de
3 minutos simulados detenido, se adelanta al siguiente tramo libre de su ruta y sigue (ver `simulacion/servicio/README.md`). El detalle de este desarrollo, sus decisiones y pendientes está en
`docs/integracion-app/simular-recorrido-y-ajustes.md` de la rama `simular-ruta-ab`.

### Simulaciones fijas (para la presentación)

Botón «Simulaciones fijas» (abajo a la izquierda en el celular; abajo a la derecha y en la tarjeta «¿A dónde vas?» en
la web). Abre dos recorridos grabados en SUMO que se reproducen sin backend: **Rutas que esquivan la congestión**
(un auto con Vía se desvía según la congestión; otro sigue la ruta habitual y queda en un taco) y **Semáforos que se
adaptan al tráfico** (la misma ruta con el programa fijo y con los semáforos IPPO, con las decisiones de cada cruce).
Mapa con congestión, autos y semáforos; reproducir, pausar, barra de tiempo y 5x a 40x; tocar un auto hace que la
cámara lo siga. Datos en `assets/simulaciones_fijas/`, generados con
`simulacion/experimentos/scripts/app/simulaciones_fijas.py`. Detalle: `docs/integracion-app/simulaciones-fijas.md`.

## Cómo ejecutarla

Requisitos: Flutter con Dart 3.13.5 o superior, e internet para el mapa y las rutas.

La app está en la carpeta `frontend/` del repositorio, así que se ejecuta desde ahí:

```powershell
cd "D:\ruta\a\tu\copia\del\repo\frontend"   # la carpeta que contiene pubspec.yaml
flutter pub get
flutter run -d chrome   # o `flutter run` con un celular conectado
```

Si `flutter run` responde «No pubspec.yaml file found», la terminal está en otra carpeta, casi siempre la raíz
del repositorio: entra a `frontend/`. En VS Code, abrir directamente la carpeta `frontend/` hace que la terminal,
el botón ▶ y F5 funcionen sin el `cd`.

Mientras corre: `r` recarga los cambios, `R` reinicia la app y `q` sale.

### Vista web (navegador de escritorio)

Desde 900 px de ancho la app usa la **vista web**: el mapa ocupa toda la ventana, la búsqueda y el panel que en
el celular va abajo (alternativas, recorrido o capas) quedan en una columna a la izquierda, el semáforo y la
indicación arriba al centro, y los botones de capas y recentrar abajo a la derecha. «Configuración» y «Proponer
ruta» se abren como ventanas del tamaño de un teléfono. Entre 500 y 900 px se mantiene el marco de teléfono.

En la web el mapa es un elemento HTML que recibe los clics aunque haya widgets encima; por eso los paneles van
envueltos en `PointerInterceptor` y, mientras hay una ventana u hoja abierta, el mapa no recibe clics.

Compilada para servirla sin `flutter run` (desde la carpeta `TESIS`, con el backend ya levantado):

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\demo-web.ps1   # compila y abre http://localhost:8090
```

`scripts/demo-web.ps1` está en la rama `escenario-las-condes-providencia` (raíz de `TESIS`). Para dejar todo funcionando
en otro PC (clonar ambas ramas, Docker y la app web), ver `docs/integracion-app/levantar-en-otro-pc.md` en esa rama.

En Windows, compilar para Android puede pedir activar el **Modo de desarrollador** (Configuración → Para
programadores), porque la app usa plugins nativos (`maplibre_gl` y `geolocator`).

### Con el backend (en vivo)

1. En el PC: `docker compose up --build` desde la raíz del repositorio. Sin Docker, en dos terminales:
   `python simulacion/servicio/run.py` y `go run ./cmd/via-backend` dentro de `backend/via-api/`.
2. Si usas un celular por USB, ejecuta `adb reverse tcp:8080 tcp:8080`. Hay que repetirlo cada vez que se
   reconecta el cable.
3. `flutter run`. La primera vez la app pregunta cómo compartir la ubicación (exacta o por rango). Para usar los
   destinos de la simulación, actívalos en Configuración → «Recorridos de demostración»; con «Iniciar recorrido»
   el panel de abajo dice «Recorrido en curso · Simulación en vivo».

Los endpoints que usa la app, con ejemplos para probarlos y una prueba de humo
(`backend/via-api/pruebas/probar-endpoints.ps1`), están en `docs/integracion-app/endpoints.md`.

### Configuración al compilar

La URL del backend se cambia con `--dart-define`, por ejemplo
`flutter run --dart-define=API_URL=http://192.168.1.50:8080` (por Wi-Fi, con el puerto 8080 abierto en el
firewall del PC).

| Variable | Para qué | Valor por defecto |
|---|---|---|
| `API_URL` | Backend Go de «Vía» | `http://127.0.0.1:8080` |

Las consultas a Nominatim y OSRM las hace el backend, que respeta el límite de 1 consulta por segundo de
Nominatim y guarda las respuestas en caché. Las teselas del mapa se piden directo a OpenFreeMap, que es gratis,
sin clave ni límite de visitas; para producción conviene alojar teselas propias.

### Verificar

```powershell
flutter analyze
flutter test
```

Hay 55 pruebas:

- **Diseño:** los controles caben en pantallas de 320×568, 360×640, 390×844 y 1440×1000; la lupa, el botón de capas
  y su panel también caben a 320×568 y 390×844.
- **Vista limpia y Configuración:** al abrir no hay panel de recorrido ni semáforo; los recorridos de demostración
  se activan y apagan en «Configuración» (bloqueado durante un recorrido); una ruta del usuario muestra su panel sin
  los demos; un teclado de 336 px no cambia el tamaño de la vista; el encabezado no lleva la marca «vía», la etiqueta
  DEMO / EN VIVO ni el estado de la ubicación, que se ve y se cambia en «Configuración»; el tema oscuro o claro se
  elige ahí y cambia los colores de la pantalla y el mapa.
- **Lupa y capas:** buscar y elegir un destino, cerrar la búsqueda sin buscar, «Proponer ruta con paradas», cada
  capa apagada y encendida, y un recorrido con capas apagadas.
- **Rutas alternativas y hora de salida:** alternativas con su tráfico al tocar el mapa, «Salir a las» y «Llegar a
  las».
- **Paneles:** consumo, cámara y ciclo del semáforo.
- **Modo en vivo:** con una API simulada, incluidos los casos límite: sin semáforo en la ruta, semáforo apagado,
  cuenta regresiva estimada y finalizar mientras se crea el viaje.
- **Proponer rutas:**
  - lectura de las respuestas del backend (`/v1/rutas` y `/v1/lugares`), con errores, paradas y semáforos;
  - el flujo completo: una ruta propuesta va como viaje GPS, cada ubicación del GPS va al backend y el panel
    muestra el semáforo que responde; un destino de la simulación va como viaje simulado;
  - sin permiso de ubicación, la ruta propuesta se recorre en demo;
  - el mapa principal recibe la ruta elegida, sus paradas y la ubicación, y deja de seguir al usuario cuando este
    toca el mapa hasta que se recentra;
  - un destino de la simulación se dibuja con su recorrido y sus semáforos, y en el viaje simulado el mapa muestra
    el vehículo y el próximo semáforo con su color.
- **Ubicación:** la primera apertura pregunta y guarda la elección; el modo aproximado ajusta la posición a la
  cuadrícula del rango (y no cambia dentro de una celda); «Ahora no» no pide permiso ni vuelve a preguntar; si el
  sistema solo da ubicación aproximada, «Configuración» lo indica.
- **Mapa low poly:** el estilo usa OpenFreeMap y levanta los edificios en colores planos sin íconos; el mapa solo
  se redibuja cuando cambian las rutas o las paradas; elegir paleta y tocar el mapa fija una parada. MapLibre es
  una vista nativa, así que las pruebas usan un mapa falso en su lugar.

Las pruebas no usan internet: las respuestas de los servicios son simuladas.

## Estructura del código

| Archivo | Contenido |
|---|---|
| `lib/main.dart` | Pantalla de conducción: mapa navegable, cámara que sigue al usuario, estado de los tres modos, paneles y controles |
| `lib/via_api.dart` | Cliente del backend: destinos simulados, viajes GPS y simulados, ubicación y próximo semáforo |
| `lib/rutas_osm.dart` | Búsqueda de lugares y rutas vía backend, y los modelos `Lugar`, `Paso` y `RutaPropuesta` |
| `lib/ubicacion.dart` | GPS del celular (`geolocator`) detrás de la interfaz `FuenteUbicacion`: preferencia exacta o por rango, permiso del sistema y ajuste a la cuadrícula |
| `lib/permiso_ubicacion.dart` | Hoja «¿Cómo quieres compartir tu ubicación?» |
| `lib/proponer_ruta.dart` | Pantalla «Proponer ruta»: origen y destino, búsqueda, alternativas y selector de paleta |
| `lib/mapa_low_poly.dart` | Mapa 3D low poly (MapLibre + OpenFreeMap): estilo, tres paletas, rutas, paradas, semáforos, marcador de posición con su zona y cámara que sigue |
| `lib/hora_salida.dart` | Botón y hoja «Salir ahora ▾»: salir o llegar a una hora |
| `lib/tema.dart` | Temas oscuro y claro: paletas, tema de Material, tema guardado en el teléfono |
| `lib/recientes.dart` | Historial común de destinos recientes (lupa y «Proponer ruta») y las filas de lugar que usan las dos |
| `tool/icono/` | Ícono de la app: `svg_icono.py` lo dibuja y `exportar_icono.py` genera todos los tamaños (Android clásico y adaptativo, web, iOS, macOS y Windows) con Chrome o Edge y Pillow. `icono-via-1024.png` es el maestro |
| `test/widget_test.dart` | Pruebas de diseño, paneles y modo en vivo |
| `test/capas_busqueda_test.dart` | Pruebas de la lupa y de «Capas del mapa» |
| `test/configuracion_test.dart` | Pruebas de la vista limpia, «Configuración» y el teclado |
| `test/alternativas_mapa_test.dart` | Pruebas de las rutas alternativas al tocar el mapa y de la hora de salida |
| `test/recomendacion_test.dart` | Pruebas de la recomendación de rutas según la hora |
| `test/rutas_test.dart` | Pruebas de proponer rutas |
| `test/mapa_test.dart` | Pruebas del estilo low poly, las paletas y la conexión con el mapa |
| `test/ubicacion_test.dart` | Pruebas de la elección de ubicación, el modo aproximado y el marcador en el mapa |
| `test/recientes_test.dart` | Pruebas del historial común y del reemplazo de las ★ no recorridas |
| `test/vista_web_test.dart` | Pruebas de la vista web (ventanas de 900 px o más) |
| `test/apoyo.dart` | GPS y mapa falsos que comparten las pruebas |
| `test/flutter_test_config.dart` | Cada prueba parte con el historial de recientes vacío |

Cada clase y función tiene un comentario que explica qué hace y por qué.

## Historial de cambios

| Fecha | Autor | Cambio |
|---|---|---|
| 15-oct-2026 | Benjamín Quiroz | Mockup inicial: vista de conducción, semáforo simulado, paneles de gasolina y gasto energético, cámara «Desde arriba» y diseño adaptable a teléfono y escritorio |
| 3-nov-2026 | Gabriel Cárdenas | Conexión con la simulación en vivo (`5c4b7e3`): cliente `via_api.dart`, panel del semáforo, destinos y estado del recorrido desde la API, permiso de red en Android y prueba del modo en vivo |
| 3-nov-2026 | Benjamín Quiroz | Proponer rutas con OpenStreetMap (`70c005f`): búsqueda con Nominatim, rutas y alternativas con OSRM, mapa con `flutter_map` y 5 pruebas nuevas |
| 4-nov-2026 | Benjamín Quiroz | Documentación del código y de este README |
| 4-nov-2026 | Benjamín Quiroz | Correcciones del modo en vivo, con 4 pruebas nuevas: un viaje finalizado mientras se creaba ya no queda abierto en la simulación; sin semáforo en la ruta, o con el semáforo apagado, el panel muestra «—» y luces apagadas en vez de datos del demo o rojo; una cuenta regresiva no exacta se muestra como «≈12s · estimado» |
| 4-nov-2026 | Gabriel Cárdenas | Mapa 3D low poly en «Proponer ruta»: MapLibre (`maplibre_gl`) con teselas vectoriales de OpenFreeMap en lugar de `flutter_map` y teselas raster; edificios extruidos de color plano, cámara inclinada y tres paletas (Noche, Maqueta, Pastel) |
| 4-nov-2026 | Gabriel Cárdenas | La app habla solo con el backend Go (`/v1`): lugares, rutas con sus semáforos y viajes. Las rutas propuestas se recorren como viaje GPS con la ubicación del celular (`lib/ubicacion.dart`, permisos de ubicación en Android) |
| 4-nov-2026 | Benjamín Quiroz | El proyecto Flutter pasa de `mockup/` a la raíz del repositorio en `dev-benja`, con el `.gitignore` de Flutter (el anterior dejaba fuera `android/`, `ios/` y `macos/`). Se movió con `git mv`, así que el historial de cada archivo se conserva (`git log --follow`) |
| 4-nov-2026 | Gabriel Cárdenas | Mapa navegable en la pantalla principal en lugar de los dibujos fijos: ruta elegida con sus semáforos, próximo semáforo con su color, usuario o vehículo simulado, cámara que sigue y botón de recentrar. Ubicación exacta o por rango (250 m, 500 m, 1 km) elegida al abrir la app y guardada; el origen de «Proponer ruta» parte en la ubicación del usuario. 7 pruebas nuevas |
| 4-nov-2026 | Benjamín Quiroz | Todo el proyecto Flutter pasa a la carpeta `frontend/` del repositorio, junto con su `.gitignore`; en la raíz queda solo un `.gitignore` para la configuración local del editor. Se movió con `git mv`, así que el historial de cada archivo se conserva (`git log --follow`) |
| 5-nov-2026 | Gabriel Cárdenas | Los destinos de la simulación también se dibujan en el mapa: `GET /v1/simulacion/destinos` trae el trazado que sigue el vehículo simulado y los semáforos que cruza, así que al elegir un destino se ve la línea de la ruta y, durante el viaje simulado, el próximo semáforo con su color |
| 25-nov-2026 | Benjamín Quiroz (con Claude) | «Simular recorrido»: una ruta propuesta la recorre un auto de la simulación de A a B. Panel «Ajustes de simulación» con velocidad (1x, 3x, 5x) y horario (valle, punta mañana, punta tarde). El botón de recentrar va siempre sobre el panel de recorrido y, en pantallas anchas, Proponer ruta y los paneles se abren dentro del marco de teléfono. Requiere la simulación y el backend de la rama `simular-ruta-ab` |
| 29-nov-2026 | Benjamín Quiroz (con Claude) | Se quitan el panel «Gasolina» (octanaje), que no se usaba, y la opción «Parada» de Proponer ruta: la ruta va directo de A a B. Queda solo el panel «Gasto energético» |
| 30-nov-2026 | Gabriel Cárdenas (con Claude) | Se quitan el selector de cámara «Conducción \| Desde arriba» (la cámara queda siempre en vista de conducción) y el panel «Gasto energético» con su hoja «Ajustar consumo» |
| 30-nov-2026 | Gabriel Cárdenas (con Claude) | Destino tocando el mapa principal: hasta 3 rutas ordenadas por la simulación del horario elegido, con km con tráfico y la elegida coloreada por congestión. Requiere el backend con desvíos y `trafico` por ruta (rama `escenario-las-condes-providencia`). 3 pruebas nuevas |
| 1-dic-2026 | Gabriel Cárdenas (con Claude) | Las rutas se calculan con la hora del teléfono. Botón «Salir ahora ▾» (`lib/hora_salida.dart`) con «Salir a las» / «Llegar a las», día y hora, en el panel de alternativas y en Proponer ruta; con «Llegar a las» cada ruta dice a qué hora salir (`llegada` y `salida` en `POST /v1/rutas`). 3 pruebas nuevas |
| 1-dic-2026 | Gabriel Cárdenas (con Claude) | Lupa que se expande en la barra «¿A dónde vas?» y botón de capas con el panel «Capas del mapa» (recorridos alternativos, congestión de tráfico y tiempos de semáforo). 7 pruebas nuevas |
| 1-dic-2026 | Gabriel Cárdenas (con Claude) | Ícono nuevo (V blanca con contorno celeste sobre una ciudad pastel con una ruta celeste), adaptativo en Android, y nombre visible «Vía» en lugar de «mockup». Generador en `tool/icono/` |
| 1-dic-2026 | Gabriel Cárdenas (con Claude) | Vista limpia al abrir; los recorridos de demostración pasan a «Configuración» (engranaje). El teclado se abre encima de la app sin achicarla. «Proponer ruta con paradas» desde la lupa. 5 pruebas nuevas |
| 1-dic-2026 | Gabriel Cárdenas (con Claude) | Encabezado solo con la lupa y el engranaje: se quitan la marca «vía», la etiqueta DEMO / EN VIVO y el indicador de ubicación. La ubicación se ve y se cambia en «Configuración» (sección «Ubicación»). 1 prueba nueva |
| 1-dic-2026 | Gabriel Cárdenas (con Claude) | Paleta nueva con tema oscuro (azul noche, acento celeste del ícono) y claro (gris frío, acento azul), elegible en Configuración → «Tema» y guardado en el teléfono (`lib/tema.dart`). Los mapas «Noche» y «Maqueta» acompañan a cada tema y la ruta elegida usa el acento. Verde, ámbar y rojo quedan solo para tráfico y semáforo. 1 prueba nueva |
| 2-dic-2026 | Gabriel Cárdenas (con Claude) | Vista web desde 900 px (mapa a pantalla completa y paneles en una columna) y `pointer_interceptor` para que los clics no atraviesen los paneles hasta el mapa. 4 pruebas nuevas |
| 2-dic-2026 | Gabriel Cárdenas (con Claude) | Historial común de destinos recientes para la lupa y «Proponer ruta» (guardado entre sesiones), misma búsqueda y mismo formato en las dos; rehacer una ruta reemplaza la ★ no recorrida en vez de acumularla. 3 pruebas nuevas |

## Limitaciones conocidas y pendientes

- **GPS:** el seguimiento funciona con la app abierta (sin ubicación en segundo plano). En modo aproximado el
  próximo semáforo es una estimación: el backend lo calcula sobre el centro de la zona.
- **Rutas propuestas:** se guardan solo en memoria y se pierden al cerrar la app.
- **Mapa low poly:** MapLibre funciona en Android, iOS y web, pero no en Windows, macOS ni Linux de escritorio (ahí
  la pantalla muestra un fondo liso con un aviso). La paleta elegida se recuerda solo mientras la app está abierta.
- **Simulación:**
  - el origen es fijo (Alameda frente a Plaza de Armas);
  - solo hay dos destinos (Bustamante y Matucana), porque la red simulada no está conectada de punta a punta.
- **iOS:** falta la excepción de ATS para conectarse por HTTP al backend en desarrollo (la descripción de uso de
  ubicación ya está en `Info.plist`, pero no se ha probado en un iPhone).
- **Identificador de la app:** es `com.example.mockup`, y también se usa para identificarse ante OpenStreetMap.
  Conviene cambiarlo por el definitivo.
