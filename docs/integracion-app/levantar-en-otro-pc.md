# Levantar «Vía» en otro PC (backend, simulación y app web)

Guía para dejar funcionando el servicio completo en un computador nuevo: la simulación de Las Condes +
Providencia, el backend Go y la app «Vía» en el navegador. Escrita para Windows (2-dic-2026) con las
versiones del PC de desarrollo; en Linux o Mac los pasos son los mismos cambiando los comandos de
PowerShell (y sirviendo `build/web` con `python3 -m http.server 8090`).

## Qué se levanta

| Pieza | Dónde está | Cómo corre | Puerto |
|---|---|---|---|
| Simulación (SUMO, escenario Las Condes + Providencia, Webster) | rama `escenario-las-condes-providencia`, `simulacion/` | Docker | interno (8000) |
| Backend Go (rutas, semáforos, búsqueda) | misma rama, `backend/` | Docker | 8080 |
| App «Vía» web (Flutter) | rama `dev-benja`, `frontend/` | `demo-web.ps1` | 8090 |

La app solo habla con el backend; el backend consulta la simulación por la red interna de Docker y usa
servicios públicos de internet (OSRM para rutas y Nominatim para buscar lugares). Las teselas del mapa
vienen de OpenFreeMap. **El PC necesita internet.**

## 1. Requisitos

| Programa | Versión probada | Para qué |
|---|---|---|
| [Git](https://git-scm.com/downloads) | cualquiera reciente | Clonar el repositorio `howtok6/CAPSTONE` (si es privado, con una cuenta con acceso) |
| [Docker Desktop](https://www.docker.com/products/docker-desktop/) (en Windows, con WSL2) | Compose v5 | Backend y simulación |
| [Flutter SDK](https://docs.flutter.dev/get-started/install) | 3.47 (Dart 3.13) | Compilar la app web |
| Google Chrome o Edge | — | Ver la app |
| [Python 3](https://www.python.org/downloads/) | 3.13 | Servir la app compilada (`python -m http.server`) |

Comprobar en PowerShell: `git --version`, `docker compose version`, `flutter --version`, `python --version`.
Docker Desktop debe estar abierto antes de seguir.

## 2. Clonar

La app va en una subcarpeta `CAPSTONE-dev-benja` dentro de `TESIS` (es otra rama del mismo repositorio;
`.gitignore` la excluye). `demo-web.ps1` la busca ahí.

```powershell
git clone -b escenario-las-condes-providencia https://github.com/howtok6/CAPSTONE.git TESIS
cd TESIS
git clone -b dev-benja https://github.com/howtok6/CAPSTONE.git CAPSTONE-dev-benja
```

La red del área (`net.net.xml`, ~34 MB) y la demanda de valle y punta tarde vienen en git; no hay que
generar nada.

## 3. Backend y simulación

En la carpeta `TESIS`:

```powershell
docker compose up -d --build
```

La primera vez construye las dos imágenes (unos minutos). Después la simulación hace su calentamiento
(1–2 min) y recién entonces arranca el backend. Para comprobar:

```powershell
Invoke-RestMethod http://127.0.0.1:8080/v1/salud | ConvertTo-Json -Depth 4
```

Listo cuando responde `"estado": "ok"` y `servicios.simulacion.ok = true`, con
`"escenario": "las_condes_providencia"` y `"controlador": "webster"`. Si el puerto 8080 está ocupado:
`$env:VIA_PUERTO = "18080"; docker compose up -d` y en el paso 4 usar `-Api http://127.0.0.1:18080`.

### 3b. Alternativa sin Docker: tres terminales

Sirve para desarrollar (recarga en caliente, logs a la vista). Requiere además
[Go 1.25+](https://go.dev/dl/) y las dependencias de la simulación (Python 3.12 o 3.13; probado con 3.13 y
SUMO 1.27.1). **No usar a la vez que Docker en el puerto 8080:** antes, `docker compose down`.

```powershell
# Solo la primera vez, en TESIS:
pip install -r simulacion\requirements.txt
```

| Terminal | En | Comando | Queda en |
|---|---|---|---|
| 1 · simulación | `TESIS\simulacion` | `python run.py` | `127.0.0.1:8000` (calienta unos segundos) |
| 2 · backend | `TESIS\backend` | `go run ./cmd/via-backend` | `:8080` |
| 3 · app | `TESIS` | `powershell -ExecutionPolicy Bypass -File .\demo-web.ps1` | http://localhost:8090 |

En la terminal 3, para desarrollo con recarga en caliente:
`cd CAPSTONE-dev-benja\frontend; flutter run -d chrome --dart-define=API_URL=http://127.0.0.1:8080`.
`python run.py --perfil eod_valle --velocidad 3` arranca en otros ajustes (también se cambian desde la app).
Verificado el 2-dic-2026: `/v1/salud` respondió `ok` con `las_condes_providencia` y Webster, y `POST /v1/rutas`
devolvió 3 alternativas.

## 4. App web

En la carpeta `TESIS`:

```powershell
powershell -ExecutionPolicy Bypass -File .\demo-web.ps1
```

El script:
1. compila la app con `flutter build web --release --dart-define=API_URL=http://127.0.0.1:8080` (≈ 1 min
   la primera vez; baja las dependencias solo);
2. revisa que el backend responda;
3. sirve `CAPSTONE-dev-benja\frontend\build\web` en http://localhost:8090 y abre el navegador.

La ventana de PowerShell queda sirviendo la app: cerrarla (o Ctrl+C) la detiene. Las siguientes veces,
`.\demo-web.ps1 -SinCompilar` la sirve sin volver a compilar.

| Opción | Por defecto | Para qué |
|---|---|---|
| `-Api` | `http://127.0.0.1:8080` | URL del backend que queda fija en la app al compilar |
| `-Puerto` | `8090` | Puerto donde se sirve la app |
| `-Escucha` | `127.0.0.1` | `0.0.0.0` para que la vean otros equipos de la red |
| `-App` | `.\CAPSTONE-dev-benja\frontend` | Carpeta de la app si se clonó en otro lado |
| `-SinCompilar` | — | Sirve la última compilación |

Sin el script (modo desarrollo, con recarga en caliente):

```powershell
cd CAPSTONE-dev-benja\frontend
flutter pub get
flutter run -d chrome --dart-define=API_URL=http://127.0.0.1:8080
```

### Qué se ve

Con la ventana de 900 px o más, la vista web: mapa 3D a pantalla completa, búsqueda y panel de rutas a la
izquierda, semáforo arriba al centro durante un recorrido, y capas y recentrar abajo a la derecha. Al
abrir pregunta cómo compartir la ubicación; sin ubicación, las rutas parten de Plaza de Armas.

Prueba rápida: buscar «Costanera Center» → aparecen hasta 3 rutas con los minutos según la simulación y
los km con tráfico. Los recorridos de demostración (con el semáforo en vivo) se activan en
**Configuración** (engranaje).

## 5. Verla desde otro equipo de la red (opcional)

La URL del backend queda fija dentro de la app al compilar, y la usa el navegador de quien mira; por eso
tiene que ser la IP del PC, no `127.0.0.1`:

```powershell
ipconfig                         # anotar la IPv4 del PC, p. ej. 192.168.1.50
powershell -ExecutionPolicy Bypass -File .\demo-web.ps1 -Api http://192.168.1.50:8080 -Escucha 0.0.0.0
```

Abrir `http://192.168.1.50:8090` desde el otro equipo. Windows pedirá permitir Python en el firewall; si no
conecta, permitir los puertos 8080 y 8090 en la red privada. Fuera de `localhost` el navegador no entrega
la ubicación por `http`, así que las rutas parten de Plaza de Armas.

## 6. App en el celular (opcional)

Con el celular en la misma red Wi‑Fi:

```powershell
cd CAPSTONE-dev-benja\frontend
flutter build apk --release --dart-define=API_URL=http://192.168.1.50:8080
adb install -r build\app\outputs\flutter-apk\app-release.apk
```

Para usarlo por internet (sin compartir red), exponer el backend con un túnel de ngrok, con una cuenta propia y
un dominio fijo, y compilar con `API_URL=https://<dominio>`. `demo-remota.ps1` lo hace todo (Docker, espera a la
simulación, abre ngrok y comprueba desde internet):

```powershell
Set-Content .ngrok-dominio "midominio.ngrok-free.dev"     # una vez; el archivo no va a git
powershell -ExecutionPolicy Bypass -File .\demo-remota.ps1           # o -Dominio midominio.ngrok-free.dev
powershell -ExecutionPolicy Bypass -File .\demo-remota.ps1 -Detener  # apaga túnel y contenedores
```

El dominio no se guarda en git porque el repositorio es público y el backend no tiene autenticación: apagar el
túnel cuando no se use.

## 7. Apagar

```powershell
docker compose down      # en TESIS: backend y simulación
```

La app web se detiene cerrando su ventana de PowerShell.

## Problemas comunes

| Síntoma | Causa y solución |
|---|---|
| `docker compose` falla con «cannot connect to the Docker daemon» | Docker Desktop cerrado: abrirlo y esperar a que diga *Engine running* |
| `/v1/salud` no responde los primeros minutos | La simulación sigue calentando; el backend arranca cuando ella está sana. `docker compose logs -f simulacion` |
| La app abre pero no salen rutas ni resultados de búsqueda | El backend no responde en la `API_URL` con que se compiló, o el PC no tiene internet (OSRM y Nominatim son públicos). Recompilar con el `-Api` correcto |
| La app se ve con el marco de teléfono | La ventana mide menos de 900 px de ancho: agrandarla |
| Sigue apareciendo la versión anterior tras recompilar | Caché del navegador: Ctrl+F5 |
| «No pubspec.yaml file found» | La terminal no está en `frontend/`; con el script no pasa |
| El mapa dice «El mapa 3D funciona en Android, iOS y web» | Se ejecutó como app de escritorio de Windows (`flutter run -d windows`); usar Chrome |
| `python` no se reconoce | Instalar Python 3 marcando *Add python.exe to PATH*, o servir `build\web` con otro servidor estático |
