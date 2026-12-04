# Capturas TomTom (scripts/tomtom/tomtom_muestreo.py) a horas fijas de una franja,
# sobre los 120 puntos fijos del escenario. Mientras corre, impide que el PC se
# suspenda. Cada captura queda en data/tomtom/las_condes_providencia/ y el
# registro en logs/validacion/.
#
#   powershell -ExecutionPolicy Bypass -File scripts\tomtom\captura_tomtom_franja.ps1 -Horas 07:10,07:40,08:10,08:40
#
# Las horas que ya pasaron se saltan.
param(
    [string[]]$Horas = @('07:10', '07:40', '08:10', '08:40'),
    [string]$Escenario = 'scenarios/las_condes_providencia',
    [string]$Python = 'C:\Python313\python.exe'
)

# Con -File las horas llegan como un solo texto «07:10,07:40»: se separan aquí.
$Horas = @($Horas | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })

$raiz = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
Set-Location $raiz
$env:PYTHONIOENCODING = 'utf-8'
$log = Join-Path $raiz ("logs\validacion\captura_tomtom_{0}.log" -f (Get-Date -Format 'yyyyMMdd'))
New-Item -ItemType Directory -Force (Split-Path $log) | Out-Null
function Anotar($texto) { "{0}  {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $texto | Out-File -Append -Encoding utf8 $log }

# Mantener el equipo despierto mientras dura (ES_CONTINUOUS | ES_SYSTEM_REQUIRED).
Add-Type -Namespace Via -Name Energia -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint esFlags);'
[void][Via.Energia]::SetThreadExecutionState([uint32]'0x80000001')

Anotar "inicio: capturas a las $($Horas -join ', ') (PID $PID)"
try {
    foreach ($h in $Horas) {
        $cuando = [datetime]::ParseExact("$(Get-Date -Format 'yyyy-MM-dd') $h", 'yyyy-MM-dd HH:mm', $null)
        $espera = ($cuando - (Get-Date)).TotalSeconds
        if ($espera -lt -60) { Anotar "salto $h (ya pasó)"; continue }
        if ($espera -gt 0) { Start-Sleep -Seconds ([int]$espera) }
        Anotar "captura $h"
        & $Python scripts\tomtom\tomtom_muestreo.py --scenario $Escenario *>> $log
        Anotar "fin captura $h (código $LASTEXITCODE)"
    }
}
catch {
    Anotar "error: $_"
}
finally {
    [void][Via.Energia]::SetThreadExecutionState([uint32]'0x80000000')
    Anotar 'fin'
}
