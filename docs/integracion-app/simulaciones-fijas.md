# Simulaciones fijas — 8 de diciembre de 2026

Apartado de la app «Vía» para la presentación: dos recorridos grabados en la simulación de Las Condes +
Providencia que muestran lo que resuelve Vía. Se reproducen dentro de la app, en el celular y en la web, **sin
backend ni simulación en vivo** (los datos van dentro de la app), así que funcionan aunque falle la conexión.

## 1. Cómo se abre

- **Celular:** botón «Simulaciones fijas», abajo a la izquierda junto al de capas (se oculta durante un recorrido).
- **Web (ventana de 900 px o más):** el mismo botón abajo a la derecha, y «Ver simulaciones fijas» en la tarjeta
  «¿A dónde vas?» de la columna.

La lista muestra las dos simulaciones con su resultado; «Ver simulación» abre el reproductor:

- mapa 3D con las calles principales coloreadas por congestión (cada sentido a su lado), las rutas de los autos,
  los semáforos de la ruta con su color segundo a segundo, y el origen (A) y el destino (B);
- reproducir / pausar, volver al inicio, barra de tiempo y velocidad 5x, 10x (por defecto), 20x o 40x;
- cada auto con su estado (km/h y calle, o «Detenido hace…»), su tiempo de viaje y el tiempo detenido; tocarlo hace
  que la cámara lo siga;
- el panel que explica lo que hizo Vía (desvío o decisiones de los semáforos) y, al llegar, el resultado;
- una nota de cómo leer el caso y la fuente.

En el celular el panel va abajo y se puede achicar (flecha); en la web va en una columna a la izquierda.

## 2. Simulación 1 — Rutas que esquivan la congestión

Escuela Militar → Av. Providencia con Manuel Montt, punta tarde, plan Webster (el control de la simulación en vivo).
Dos autos salen juntos por la ruta más rápida con las calles vacías (Av. Apoquindo – Av. Providencia, 3,4 km):

- **Sin Vía** sigue esa ruta;
- **Con Vía** revisa su ruta cada minuto con los tiempos de viaje de la simulación en ese momento (suavizados) y se
  desvía si encuentra una que ahorre al menos 1 minuto y un 10 %.

Resultado grabado: a los 0:29 Vía ve Av. Apoquindo a ~6 km/h y Av. Providencia a ~9 km/h y se desvía por El Golf,
Isidora Goyenechea, Andrés Bello y Manuel Montt (5,7 km). **Llega en 15,6 min.** El auto sin Vía queda detenido en
Av. Apoquindo desde el minuto 3 y al final de la grabación (20,6 min) le faltan 2,3 km.

Cómo leerlo: el auto sin Vía cae en un **taco bloqueado**; la simulación de la tesis no saca autos de los bloqueos
(sin teletransporte, ver `simular-recorrido-y-ajustes.md` §6), así que no llega en lo grabado. La app lo dice en la
nota. En las otras rutas probadas (§5) el desvío no siempre conviene: es un caso elegido para mostrar la función.

## 3. Simulación 2 — Semáforos que se adaptan al tráfico

Av. Providencia con Pedro de Valdivia → Apumanque (4,9 km por Nueva Providencia, Providencia y Apoquindo; 22
semáforos), punta tarde. Misma demanda y semilla, dos corridas: **programa fijo** de la red (el de hoy) y
**semáforos de Vía** (agente IPPO de la tesis, `ppo_fase_wait_adam_eod_mixto_s2`, en los 487 semáforos que controla).
El mismo auto hace la misma ruta en ambas.

| | Tiempo de viaje | Detenido | Paradas |
|---|---|---|---|
| Programa fijo | 22,5 min | 11,8 min | 19 |
| Vía adaptativo | 10,5 min | 1,0 min | 6 |

En el mapa se elige qué corrida se ve (congestión y color de los semáforos); los dos autos se ven siempre. El panel
muestra el próximo semáforo de cada auto, su color, la cola en la calle de la ruta y en la transversal con más cola
y, para Vía, sus últimas decisiones en ese cruce, p. ej. «Da verde a Av. Providencia: hay 9 autos esperando; en
Av. Holanda quedan 2» o «Alarga el verde de Av. Apoquindo (17 s): aún hay 6 autos detenidos». El agente decide cada
5 s; solo se muestran las decisiones con alguna cola.

Cómo leerlo (también en la nota de la app): es un **caso ilustrativo**. De 10 rutas probadas, en las 5 donde los dos
autos llegaron Vía fue más rápido en las 5 (entre 1 y 6 min menos). En la evaluación completa de la tesis (punta
tarde, 10 réplicas) los semáforos de Vía reducen la demora media un 2,6 % frente al programa fijo y empatan con
Webster. El mismo recorrido con programa fijo tomó 16,4 min en la exploración (con otros 9 autos de prueba en la
red) y 22,5 min en la grabación: hay bastante variación de un recorrido a otro.

## 4. Cómo se generan

`simulacion/experimentos/scripts/app/simulaciones_fijas.py` (un proceso por corrida: libsumo admite una simulación
por proceso). Demanda de evaluación `routes_eod_punta_tarde_s00`, semilla 0, los autos salen en el segundo 1.200,
factor de velocidad fijo 0,70 (el medio de la demanda).

```powershell
cd simulacion\experimentos
# Explorar pares origen-destino (10 en PARES): imprime tiempos y guarda results/simulaciones_fijas/
python scripts/app/simulaciones_fijas.py explorar desvios --etiqueta _f16
python scripts/app/simulaciones_fijas.py explorar semaforos --control fijo     # y --control ippo, webster
# Grabar
python scripts/app/simulaciones_fijas.py generar desvios --par escuela_militar_manuel_montt --etiqueta _f16
python scripts/app/simulaciones_fijas.py generar semaforos --par pedro_de_valdivia_apumanque --control fijo
python scripts/app/simulaciones_fijas.py generar semaforos --par pedro_de_valdivia_apumanque --control ippo
python scripts/app/simulaciones_fijas.py unir --par pedro_de_valdivia_apumanque
```

Cada corrida tarda 5 a 8 min. Escribe `frontend/assets/simulaciones_fijas/desvios.json` (≈ 390 KB) y
`semaforos.json` (≈ 810 KB); después hay que recompilar la app (web y APK).

Qué se graba, segundo a segundo desde la salida: posición y velocidad de cada auto, calle y rutas (con el segundo en
que cambian); color de cada semáforo de la ruta en el acceso que usa el auto; cada 15 s, el nivel de congestión de
las calles principales a menos de ~600 m de las rutas (velocidad media de 30 s sobre la libre efectiva, con los
umbrales del backend: fluido ≥ 0,55, moderado 0,30–0,55, congestionado < 0,30); cada 5 s, las colas de los
semáforos de la ruta; y cada decisión del agente en ellos (fase antes y después, si sirve a la ruta, segundos de
verde, colas). Las colas «transversales» excluyen los accesos con el mismo nombre que la calle de la ruta (sentido
contrario o calzada lateral, que suelen tener verde junto con ella).

Detalles del desvío: tiempos de viaje por calle cada 10 s con promedio móvil (peso 0,2), tope de 3 km/h para una
calle detenida, calles locales con peso 1,6 al elegir (su tiempo vacío no incluye la espera para entrar a una
avenida), revisión cada 60 s desde los 30 s y al menos 120 s entre desvíos. La grabación termina 5 min después de que
llega el auto con Vía si el otro sigue en un taco.

## 5. Exploración (para elegir los casos)

Desvíos (factor 1,6, salida en 1.200 s), tiempos de viaje: Vía solo ganó con claridad donde la ruta habitual se
bloquea. En tramos congestionados pero que avanzan, el desvío salió igual o más lento (−0,7 a −2,2 min): con tiempos
medidos en el momento, las calles alternativas parecen más rápidas de lo que son.

| Par | Sin Vía | Con Vía | Desvíos |
|---|---|---|---|
| Escuela Militar → Manuel Montt | no llega (taco bloqueado) | 15,6 min | 1 |
| Manuel Montt → Tomás Moro | 19,6 | 21,8 | 1 |
| Pedro de Valdivia → Apumanque | 13,0 | 12,3 | 0 |
| Los Leones → Padre Hurtado | 12,0 | 12,0 | 0 |
| Manuel Montt → Padre Hurtado | 16,1 | 18,3 | 1 |

Semáforos (misma ruta, tiempos de viaje en min):

| Par | Programa fijo | Webster | IPPO |
|---|---|---|---|
| Manuel Montt → Tomás Moro | 24,4 | 17,8 | 19,3 |
| Manuel Montt → Escuela Militar | 16,7 | 11,6 | 13,9 |
| Pedro de Valdivia → Apumanque | 16,4 | 13,0 | 10,9 |
| Los Leones → Padre Hurtado | 12,6 | 11,7 | 11,9 |
| Tobalaba con Bilbao → Tomás Moro | 13,3 | 11,3 | 10,8 |
| Seminario → Escuela Militar | no llega | 12,9 | 15,2 |
| Manuel Montt → Padre Hurtado | no llega | 16,2 | 15,4 |

## 6. Código de la app

| Archivo | Qué hace |
|---|---|
| `lib/simulaciones_fijas.dart` | Modelo y lectura de los archivos; posición interpolada, próximo semáforo, decisiones |
| `lib/simulaciones_fijas_page.dart` | Lista y reproductor (celular y web), textos que explican desvíos y decisiones |
| `lib/mapa_simulacion.dart` | Mapa MapLibre con fuentes GeoJSON (calles, rutas, semáforos, marcas, autos) |
| `lib/main.dart` | Botón «Simulaciones fijas» en el celular y en la vista web |
| `test/simulaciones_fijas_test.dart` | 14 pruebas: lectura, textos, pantallas en celular y web, y coherencia de los archivos reales |
| `simulacion/experimentos/tests/test_simulaciones_fijas.py` | Funciones puras del generador |

## 7. Verificación

`flutter analyze` sin problemas; `flutter test` 76/76; `pytest` de experimentos 40/40. Revisado en Chrome (vista web
y vista de celular): lista, las dos simulaciones, selector de corrida, resultado al final y sin errores en la
consola. No se probó en el teléfono: hay que instalar la APK nueva.
