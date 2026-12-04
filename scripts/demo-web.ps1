# Version web de "Via": compila la app Flutter para navegador y la sirve en http://localhost:8090.
# En ventanas de 900 px o mas usa la vista web (mapa a pantalla completa y paneles a la izquierda).
# Usa el backend local; levantalo antes con: docker compose up -d --build
# La app esta en TESIS\frontend (ver docs/integracion-app/levantar-en-otro-pc.md); si esta en otra
# carpeta, pasala con -App.
# Uso (PowerShell, en la carpeta TESIS):
#   powershell -ExecutionPolicy Bypass -File .\scripts\demo-web.ps1               # compila y sirve
#   powershell -ExecutionPolicy Bypass -File .\scripts\demo-web.ps1 -SinCompilar  # sirve la ultima compilacion
#   Para verla desde otros equipos de la red:
#   .\scripts\demo-web.ps1 -Api http://IP-DE-ESTE-PC:8080 -Escucha 0.0.0.0
param(
    [switch]$SinCompilar,
    [int]$Puerto = 8090,
    [string]$Api = "http://127.0.0.1:8080",
    [string]$Escucha = "127.0.0.1",
    [string]$App = (Join-Path (Split-Path $PSScriptRoot -Parent) "frontend")
)

$Web = Join-Path $App "build\web"

if (-not (Test-Path (Join-Path $App "pubspec.yaml"))) { Write-Error "No encuentro la app Flutter en $App. Revisa la carpeta frontend del repositorio o usa -App."; return }

if (-not $SinCompilar) {
    Write-Host "Compilando la app web (API_URL=$Api)..."
    Push-Location $App
    flutter build web --release --no-wasm-dry-run --dart-define=API_URL=$Api
    $ok = $LASTEXITCODE -eq 0
    Pop-Location
    if (-not $ok) { Write-Error "No se pudo compilar la app web."; return }
}
if (-not (Test-Path (Join-Path $Web "index.html"))) { Write-Error "No hay compilacion en $Web. Corre el script sin -SinCompilar."; return }

try { Invoke-RestMethod "${Api}/v1/salud" -TimeoutSec 5 | Out-Null }
catch { Write-Warning "El backend no responde en ${Api}: la app abrira sin rutas. Levantalo con: docker compose up -d --build" }

$srv = Start-Process python -ArgumentList "-m", "http.server", "$Puerto", "--bind", $Escucha, "-d", "`"$Web`"" -PassThru -NoNewWindow
Start-Sleep 2
Start-Process "http://localhost:$Puerto"
Write-Host "Via web en http://localhost:$Puerto  (cierra esta ventana o Ctrl+C para detener)" -ForegroundColor Green
Wait-Process -Id $srv.Id
