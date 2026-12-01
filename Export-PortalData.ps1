<#
.SYNOPSIS
  Convierte el modelo (data/model/*.csv) en los ficheros de datos del portal web (portal/data/).

.DESCRIPTION
  Para que el portal cargue rápido con toda España, los datos se dividen:
    portal/data/observatorio.js      Índice: territorios, indicadores, total nacional, nivel CCAA,
                                     pasajeros de todos los aeropuertos y agregados nacionales.
    portal/data/ccaa/<id>.js         Detalle de cada comunidad (provincias, zonas, puntos, conectividad, Frontur).
                                     El portal lo carga al elegir la comunidad.
  Se generan como .js (y no .json) para que el portal funcione también abriendo index.html sin servidor.
  Update-Observatorio.ps1 lo llama al terminar.
#>
[CmdletBinding()]
param(
    [string]$Modelo,
    [string]$Destino
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if (-not $Modelo)  { $Modelo  = Join-Path $PSScriptRoot 'data\model' }
if (-not $Destino) { $Destino = Join-Path $PSScriptRoot 'portal\data' }
$inv = [Globalization.CultureInfo]::InvariantCulture
$utf8 = New-Object Text.UTF8Encoding($false)

function Read-Csv([string]$name) { Import-Csv -Path (Join-Path $Modelo $name) -Encoding UTF8 }
function Get-Or-Add([hashtable]$h, [string]$k) { $v = $h[$k]; if ($null -eq $v) { $v = @{}; $h[$k] = $v }; return $v }
function Get-Num([string]$s) { [double]::Parse($s, $inv) }

# Serializador JSON compacto (ConvertTo-Json de PowerShell 5.1 es muy lento con estructuras grandes).
function Write-Json($o, [Text.StringBuilder]$sb) {
    if ($null -eq $o) { [void]$sb.Append('null'); return }
    if ($o -is [string]) {
        [void]$sb.Append('"').Append(($o -replace '\\', '\\' -replace '"', '\"' -replace "`r", '\r' -replace "`n", '\n')).Append('"'); return
    }
    if ($o -is [bool]) { [void]$sb.Append($(if ($o) { 'true' } else { 'false' })); return }
    if ($o -is [double] -or $o -is [int] -or $o -is [long] -or $o -is [decimal]) { [void]$sb.Append(([double]$o).ToString('0.####', $inv)); return }
    if ($o -is [Collections.IDictionary]) {
        [void]$sb.Append('{'); $first = $true
        foreach ($k in $o.Keys) {
            if (-not $first) { [void]$sb.Append(',') }; $first = $false
            Write-Json ([string]$k) $sb; [void]$sb.Append(':'); Write-Json $o[$k] $sb
        }
        [void]$sb.Append('}'); return
    }
    if ($o -is [Collections.IEnumerable]) {
        [void]$sb.Append('['); $first = $true
        foreach ($i in $o) { if (-not $first) { [void]$sb.Append(',') }; $first = $false; Write-Json $i $sb }
        [void]$sb.Append(']'); return
    }
    if ($o -is [psobject]) {
        $h = [ordered]@{}; foreach ($p in $o.PSObject.Properties) { $h[$p.Name] = $p.Value }
        Write-Json $h $sb; return
    }
    Write-Json ([string]$o) $sb
}
function Save-Js([string]$path, [string]$prefijo, $obj, [string]$sufijo) {
    $sb = New-Object Text.StringBuilder (1MB)
    [void]$sb.Append($prefijo); Write-Json $obj $sb; [void]$sb.Append($sufijo)
    [IO.File]::WriteAllText($path, $sb.ToString(), $utf8)
    return (Get-Item $path).Length
}

Write-Host 'Generando datos del portal...'
$reloj = [Diagnostics.Stopwatch]::StartNew()

# Territorios
$terr = @(Read-Csv 'dim_territorio.csv')
$terrPorId = @{}
$territorios = foreach ($t in $terr) {
    $terrPorId[$t.territorio_id] = $t
    [ordered]@{
        id = $t.territorio_id; pais = $t.pais; nombre = $t.nombre; nivel = $t.nivel; region = $t.region
        provincias = @(if ($t.provincias) { $t.provincias -split '\|' })
    }
}
$regionId = @{}
foreach ($t in $terr) { if ($t.nivel -eq 'Región') { $regionId["$($t.pais)|$($t.region)"] = $t.territorio_id } }
# Región (id) a la que pertenece cada territorio; los países y las regiones van en el índice.
function Get-Grupo([string]$tid) {
    $t = $terrPorId[$tid]
    if (-not $t -or $t.nivel -eq 'País' -or $t.nivel -eq 'Región') { return 'indice' }
    # Países sin nivel regional (República Dominicana): sus destinos van en el índice.
    $id = $regionId["$($t.pais)|$($t.region)"]
    if (-not $id) { return 'indice' }
    return $id
}

# Países (etiquetas y fuentes para el portal)
$cfg = Import-PowerShellDataFile (Join-Path $PSScriptRoot 'config\fuentes.psd1')
$paises = [ordered]@{}
foreach ($n in ($cfg.Paises.Keys | Sort-Object)) {
    $p = $cfg.Paises[$n]
    if (-not ($terr | Where-Object { $_.pais -eq $n } | Select-Object -First 1)) { continue }
    $paises[$p.Id] = [ordered]@{
        nombre = $n; etiquetaRegion = $p.EtiquetaRegion; etiquetaProvincia = $p.EtiquetaProvincia
        totalNacional = [bool]$p.TotalNacional; fuentes = $p.Fuentes
        etiquetaPasajeros = $(if ($p.ContainsKey('EtiquetaPasajeros')) { $p.EtiquetaPasajeros } else { 'Pasajeros' })
    }
}

$indicadores = [ordered]@{}
foreach ($i in (Read-Csv 'dim_indicador.csv')) {
    $indicadores[$i.indicador_id] = [ordered]@{ nombre = $i.nombre; unidad = $i.unidad; agregacion = $i.agregacion }
}

# Paquetes: 'indice' + uno por comunidad
$paquetes = @{ indice = @{ aloj = @{}; aereo = @{}; conect = @{}; frontur = @{} } }
foreach ($id in $regionId.Values) { $paquetes[$id] = @{ aloj = @{}; conect = @{}; frontur = @{} } }

# aloj[territorio][tipo][residencia][indicador][AAAA-MM] = valor
foreach ($r in (Read-Csv 'fact_alojamiento.csv')) {
    $p = $paquetes[(Get-Grupo $r.territorio_id)]
    $h = Get-Or-Add (Get-Or-Add (Get-Or-Add (Get-Or-Add $p.aloj $r.territorio_id) $r.tipo_alojamiento) $r.residencia) $r.indicador_id
    $h[$r.fecha.Substring(0, 7)] = Get-Num $r.valor
}

# aereo[aeropuerto][AAAA-MM] = pasajeros (todos en el índice: son pocos datos)
foreach ($r in (Read-Csv 'fact_aereo.csv')) { (Get-Or-Add $paquetes.indice.aereo $r.territorio_id)[$r.fecha.Substring(0, 7)] = Get-Num $r.valor }

# conect[aeropuerto][pais][AAAA-MM] = asientos  (nacional = 'España'). En el índice, agregado nacional por país.
$conectNac = @{}
foreach ($r in (Read-Csv 'fact_conectividad.csv')) {
    # Las filas con país 'Total' son subtotales (nacional / internacional): se descartan para no duplicar.
    if (-not $r.asientos -or $r.pais_origen -eq 'Total') { continue }
    $pais = if ($r.tipo_origen -eq 'Nacional') { 'España' } else { $r.pais_origen }
    $m = $r.fecha.Substring(0, 7); $v = Get-Num $r.asientos
    $grupo = Get-Grupo $r.territorio_id
    if ($grupo -and $grupo -ne 'indice') {
        $h = Get-Or-Add (Get-Or-Add $paquetes[$grupo].conect $r.territorio_id) $pais
        $h[$m] = $(if ($h.ContainsKey($m)) { $h[$m] } else { 0 }) + $v
    }
    $hn = Get-Or-Add $conectNac $pais
    $hn[$m] = $(if ($hn.ContainsKey($m)) { $hn[$m] } else { 0 }) + $v
}
$paquetes.indice.conect['es'] = $conectNac

# frontur[ccaa][tipo_visitante][pais][AAAA-MM] = visitantes. En el índice, total nacional (suma de CCAA).
$fronturNac = @{}
foreach ($r in (Read-Csv 'fact_frontur.csv')) {
    $m = $r.fecha.Substring(0, 7); $v = Get-Num $r.visitantes
    $h = Get-Or-Add (Get-Or-Add (Get-Or-Add $paquetes[$r.territorio_id].frontur $r.territorio_id) $r.tipo_visitante) $r.pais_residencia
    $h[$m] = $v
    $hn = Get-Or-Add (Get-Or-Add $fronturNac $r.tipo_visitante) $r.pais_residencia
    $hn[$m] = $(if ($hn.ContainsKey($m)) { $hn[$m] } else { 0 }) + $v
}
$paquetes.indice.frontur['es'] = $fronturNac

# cruceros[puerto][indicador][AAAA-MM] = valor (todos en el índice: son pocos datos)
$cruceros = @{}
$rutaCruceros = Join-Path $Modelo 'fact_cruceros.csv'
if (Test-Path $rutaCruceros) {
    foreach ($r in (Read-Csv 'fact_cruceros.csv')) {
        (Get-Or-Add (Get-Or-Add $cruceros $r.territorio_id) $r.indicador_id)[$r.fecha.Substring(0, 7)] = Get-Num $r.valor
    }
}

# Escritura
$dirReg = Join-Path $Destino 'regiones'
New-Item -ItemType Directory -Force -Path $dirReg | Out-Null
Get-ChildItem $dirReg -Filter *.js -ErrorAction SilentlyContinue | Remove-Item -Force
# Carpeta de la versión anterior (sólo España)
Remove-Item (Join-Path $Destino 'ccaa') -Recurse -Force -ErrorAction SilentlyContinue

$ficheros = [ordered]@{}
foreach ($id in ($regionId.Values | Sort-Object)) {
    $nombre = "$id.js"
    $bytes = Save-Js (Join-Path $dirReg $nombre) "window.OBSERVATORIO_CARGA('$id'," $paquetes[$id] ");`n"
    $ficheros[$id] = "data/regiones/$nombre"
    Write-Host ("  regiones/{0,-36} {1,6:N0} KB" -f $nombre, ($bytes / 1KB))
}

$meta = Get-Content (Join-Path $Modelo 'metadatos.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$indice = [ordered]@{
    generado    = (Get-Date).ToString('s')
    actualizado = $meta.actualizado
    fuentes     = $meta.fuentes
    paises      = $paises
    territorios = @($territorios)
    indicadores = $indicadores
    ficheros    = $ficheros
    aloj        = $paquetes.indice.aloj
    aereo       = $paquetes.indice.aereo
    conect      = $paquetes.indice.conect
    frontur     = $paquetes.indice.frontur
    cruceros    = $cruceros
}
$bytes = Save-Js (Join-Path $Destino 'observatorio.js') 'window.OBSERVATORIO = ' $indice ";`n"
Write-Host ("  {0,-45} {1,6:N0} KB   ({2:0} s)" -f 'observatorio.js', ($bytes / 1KB), $reloj.Elapsed.TotalSeconds)
