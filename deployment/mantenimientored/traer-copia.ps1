# Trae al equipo local el almacén de copias del servidor, tal como está: cifrado.
# El servidor no puede alcanzar ni borrar esta copia. La clave NO se trae: se custodia aparte.
# Uso: powershell -File traer-copia.ps1 -Destino D:\Copias\MantenimientoRed [-Servidor mantenimientored] [-Conservar 30]
param(
  [Parameter(Mandatory)][string]$Destino,
  [string]$Servidor = 'mantenimientored',
  [ValidateRange(2, 3650)][int]$Conservar = 30
)
$ErrorActionPreference = 'Stop'

New-Item -ItemType Directory -Force $Destino | Out-Null
$fecha = Get-Date -Format 'yyyyMMdd-HHmmss'
$parcial = Join-Path $Destino "parcial-$fecha.tar"
$final = Join-Path $Destino "copias-$fecha.tar"
$prueba = Join-Path ([IO.Path]::GetTempPath()) "mr-copia-$fecha"

# cmd y no PowerShell: la redirección de PowerShell 5 corrompe los binarios.
cmd /c "ssh -o BatchMode=yes $Servidor ""sudo tar -C /opt/mantenimientored -cf - copias"" > ""$parcial"""
if ($LASTEXITCODE -ne 0) { throw "No se ha podido traer la copia (código $LASTEXITCODE). Queda $parcial sin validar." }

# restic nombra cada fichero con el SHA-256 de su contenido: se comprueba sin necesitar la clave.
New-Item -ItemType Directory $prueba | Out-Null
try {
  & "$env:SystemRoot\System32\tar.exe" -xf $parcial -C $prueba
  if ($LASTEXITCODE -ne 0) { throw "El fichero recibido está incompleto: $parcial" }
  $ficheros = Get-ChildItem -Recurse -File $prueba | Where-Object { $_.Name -match '^[0-9a-f]{64}$' }
  if (-not ($ficheros | Where-Object { $_.FullName -match '\\snapshots\\' })) { throw 'La copia no contiene ninguna instantánea.' }
  foreach ($f in $ficheros) {
    if ((Get-FileHash -Algorithm SHA256 $f.FullName).Hash -ne $f.Name) { throw "Fichero dañado: $($f.Name)" }
  }
} finally {
  Remove-Item -Recurse -Force $prueba
}

Move-Item $parcial $final
Get-ChildItem $Destino -Filter 'copias-*.tar' | Sort-Object Name -Descending |
  Select-Object -Skip $Conservar | Remove-Item
"Copia externa correcta: $final ($($ficheros.Count) ficheros comprobados)"
