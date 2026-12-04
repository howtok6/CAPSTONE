# Demo remota de "Via": levanta backend + simulacion y los expone por internet con ngrok.
# Uso (PowerShell, en la carpeta TESIS):   .\scripts\demo-remota.ps1
# Para apagar todo:                          .\scripts\demo-remota.ps1 -Detener
#
# El dominio fijo de ngrok NO va en git (el repositorio es publico y el backend no tiene
# autenticacion). Se toma, en este orden, de -Dominio, de la variable VIA_NGROK_DOMINIO o del
# archivo local .ngrok-dominio (una linea con el dominio, ignorado por git). La app release
# del telefono se compila con API_URL=https://<ese dominio>.
param([switch]$Detener, [string]$Dominio = $env:VIA_NGROK_DOMINIO)

$Raiz    = Split-Path $PSScriptRoot -Parent
$ArchivoDominio = Join-Path $Raiz ".ngrok-dominio"
if (-not $Dominio -and (Test-Path $ArchivoDominio)) { $Dominio = (Get-Content $ArchivoDominio -Raw).Trim() }
if (-not $Detener -and -not $Dominio) {
    Write-Error "Falta el dominio de ngrok: usa -Dominio midominio.ngrok-free.dev o crea el archivo .ngrok-dominio con el."
    return
}
$NgrokExe = "$env:APPDATA\npm\node_modules\ngrok\bin\ngrok.exe"
if (-not (Test-Path $NgrokExe)) { $NgrokExe = (Get-Command ngrok.exe -ErrorAction SilentlyContinue).Source }

if ($Detener) {
    Get-Process ngrok -ErrorAction SilentlyContinue | Stop-Process -Force
    docker compose -f "$Raiz\docker-compose.yml" down
    Write-Host "Tunel y contenedores detenidos."
    return
}

# 1. Docker Desktop
docker info *> $null
if ($LASTEXITCODE -ne 0) {
    Write-Host "Iniciando Docker Desktop..."
    Start-Process "$env:ProgramFiles\Docker\Docker\Docker Desktop.exe"
    for ($i = 0; $i -lt 60; $i++) { Start-Sleep 3; docker info *> $null; if ($LASTEXITCODE -eq 0) { break } }
    if ($LASTEXITCODE -ne 0) { Write-Error "Docker no respondio en 3 minutos."; return }
}

# 2. Backend + simulacion
Write-Host "Levantando backend y simulacion..."
docker compose -f "$Raiz\docker-compose.yml" up -d

# Espera a que el backend responda con la simulacion lista (calentamiento ~1-2 min)
Write-Host "Esperando a la simulacion..."
$listo = $false
for ($i = 0; $i -lt 60; $i++) {
    try { $s = Invoke-RestMethod "http://127.0.0.1:8080/v1/salud" -TimeoutSec 5
          if ($s.servicios.simulacion.ok) { $listo = $true; break } } catch {}
    Start-Sleep 5
}
if (-not $listo) { Write-Warning "El backend aun no reporta la simulacion lista; sigo igual." }

# 3. Tunel ngrok con el dominio fijo de la cuenta
if (-not (Get-Process ngrok -ErrorAction SilentlyContinue)) {
    Write-Host "Abriendo tunel ngrok..."
    Start-Process $NgrokExe -ArgumentList "http", "8080", "--url", "https://$Dominio" -WindowStyle Minimized
    Start-Sleep 6
}

# 4. Verificacion desde internet
try {
    $r = Invoke-RestMethod "https://$Dominio/v1/salud" -TimeoutSec 15 -UserAgent "Dart/3 (dart:io)"
    Write-Host "LISTO: https://$Dominio  (estado: $($r.estado), escenario: $($r.servicios.simulacion.detalle.escenario))" -ForegroundColor Green
    Write-Host "No cierres esta PC ni la suspendas durante la presentacion."
} catch {
    Write-Warning "No se pudo verificar por internet: $($_.Exception.Message)"
}

