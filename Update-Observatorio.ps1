<#
.SYNOPSIS
  Descarga y normaliza los datos del observatorio turístico (todas las comunidades autónomas de España)
  en un modelo en estrella listo para Power BI y para el portal web.

.DESCRIPTION
  Fuente: API abierta de Dataestur (SEGITTUR), que republica:
    - INE: Encuestas de ocupación en hoteles, apartamentos, campings, turismo rural y albergues.
    - AENA: pasajeros por aeropuerto.
    - Conectividad aérea: asientos programados por destino y país de origen.
    - INE Frontur: llegadas de visitantes internacionales por CCAA de destino.

  El ámbito (toda España o sólo algunas comunidades) se define en config/fuentes.psd1.

  Salida (CSV UTF-8, separador ',', decimal '.', fechas ISO):
    data/raw/*.csv                     Copia tal cual de cada descarga (auditoría).
    data/model/fact_alojamiento.csv    Ocupación y oferta por tipo de alojamiento, territorio, residencia y mes.
    data/model/fact_aereo.csv          Pasajeros AENA por aeropuerto y mes.
    data/model/fact_conectividad.csv   Asientos programados por aeropuerto, origen y mes.
    data/model/fact_frontur.csv        Visitantes internacionales por CCAA, país y mes.
    data/model/dim_territorio.csv      Jerarquía País > CCAA > Provincia > Zona / Punto turístico / Aeropuerto.
    data/model/dim_indicador.csv       Catálogo de indicadores (unidad y forma de agregarlos).
    data/model/dim_fecha.csv           Calendario mensual.
    data/model/metadatos.json          Fecha de actualización, filas y último mes disponible por fuente.
  Y al final genera los datos del portal (portal/data/) con Export-PortalData.ps1.

.EXAMPLE
  .\Update-Observatorio.ps1
.EXAMPLE
  .\Update-Observatorio.ps1 -DesdeAnio 2023 -HastaAnio 2026
#>
[CmdletBinding()]
param(
    [int]$DesdeAnio = 2024,
    [int]$HastaAnio = 2026,
    [string]$Salida,
    # Reutiliza las descargas de España ya guardadas en data/raw en lugar de volver a pedirlas a Dataestur
    # (útil para regenerar el modelo tras cambiar la configuración o añadir otro país).
    [switch]$ReutilizarDescargas
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
# En Windows PowerShell 5.1 $PSScriptRoot no está disponible en los valores por defecto del param().
if (-not $Salida) { $Salida = Join-Path $PSScriptRoot 'data' }
Import-Module (Join-Path $PSScriptRoot 'src\Dataestur.psm1') -Force
$cfg = Import-PowerShellDataFile (Join-Path $PSScriptRoot 'config\fuentes.psd1')

$rawDir   = Join-Path $Salida 'raw'
$modelDir = Join-Path $Salida 'model'
New-Item -ItemType Directory -Force -Path $rawDir, $modelDir | Out-Null

$inv = [Globalization.CultureInfo]::InvariantCulture
$rango = @{ 'desde (año)' = $DesdeAnio; 'desde (mes)' = 1; 'hasta (año)' = $HastaAnio; 'hasta (mes)' = 12 }
$reloj = [Diagnostics.Stopwatch]::StartNew()

# ---------------------------------------------------------------- normalización
function Get-Key([string]$s) {
    if ($null -eq $s) { return '' }
    $n = $s.Normalize([Text.NormalizationForm]::FormD)
    $sb = New-Object Text.StringBuilder
    foreach ($ch in $n.ToCharArray()) {
        if ([Globalization.CharUnicodeInfo]::GetUnicodeCategory($ch) -ne [Globalization.UnicodeCategory]::NonSpacingMark) { [void]$sb.Append($ch) }
    }
    return (($sb.ToString().ToLowerInvariant() -replace '\s+', ' ').Trim())
}
function Get-Slug([string]$s) { ((Get-Key $s) -replace '[^a-z0-9]+', '-').Trim('-') }

$todoEspana = $cfg.Ambito -contains '*'
$nacionalNombre = 'España'

# Alias de provincia (clave normalizada) -> nombre canónico
$provAlias = @{}
foreach ($p in $cfg.Provincias.Keys) {
    $provAlias[(Get-Key $p)] = $p
    foreach ($a in $cfg.Provincias[$p].Alias) { $provAlias[(Get-Key $a)] = $p }
}
$avisos = New-Object 'System.Collections.Generic.HashSet[string]'
function Write-Aviso([string]$m) { if ($avisos.Add($m)) { Write-Warning $m } }

function Resolve-Ccaa([string]$s, [switch]$Silencioso) {
    $k = Get-Key $s
    if ($k -eq '' -or $k -eq 'desconocido') { return $null }   # zonas del Pirineo: la CCAA se deduce de la provincia
    if ($k -match 'total nacional|^espana$|^nacional$') { return $nacionalNombre }
    foreach ($c in $cfg.CCAA.Keys) { if ($k -match $cfg.CCAA[$c]) { return $c } }
    if (-not $Silencioso) { Write-Aviso "CCAA no reconocida: '$s'" }
    return $null
}
function Resolve-Provincia([string]$s) {
    $k = Get-Key $s
    if ($k -match 'total nacional') { return $null }
    if ($provAlias.ContainsKey($k)) { return $provAlias[$k] }
    Write-Aviso "Provincia no reconocida: '$s'"
    return $null
}
function Test-Ambito([string]$ccaa) {
    if ($ccaa -eq $nacionalNombre) { return [bool]$cfg.IncluirTotalNacional }
    return ($todoEspana -or ($cfg.Ambito -contains $ccaa))
}

function ConvertTo-Number($v) {
    if ($null -eq $v) { return $null }
    $s = ([string]$v).Trim()
    if ($s -eq '' -or $s -eq '.' -or $s -eq '-') { return $null }
    if ($s.Contains(',') -and -not $s.Contains('.')) { $s = $s.Replace(',', '.') }
    $d = 0.0
    if ([double]::TryParse($s, [Globalization.NumberStyles]::Float, $inv, [ref]$d)) { return $d }
    return $null
}
function Format-Number($d) { if ($null -eq $d) { '' } else { ([double]$d).ToString('0.####', $inv) } }
function Get-Fecha($anio, $mes) { '{0:0000}-{1:00}-01' -f [int]$anio, [int]$mes }
# Residencia genérica para todos los países: residentes en el país / no residentes.
function Get-Residencia([string]$s) {
    switch -Regex ($s) { 'Extranjero|^No residentes' { 'No residentes'; break } 'España|^Residentes' { 'Residentes'; break } default { 'Total' } }
}
function Export-Utf8Csv($rows, [string]$path) {
    # UTF-8 con BOM: Power BI y Excel detectan bien la codificación.
    $lines = @($rows | ConvertTo-Csv -NoTypeInformation)
    [IO.File]::WriteAllLines($path, [string[]]$lines, (New-Object Text.UTF8Encoding($true)))
}

# ---------------------------------------------------------------- territorios
# Niveles: País > Región (CCAA en España, estado en México) > Provincia > Zona / Punto turístico / Aeropuerto.
$territorios = [ordered]@{}
$ordenNivel = @{ 'País' = 0; 'Región' = 1; 'Provincia' = 2; 'Zona turística' = 3; 'Punto turístico' = 4; 'Aeropuerto' = 5; 'Puerto' = 6 }
function Add-Territorio([string]$nivel, [string]$nombre, [string]$provincia, [string]$region, [string[]]$provincias, [string]$id, [string]$pais = $nacionalNombre) {
    if (-not $id) {
        $prefijo = @{ 'Región' = 'ccaa'; 'Provincia' = 'prov'; 'Zona turística' = 'zona'; 'Punto turístico' = 'punto'; 'Aeropuerto' = 'aep'; 'Puerto' = 'puerto' }[$nivel]
        $id = "$prefijo-" + (Get-Slug $nombre)
    }
    if (-not $territorios.Contains($id)) {
        $territorios[$id] = [pscustomobject][ordered]@{
            territorio_id = $id; pais = $pais; nombre = $nombre; nivel = $nivel
            region = $region; provincia = $provincia
            provincias = (@($provincias) | Where-Object { $_ }) -join '|'
            orden_nivel = $ordenNivel[$nivel]
        }
    }
    return $id
}
function Get-TerritorioCcaa([string]$ccaa) {
    if ($ccaa -eq $nacionalNombre) { return Add-Territorio 'País' $nacionalNombre $null $null @() $cfg.Paises[$nacionalNombre].Id }
    return Add-Territorio 'Región' $ccaa $null $ccaa @() $null
}
function Get-TerritorioProvincia([string]$prov) {
    return Add-Territorio 'Provincia' $prov $prov $cfg.Provincias[$prov].CCAA @($prov) $null
}
function Get-ProvinciasZona([string]$nombre, [string]$ccaa) {
    $k = Get-Key $nombre
    foreach ($patron in $cfg.Zonas.Keys) { if ($k -match $patron) { return @($cfg.Zonas[$patron]) } }
    if (-not $ccaa) { return @() }
    $provsCcaa = @($cfg.Provincias.Keys | Where-Object { $cfg.Provincias[$_].CCAA -eq $ccaa })
    if ($provsCcaa.Count -eq 1) { return $provsCcaa }
    Write-Aviso "Zona sin provincia asignada (se mostrará en toda $ccaa): '$nombre'"
    return @()
}

[void](Add-Territorio 'País' $nacionalNombre $null $null @() $cfg.Paises[$nacionalNombre].Id)
foreach ($c in $cfg.CCAA.Keys) { if (Test-Ambito $c) { [void](Get-TerritorioCcaa $c) } }
foreach ($p in $cfg.Provincias.Keys) { if (Test-Ambito $cfg.Provincias[$p].CCAA) { [void](Get-TerritorioProvincia $p) } }

# ---------------------------------------------------------------- metadatos
$metadatos = [ordered]@{ actualizado = (Get-Date).ToString('s'); periodo = "$DesdeAnio-01 a $HastaAnio-12"; ambito = $(if ($todoEspana) { 'España' } else { $cfg.Ambito -join ', ' }); fuentes = [ordered]@{} }
function Add-Metadato([string]$endpoint, $rows, [string]$colAnio = 'AÑO', [string]$colMes = 'MES') {
    $ultimo = $null; $n = 0
    foreach ($r in $rows) {
        $n++
        $f = Get-Fecha $r.$colAnio $r.$colMes
        if ($null -eq $ultimo -or [string]::CompareOrdinal($f, $ultimo) -gt 0) { $ultimo = $f }
    }
    $metadatos.fuentes[$endpoint] = [ordered]@{ filas = $n; ultimo_mes = $(if ($ultimo) { $ultimo.Substring(0, 7) } else { $null }) }
}

function Get-Guardado([string]$nombre) {
    # Descarga anterior guardada en data/raw (sólo con -ReutilizarDescargas)
    $ruta = Join-Path $rawDir "$nombre.csv"
    if (-not $ReutilizarDescargas -or -not (Test-Path $ruta)) { return $null }
    $texto = [IO.File]::ReadAllText($ruta, [Text.Encoding]::UTF8).TrimStart([char]0xFEFF)
    $rows = @(ConvertTo-ObjetosTabla ([ObservatorioTabla]::LeerCsv($texto, [char]',')))
    Write-Host ("  {0,-34} {1,7} filas  (reutilizado de data/raw)" -f $nombre, $rows.Count)
    return , $rows
}

function Get-Dataset([string]$endpoint, [hashtable]$extra = @{}) {
    $guardado = Get-Guardado $endpoint
    if ($null -ne $guardado) { return , $guardado }
    $q = $rango.Clone()
    foreach ($k in $extra.Keys) { $q[$k] = $extra[$k] }
    $t = [Diagnostics.Stopwatch]::StartNew()
    $rows = @(Invoke-DataesturDownload -Endpoint $endpoint -Query $q)
    Write-Host ("  {0,-34} {1,7} filas  {2,4:0}s" -f $endpoint, $rows.Count, $t.Elapsed.TotalSeconds)
    return , $rows
}

# ---------------------------------------------------------------- alojamiento
Write-Host 'Ocupación en alojamientos turísticos (INE)...'
$factAloj = New-Object System.Collections.Generic.List[object]
$indPorColumna = @{}
foreach ($i in $cfg.Indicadores) { $indPorColumna[$i.Columna] = $i }

foreach ($ds in $cfg.Alojamiento) {
    $extra = if ($ds.Param) { @{ $ds.Param = 'Todos' } } else { @{} }
    $rows = Get-Dataset $ds.Endpoint $extra
    $fuente = "INE vía Dataestur ($($ds.Endpoint))"
    $conservadas = New-Object System.Collections.Generic.List[object]

    foreach ($r in $rows) {
        $props = $r.PSObject.Properties.Name
        $tid = $null
        switch ($ds.Nivel) {
            'CCAA' {
                $ccaa = Resolve-Ccaa $r.CCAA
                if ($ccaa -and (Test-Ambito $ccaa)) { $tid = Get-TerritorioCcaa $ccaa }
            }
            'Provincia' {
                $prov = Resolve-Provincia $r.PROVINCIA
                if ($prov -and (Test-Ambito $cfg.Provincias[$prov].CCAA)) { $tid = Get-TerritorioProvincia $prov }
            }
            'Zona turística' {
                # Formatos: "Costa Verde, Asturias (Principado De)", "Cataluña: Costa Barcelona 2026",
                # "Pirineo Aragonés", "Sierra Nevada, Parque Nacional"...
                $nombre = (($r.ZONA_TURISTICA -replace '\s+', ' ').Trim() -replace '^[^:,]+:\s*', '')
                $ccaa = if ($props -contains 'CCAA') { Resolve-Ccaa $r.CCAA -Silencioso } else { $null }
                if ($nombre -match '^(.*),\s*(Parque (?:Natural|Nacional))$') {
                    $base = $Matches[1].Trim()
                    $nombre = $base.Substring(0, 1).ToUpperInvariant() + $base.Substring(1) + " ($($Matches[2]))"
                }
                elseif ($nombre -match '^(.*),\s*([^,]+)$') {
                    $sufijo = Resolve-Ccaa $Matches[2] -Silencioso
                    if ($sufijo) { $nombre = $Matches[1].Trim(); if (-not $ccaa) { $ccaa = $sufijo } }
                }
                if (-not $ccaa -or $ccaa -eq $nacionalNombre) {
                    # Sin CCAA fiable (p. ej. "Pirineus" llega como 'Desconocido'): se deduce de la provincia.
                    $pz = @(Get-ProvinciasZona $nombre '')
                    if ($pz.Count) { $ccaa = $cfg.Provincias[$pz[0]].CCAA }
                }
                if (-not $ccaa) { Write-Aviso "Zona sin comunidad: '$($r.ZONA_TURISTICA)'" }
                if ($ccaa -and (Test-Ambito $ccaa)) {
                    $tid = Add-Territorio 'Zona turística' $nombre $null $ccaa (Get-ProvinciasZona $nombre $ccaa) ("zona-" + (Get-Slug "$nombre $ccaa"))
                }
            }
            'Punto turístico' {
                $prov = Resolve-Provincia $r.PROVINCIA
                if ($prov -and $r.PUNTO_TURISTICO -notmatch 'Total Nacional' -and (Test-Ambito $cfg.Provincias[$prov].CCAA)) {
                    $tid = Add-Territorio 'Punto turístico' $r.PUNTO_TURISTICO $prov $cfg.Provincias[$prov].CCAA @($prov) ("punto-" + (Get-Slug "$($r.PUNTO_TURISTICO) $prov"))
                }
            }
        }
        if (-not $tid) { continue }
        $conservadas.Add($r)

        $residencia = Get-Residencia $r.LUGAR_RESIDENCIA
        $fecha = Get-Fecha $r.'AÑO' $r.MES
        foreach ($col in $props) {
            if (-not $indPorColumna.ContainsKey($col)) { continue }
            $ind = $indPorColumna[$col]
            if ($ind.Solo_Total -and $residencia -ne 'Total') { continue }
            $valor = ConvertTo-Number $r.$col
            # El INE publica '.' (no disponible / secreto estadístico); Dataestur lo convierte en 0 o vacío.
            if ($null -eq $valor -or $valor -eq 0) { continue }
            $factAloj.Add([pscustomobject][ordered]@{
                fecha = $fecha; tipo_alojamiento = $ds.Tipo; nivel = $territorios[$tid].nivel
                territorio_id = $tid; residencia = $residencia; indicador_id = $ind.Id
                valor = Format-Number $valor; fuente = $fuente
            })
        }
    }
    Export-Utf8Csv $conservadas (Join-Path $rawDir "$($ds.Endpoint).csv")
    Add-Metadato $ds.Endpoint $conservadas
}

# ---------------------------------------------------------------- aeropuertos
function Get-TerritorioAeropuerto([string]$id, [string]$nombre, [string]$prov) {
    return Add-Territorio 'Aeropuerto' $nombre $prov $cfg.Provincias[$prov].CCAA @($prov) $id
}

Write-Host 'Pasajeros AENA...'
$factAereo = New-Object System.Collections.Generic.List[object]
# Con 'Todos' la API devuelve el total de la red, sin desglose: se pide aeropuerto a aeropuerto.
$rows = Get-Guardado 'AENA_DESTINOS_DL'
if ($null -eq $rows) {
    $rows = New-Object System.Collections.Generic.List[object]
    $t = [Diagnostics.Stopwatch]::StartNew()
    foreach ($nombreAena in $cfg.Aeropuertos.Keys) {
        if (-not (Test-Ambito $cfg.Provincias[$cfg.Aeropuertos[$nombreAena].Provincia].CCAA)) { continue }
        $q = $rango.Clone(); $q['Aeropuerto AENA'] = $nombreAena
        foreach ($r in @(Invoke-DataesturDownload -Endpoint 'AENA_DESTINOS_DL' -Query $q)) { $rows.Add($r) }
    }
    Write-Host ("  {0,-34} {1,7} filas  {2,4:0}s" -f 'AENA_DESTINOS_DL (por aeropuerto)', $rows.Count, $t.Elapsed.TotalSeconds)
}
$conservadas = New-Object System.Collections.Generic.List[object]
foreach ($r in $rows) {
    $a = $cfg.Aeropuertos[$r.AEROPUERTO]
    if (-not $a) { Write-Aviso "Aeropuerto no configurado: '$($r.AEROPUERTO)'"; continue }
    if (-not (Test-Ambito $cfg.Provincias[$a.Provincia].CCAA)) { continue }
    $v = ConvertTo-Number $r.PASAJEROS_POR_DESTINO
    if ($null -eq $v) { continue }
    $conservadas.Add($r)
    $tid = Get-TerritorioAeropuerto ('aep-' + $a.Iata.ToLowerInvariant()) "$($a.Nombre) ($($a.Iata))" $a.Provincia
    $factAereo.Add([pscustomobject][ordered]@{
        fecha = Get-Fecha $r.'AÑO' $r.MES; territorio_id = $tid; indicador_id = 'pasajeros'
        valor = Format-Number $v; fuente = 'AENA vía Dataestur (AENA_DESTINOS_DL)'
    })
}
Export-Utf8Csv $conservadas (Join-Path $rawDir 'AENA_DESTINOS_DL.csv')
Add-Metadato 'AENA_DESTINOS_DL' $conservadas

# ---------------------------------------------------------------- conectividad aérea
Write-Host 'Conectividad aérea (asientos programados)...'
$porCiudad = @{}
foreach ($k in $cfg.Aeropuertos.Keys) {
    $a = $cfg.Aeropuertos[$k]
    if ($a.Conectividad) { $porCiudad[$a.Conectividad] = @{ Id = 'aep-' + $a.Iata.ToLowerInvariant(); Nombre = "$($a.Nombre) ($($a.Iata))"; Provincia = $a.Provincia } }
}
foreach ($k in $cfg.ConectividadSinAena.Keys) { $porCiudad[$k] = $cfg.ConectividadSinAena[$k] }

$factConect = New-Object System.Collections.Generic.List[object]
$conservadas = New-Object System.Collections.Generic.List[object]
# El endpoint devuelve toda España aunque se le pida una ciudad: se pide año a año y se filtra en local.
$guardadoConect = Get-Guardado 'CONECTIVIDAD_AEREA_CAPACIDAD_DL'
$aniosConect = if ($null -ne $guardadoConect) { @(0) } else { $DesdeAnio..$HastaAnio }
foreach ($y in $aniosConect) {
    if ($null -ne $guardadoConect) { $rowsY = $guardadoConect }
    else {
        $q = @{ 'desde (año)' = $y; 'desde (mes)' = 1; 'hasta (año)' = $y; 'hasta (mes)' = 12 }
        $t = [Diagnostics.Stopwatch]::StartNew()
        $rowsY = @(Invoke-DataesturDownload -Endpoint 'CONECTIVIDAD_AEREA_CAPACIDAD_DL' -Query $q)
        Write-Host ("  {0,-34} {1,7} filas  {2,4:0}s  [{3}]" -f 'CONECTIVIDAD_AEREA_CAPACIDAD_DL', $rowsY.Count, $t.Elapsed.TotalSeconds, $y)
    }
    foreach ($r in $rowsY) {
        if ($r.CIUDAD_DESTINO -match 'todas') { continue }
        $a = $porCiudad[$r.CIUDAD_DESTINO]
        if (-not $a) { Write-Aviso "Destino de conectividad no configurado: '$($r.CIUDAD_DESTINO)'"; continue }
        if (-not (Test-Ambito $cfg.Provincias[$a.Provincia].CCAA)) { continue }
        $conservadas.Add($r)
        $tid = Get-TerritorioAeropuerto $a.Id $a.Nombre $a.Provincia
        $factConect.Add([pscustomobject][ordered]@{
            fecha = Get-Fecha $r.'AÑO' $r.MES; territorio_id = $tid
            tipo_origen = $r.TIPO_ORIGEN; pais_origen = $r.PAIS_ORIGEN
            asientos = Format-Number (ConvertTo-Number $r.ASIENTOS)
            distancia_media_km = Format-Number (ConvertTo-Number $r.DISTANCIA_MEDIA)
            fuente = 'Dataestur (CONECTIVIDAD_AEREA_CAPACIDAD_DL)'
        })
    }
}
Export-Utf8Csv $conservadas (Join-Path $rawDir 'CONECTIVIDAD_AEREA_CAPACIDAD_DL.csv')
Add-Metadato 'CONECTIVIDAD_AEREA_CAPACIDAD_DL' $conservadas

# ---------------------------------------------------------------- Frontur
Write-Host 'Frontur (visitantes internacionales)...'
$factFrontur = New-Object System.Collections.Generic.List[object]
$rows = Get-Dataset 'FRONTUR_DL' @{ 'CCAA de destino' = 'Todos' }
$conservadas = New-Object System.Collections.Generic.List[object]
foreach ($r in $rows) {
    if ($r.CCAA_DESTINO -match 'Tr.nsito') { continue }
    $ccaa = Resolve-Ccaa $r.CCAA_DESTINO
    if (-not $ccaa -or $ccaa -eq $nacionalNombre -or -not (Test-Ambito $ccaa)) { continue }
    $v = ConvertTo-Number $r.VISITANTES
    if ($null -eq $v) { continue }
    $conservadas.Add($r)
    $factFrontur.Add([pscustomobject][ordered]@{
        fecha = Get-Fecha $r.'AÑO' $r.MES; territorio_id = Get-TerritorioCcaa $ccaa
        pais_residencia = $r.PAIS_RESIDENCIA; tipo_visitante = $r.TIPO_VISITANTE
        visitantes = Format-Number $v; fuente = 'INE Frontur vía Dataestur (FRONTUR_DL)'
    })
}
Export-Utf8Csv $conservadas (Join-Path $rawDir 'FRONTUR_DL.csv')
Add-Metadato 'FRONTUR_DL' $conservadas

# ---------------------------------------------------------------- Cruceros: puertos de España
Write-Host 'Cruceros por autoridad portuaria (Puertos del Estado)...'
$factCruceros = New-Object System.Collections.Generic.List[object]
# Con 'Todos' la API devuelve sólo el total nacional: se pide autoridad portuaria a autoridad portuaria
# (la lista sale de la especificación de la API).
$rows = Get-Guardado 'PUERTOS_DL'
if ($null -eq $rows) {
    $spec = Get-DataesturSpec
    $par = @($spec.paths.'/PUERTOS_DL'.get.parameters | Where-Object { $_.name -eq 'Autoridad portuaria' })[0]
    $esquema = $par.schema
    $enum = @()
    if ($esquema.PSObject.Properties.Name -contains 'enum') { $enum += @($esquema.enum) }
    if ($esquema.PSObject.Properties.Name -contains 'items' -and $esquema.items.PSObject.Properties.Name -contains 'enum') { $enum += @($esquema.items.enum) }
    $valores = @($enum | Where-Object { $_ -and $_ -notmatch '^(Todos|Total)' })
    $rows = New-Object System.Collections.Generic.List[object]
    $t = [Diagnostics.Stopwatch]::StartNew()
    foreach ($v in $valores) {
        $q = $rango.Clone(); $q['Autoridad portuaria'] = $v
        foreach ($r in @(Invoke-DataesturDownload -Endpoint 'PUERTOS_DL' -Query $q)) { $rows.Add($r) }
    }
    Write-Host ("  {0,-34} {1,7} filas  {2,4:0}s" -f "PUERTOS_DL ($($valores.Count) puertos)", $rows.Count, $t.Elapsed.TotalSeconds)
}
$conservadas = New-Object System.Collections.Generic.List[object]
foreach ($r in $rows) {
    $k = Get-Key $r.AUT_PORTUARIA
    $prov = $null
    foreach ($patron in $cfg.Puertos.Keys) { if ($k -match $patron) { $prov = $cfg.Puertos[$patron]; break } }
    if (-not $prov) { Write-Aviso "Autoridad portuaria no configurada: '$($r.AUT_PORTUARIA)'"; continue }
    if (-not (Test-Ambito $cfg.Provincias[$prov].CCAA)) { continue }
    $conservadas.Add($r)
    # "BAHÍA DE CÁDIZ" -> "Bahía de Cádiz"
    $nombre = (Get-Culture).TextInfo.ToTitleCase($r.AUT_PORTUARIA.ToLowerInvariant())
    $nombre = [regex]::Replace($nombre, '(?<=\s)(De|Del|Y)(?=\s)', { param($m) $m.Value.ToLowerInvariant() })
    $tid = Add-Territorio 'Puerto' "Puerto de $nombre" $prov $cfg.Provincias[$prov].CCAA @($prov) ("puerto-es-" + (Get-Slug $r.AUT_PORTUARIA))
    $fecha = Get-Fecha $r.'AÑO' $r.MES
    foreach ($par in @(@('cruceristas', $r.PASAJEROS_CRUCERO), @('escalas_cruceros', $r.CRUCEROS))) {
        $v = ConvertTo-Number $par[1]
        if ($null -eq $v) { continue }   # aquí 0 es un dato real: ese mes no hubo cruceros
        $factCruceros.Add([pscustomobject][ordered]@{
            fecha = $fecha; territorio_id = $tid; indicador_id = $par[0]
            valor = Format-Number $v; fuente = 'Puertos del Estado vía Dataestur (PUERTOS_DL)'
        })
    }
}
Export-Utf8Csv $conservadas (Join-Path $rawDir 'PUERTOS_DL.csv')
Add-Metadato 'PUERTOS_DL' $conservadas

# ---------------------------------------------------------------- México (DataTur)
# Fichero descargado a mano (el servidor de México bloquea descargas automáticas): ver data/manual/mexico/LEEME.txt
$anioMinModelo = $DesdeAnio
$mx = $cfg.Mexico
if ($mx) {
    $ficheroMx = Join-Path $PSScriptRoot $mx.Fichero
    if (-not (Test-Path $ficheroMx)) {
        Write-Aviso "No está el fichero de DataTur ($($mx.Fichero)): México no se carga."
    }
    else {
        Write-Host 'México: ocupación hotelera DataTur...'
        $paisMx = 'México'
        $desdeMx = $DesdeAnio - $(if ($mx.IncluirAnioAnterior) { 1 } else { 0 })
        $anioMinModelo = [Math]::Min($anioMinModelo, $desdeMx)
        $centrosPorClave = @{}
        foreach ($c in $mx.Centros.Keys) { $centrosPorClave[(Get-Key $c)] = $c }

        # Columnas: anio, mes, tipo_centro, subtipo_centro, centro, categoria, cuartos_disponibles,
        # cuartos_ocupados_(no_)residentes, llegada_turistas_(no_)residentes, turistas_noche_(no_)residentes
        $texto = [IO.File]::ReadAllText($ficheroMx, [Text.Encoding]::UTF8).TrimStart([char]0xFEFF)
        $sep = if ($texto.Substring(0, [Math]::Min(500, $texto.Length)).Contains("`t")) { [char]"`t" } else { [char]',' }
        $tabla = [ObservatorioTabla]::LeerCsv($texto, $sep)
        $rowsMx = @(ConvertTo-ObjetosTabla $tabla)

        # Suma de todas las categorías (estrellas) por centro y mes
        $agg = @{}
        $conservadas = New-Object System.Collections.Generic.List[object]
        foreach ($r in $rowsMx) {
            $centro = $centrosPorClave[(Get-Key $r.centro)]
            if (-not $centro) { continue }
            $y = [int]$r.anio
            if ($y -lt $desdeMx -or $y -gt $HastaAnio) { continue }
            $conservadas.Add($r)
            $k = "$centro|$(Get-Fecha $y $r.mes)"
            if (-not $agg.ContainsKey($k)) { $agg[$k] = @{ disp = 0.0; ocR = 0.0; ocN = 0.0; llR = 0.0; llN = 0.0; tnR = 0.0; tnN = 0.0 } }
            $a = $agg[$k]
            $a.disp += [double](ConvertTo-Number $r.cuartos_disponibles)
            $a.ocR += [double](ConvertTo-Number $r.cuartos_ocupados_residentes)
            $a.ocN += [double](ConvertTo-Number $r.cuartos_ocupados_no_residentes)
            $a.llR += [double](ConvertTo-Number $r.llegada_turistas_residentes)
            $a.llN += [double](ConvertTo-Number $r.llegada_turistas_no_residentes)
            $a.tnR += [double](ConvertTo-Number $r.turistas_noche_residentes)
            $a.tnN += [double](ConvertTo-Number $r.turistas_noche_no_residentes)
        }
        Export-Utf8Csv $conservadas (Join-Path $rawDir 'DATATUR_70_CENTROS.csv')
        Add-Metadato 'DATATUR_70_CENTROS' $conservadas 'anio' 'mes'

        $idPais = Add-Territorio 'País' $paisMx $null $null @() $cfg.Paises[$paisMx].Id $paisMx
        $fuenteMx = 'DataTur (SECTUR) vía datos.gob.mx'
        foreach ($k in $agg.Keys) {
            $centro, $fecha = $k -split '\|'
            $estado = $mx.Centros[$centro]
            [void](Add-Territorio 'Región' $estado $null $estado @() ("$($cfg.Paises[$paisMx].PrefijoRegion)-" + (Get-Slug $estado)) $paisMx)
            $tid = Add-Territorio 'Punto turístico' $centro $null $estado @() ("punto-$($cfg.Paises[$paisMx].Id)-" + (Get-Slug $centro)) $paisMx
            $a = $agg[$k]
            $dias = [DateTime]::DaysInMonth([int]$fecha.Substring(0, 4), [int]$fecha.Substring(5, 2))
            # (la coma inicial evita que PowerShell aplane la lista de listas)
            $vals = @(
                , @('Total', 'viajeros', ($a.llR + $a.llN))
                , @('Residentes', 'viajeros', $a.llR)
                , @('No residentes', 'viajeros', $a.llN)
                , @('Total', 'pernoctaciones', ($a.tnR + $a.tnN))
                , @('Residentes', 'pernoctaciones', $a.tnR)
                , @('No residentes', 'pernoctaciones', $a.tnN)
                , @('Total', 'estancia_media', $(if ($a.llR + $a.llN) { ($a.tnR + $a.tnN) / ($a.llR + $a.llN) } else { $null }))
                # DataTur da cuartos-noche del mes: la oferta media diaria es disponibles / días del mes.
                , @('Total', 'habitaciones', $(if ($a.disp) { $a.disp / $dias } else { $null }))
                , @('Total', 'ocupacion_habitaciones', $(if ($a.disp) { 100 * ($a.ocR + $a.ocN) / $a.disp } else { $null }))
            )
            foreach ($v in $vals) {
                if ($null -eq $v[2] -or $v[2] -eq 0) { continue }
                $factAloj.Add([pscustomobject][ordered]@{
                    fecha = $fecha; tipo_alojamiento = 'Hotel'; nivel = 'Punto turístico'
                    territorio_id = $tid; residencia = $v[0]; indicador_id = $v[1]
                    valor = Format-Number $v[2]; fuente = $fuenteMx
                })
            }
        }
        Write-Host ("  {0,-34} {1,7} filas ({2} destinos)" -f 'DATATUR_70_CENTROS', $conservadas.Count, $mx.Centros.Count)
    }
}

# ---------------------------------------------------------------- República Dominicana (Banco Central)
function Read-Xls([string]$ruta, [string]$nombreHoja) {
    # Una hoja de un .xls antiguo (BIFF) como filas de texto, con el proveedor ACE OLEDB.
    # Sin -nombreHoja: la primera. Con él: la hoja de ese nombre (p. ej. '2024'); $null si no existe.
    $cn = New-Object System.Data.OleDb.OleDbConnection("Provider=Microsoft.ACE.OLEDB.12.0;Data Source=$ruta;Extended Properties='Excel 8.0;HDR=NO;IMEX=1'")
    $cn.Open()
    try {
        $hojas = @($cn.GetOleDbSchemaTable([System.Data.OleDb.OleDbSchemaGuid]::Tables, $null) |
                ForEach-Object { $_.TABLE_NAME } | Where-Object { $_ -notmatch 'Print_Area|FilterDatabase|Print_Titles' })
        $hoja = if ($nombreHoja) { $hojas | Where-Object { $_.Trim("'") -eq "$nombreHoja`$" } | Select-Object -First 1 } else { $hojas[0] }
        if (-not $hoja) { return $null }
        $da = New-Object System.Data.OleDb.OleDbDataAdapter("SELECT * FROM [$hoja]", $cn)
        $dt = New-Object System.Data.DataTable
        [void]$da.Fill($dt)
        $filas = New-Object 'System.Collections.Generic.List[string[]]'
        foreach ($r in $dt.Rows) { $filas.Add([string[]]@($r.ItemArray | ForEach-Object { ("$_" -replace '\s+', ' ').Trim() })) }
        return , $filas
    } finally { $cn.Close() }
}
function Get-Clave([string]$s) { ((Get-Key $s) -replace '[^a-z0-9 ]', ' ' -replace '\s+', ' ').Trim() }
function ConvertFrom-NumeroDo([string]$s) {
    # "9.882.365" (miles con punto) / "83,3" (decimal con coma) / "-" (sin dato)
    $s = $s.Trim()
    if ($s -eq '' -or $s -match '^[-–—.]+$') { return $null }
    if ($s -match '^-?[\d.]+,\d+$') { $s = $s.Replace('.', '').Replace(',', '.') }
    elseif ($s -match '^-?\d{1,3}(\.\d{3})+$') { $s = $s.Replace('.', '') }
    return ConvertTo-Number $s
}

$do = $cfg.RepublicaDominicana
if ($do) {
    Write-Host 'República Dominicana: Banco Central...'
    $paisDo = 'República Dominicana'
    $meses = @{ enero = 1; febrero = 2; marzo = 3; abril = 4; mayo = 5; junio = 6; julio = 7; agosto = 8; septiembre = 9; setiembre = 9; octubre = 10; noviembre = 11; diciembre = 12 }
    $desdeDo = $DesdeAnio - $(if ($do.IncluirAnioAnterior) { 1 } else { 0 })
    $anioMinModelo = [Math]::Min($anioMinModelo, $desdeDo)
    $dirBcrd = Join-Path $rawDir 'bcrd'
    New-Item -ItemType Directory -Force -Path $dirBcrd | Out-Null
    $hayAce = [bool]((New-Object System.Data.OleDb.OleDbEnumerator).GetElements() | Where-Object { $_.SOURCES_NAME -match '^Microsoft\.ACE\.OLEDB' })
    if (-not $hayAce) { Write-Aviso 'Falta el proveedor Microsoft ACE OLEDB para leer los .xls del Banco Central: República Dominicana no se carga.' }
    else {
        $idPaisDo = Add-Territorio 'País' $paisDo $null $null @() $cfg.Paises[$paisDo].Id $paisDo
        $fuenteDo = 'Banco Central de la República Dominicana'
        function Get-FicheroBcrd([string]$nombre) {
            $ruta = Join-Path $dirBcrd $nombre
            if ($ReutilizarDescargas -and (Test-Path $ruta)) { return $ruta }
            try {
                $wc = New-Object Net.WebClient
                $wc.Headers['User-Agent'] = 'observatorio-turistico/1.0 (PowerShell)'
                $wc.DownloadFile($do.UrlBase + $nombre, $ruta)
                return $ruta
            } catch { Write-Aviso "No se pudo descargar $nombre del Banco Central: $($_.Exception.Message)"; return $null }
        }
        $nOcup = 0; $nLleg = 0; $ultimoDo = $null

        for ($y = $desdeDo; $y -le $HastaAnio; $y++) {
            # --- Tasa de ocupación por zona (meses en filas, zonas en columnas)
            $ruta = Get-FicheroBcrd "turismo_ocupacion_$y.xls"
            if ($ruta) {
                $t = Read-Xls $ruta
                $iCab = -1
                for ($i = 0; $i -lt $t.Count; $i++) { if ($t[$i].Length -and (Get-Clave $t[$i][0]) -eq 'meses') { $iCab = $i; break } }
                if ($iCab -lt 0) { Write-Aviso "turismo_ocupacion_$y.xls: no se encuentra la cabecera 'Meses'" }
                else {
                    $cols = @{}   # índice de columna -> territorio
                    for ($j = 1; $j -lt $t[$iCab].Length; $j++) {
                        $k = Get-Clave $t[$iCab][$j]
                        if (-not $k) { continue }
                        if ($k -eq 'total') { $cols[$j] = $idPaisDo; continue }
                        $z = $null
                        foreach ($patron in $do.Zonas.Keys) { if ($k -match $patron) { $z = $do.Zonas[$patron]; break } }
                        if (-not $z) { Write-Aviso "Zona del Banco Central no configurada: '$($t[$iCab][$j])'"; continue }
                        $cols[$j] = Add-Territorio 'Zona turística' $z.Nombre $null $null $z.Provincias ("zona-do-" + (Get-Slug $z.Nombre)) $paisDo
                    }
                    for ($i = $iCab + 1; $i -lt $t.Count; $i++) {
                        $mes = $meses[(Get-Clave $t[$i][0])]
                        if (-not $mes) { continue }
                        $fecha = Get-Fecha $y $mes
                        foreach ($j in $cols.Keys) {
                            if ($j -ge $t[$i].Length) { continue }
                            $v = ConvertFrom-NumeroDo $t[$i][$j]
                            if ($null -eq $v -or $v -eq 0) { continue }
                            $factAloj.Add([pscustomobject][ordered]@{
                                fecha = $fecha; tipo_alojamiento = 'Hotel'; nivel = $territorios[$cols[$j]].nivel
                                territorio_id = $cols[$j]; residencia = 'Total'; indicador_id = 'ocupacion_habitaciones'
                                valor = Format-Number $v; fuente = "$fuenteDo (ASONAHORES)"
                            })
                            $nOcup++
                            if ($null -eq $ultimoDo -or [string]::CompareOrdinal($fecha, $ultimoDo) -gt 0) { $ultimoDo = $fecha }
                        }
                    }
                }
            }

            # --- Llegada de pasajeros por aeropuerto (bloque "TOTAL PASAJEROS"; meses en columnas)
            $ruta = Get-FicheroBcrd "lleg_total_$y.xls"
            if ($ruta) {
                $t = Read-Xls $ruta
                $iMes = -1
                for ($i = 0; $i -lt $t.Count; $i++) { if (@($t[$i] | Where-Object { (Get-Clave $_) -eq 'enero' }).Count) { $iMes = $i; break } }
                $iTot = -1
                for ($i = 0; $i -lt $t.Count; $i++) { if ($t[$i].Length -and (Get-Clave $t[$i][0]) -match '^total pasajeros') { $iTot = $i; break } }
                if ($iMes -lt 0 -or $iTot -lt 0) { Write-Aviso "lleg_total_$y.xls: estructura no reconocida" }
                else {
                    $colMes = @{}
                    for ($j = 0; $j -lt $t[$iMes].Length; $j++) { $m = $meses[(Get-Clave $t[$iMes][$j])]; if ($m) { $colMes[$j] = $m } }
                    for ($i = $iTot + 1; $i -lt $t.Count; $i++) {
                        $k = Get-Clave $t[$i][0]
                        if (-not $k) { break }   # fin del bloque de totales
                        $a = $null
                        foreach ($patron in $do.Aeropuertos.Keys) { if ($k -match $patron) { $a = $do.Aeropuertos[$patron]; break } }
                        if (-not $a) { Write-Aviso "Aeropuerto del Banco Central no configurado: '$($t[$i][0])'"; continue }
                        $tid = Add-Territorio 'Aeropuerto' "$($a.Nombre) ($($a.Iata))" $null $null @($a.Provincia) ('aep-' + $a.Iata.ToLowerInvariant()) $paisDo
                        foreach ($j in $colMes.Keys) {
                            if ($j -ge $t[$i].Length) { continue }
                            $v = ConvertFrom-NumeroDo $t[$i][$j]
                            if ($null -eq $v -or $v -eq 0) { continue }
                            $factAereo.Add([pscustomobject][ordered]@{
                                fecha = Get-Fecha $y $colMes[$j]; territorio_id = $tid; indicador_id = 'llegadas_pasajeros'
                                valor = Format-Number $v; fuente = "$fuenteDo (llegada de pasajeros vía aérea)"
                            })
                            $nLleg++
                        }
                    }
                }
            }
        }
        # --- Llegadas por vía marítima (cruceros): un fichero mensual del año en curso y otro histórico con
        # una hoja por año. El nombre del histórico cambia cada año (lleg_maritima_1994-2025.xls), así que
        # se busca en la página del Banco Central.
        $historico = $null
        if ($ReutilizarDescargas) { $historico = Get-ChildItem $dirBcrd -Filter 'lleg_maritima_1994-*.xls' -ErrorAction SilentlyContinue | Sort-Object Name | Select-Object -Last 1 -ExpandProperty Name }
        if (-not $historico) {
            try {
                $wc = New-Object Net.WebClient; $wc.Headers['User-Agent'] = 'observatorio-turistico/1.0 (PowerShell)'
                $pagina = $wc.DownloadString('https://www.bancentral.gov.do/a/CustomView/2537-sector-turismo')
                $historico = [regex]::Matches($pagina, 'lleg_maritima_1994-\d{4}\.xls') | ForEach-Object { $_.Value } | Sort-Object | Select-Object -Last 1
            } catch { Write-Aviso "No se pudo leer la página del Banco Central: $($_.Exception.Message)" }
        }
        $rutaHistorico = if ($historico) { Get-FicheroBcrd $historico } else { $null }
        $nMar = 0; $ultimoMar = $null
        for ($y = $desdeDo; $y -le $HastaAnio; $y++) {
            $t = $null
            if ($rutaHistorico) { $t = Read-Xls $rutaHistorico "$y" }
            if (-not $t) {
                $ruta = Get-FicheroBcrd "lleg_maritima_mensual_$y.xls"
                if ($ruta) { $t = Read-Xls $ruta }
            }
            if (-not $t) { continue }
            # Cabecera: fila con los meses (cada mes ocupa dos columnas: BUQUES y PASAJEROS)
            $iMes = -1
            for ($i = 0; $i -lt $t.Count; $i++) { if (@($t[$i] | Where-Object { (Get-Clave $_) -eq 'enero' }).Count) { $iMes = $i; break } }
            if ($iMes -lt 0) { Write-Aviso "Llegadas marítimas $y del Banco Central: estructura no reconocida"; continue }
            $colMes = @{}
            for ($j = 0; $j -lt $t[$iMes].Length; $j++) { $m = $meses[(Get-Clave $t[$iMes][$j])]; if ($m) { $colMes[$j] = $m } }
            # Último mes publicado: en el fichero del año en curso los meses futuros también llevan '-'.
            $ultimoMesFichero = 0
            for ($i = $iMes + 2; $i -lt $t.Count; $i++) {
                foreach ($j in $colMes.Keys) {
                    $v = if ($j + 1 -lt $t[$i].Length) { ConvertFrom-NumeroDo $t[$i][$j + 1] } else { $null }
                    if ($v -gt 0 -and $colMes[$j] -gt $ultimoMesFichero) { $ultimoMesFichero = $colMes[$j] }
                }
            }
            foreach ($j in @($colMes.Keys)) { if ($colMes[$j] -gt $ultimoMesFichero) { $colMes.Remove($j) } }
            for ($i = $iMes + 2; $i -lt $t.Count; $i++) {
                $k = Get-Clave $t[$i][0]
                if (-not $k -or $k -match $do.PuertosIgnorar -or $k -match '^(fuente|cifras)') { continue }
                $p = $null
                foreach ($patron in $do.Puertos.Keys) { if ($k -match $patron) { $p = $do.Puertos[$patron]; break } }
                if (-not $p) { Write-Aviso "Puerto del Banco Central no configurado: '$($t[$i][0])'"; continue }
                if (-not $p.Crucero) { continue }
                $tid = Add-Territorio 'Puerto' $p.Nombre $null $null $p.Provincias ("puerto-do-" + (Get-Slug $p.Nombre)) $paisDo
                foreach ($j in $colMes.Keys) {
                    $fecha = Get-Fecha $y $colMes[$j]
                    foreach ($par in @(@('escalas_cruceros', $j), @('cruceristas', ($j + 1)))) {
                        if ($par[1] -ge $t[$i].Length) { continue }
                        $txt = $t[$i][$par[1]]
                        # '-' = ningún crucero ese mes (dato 0); vacío = mes aún no publicado
                        $v = if ($txt -match '^\s*[-–]\s*$') { 0 } else { ConvertFrom-NumeroDo $txt }
                        if ($null -eq $v) { continue }
                        $factCruceros.Add([pscustomobject][ordered]@{
                            fecha = $fecha; territorio_id = $tid; indicador_id = $par[0]
                            valor = Format-Number $v; fuente = "$fuenteDo (Autoridad Portuaria Dominicana)"
                        })
                        $nMar++
                        if ($v -gt 0 -and ($null -eq $ultimoMar -or [string]::CompareOrdinal($fecha, $ultimoMar) -gt 0)) { $ultimoMar = $fecha }
                    }
                }
            }
        }
        $metadatos.fuentes['BCRD_LLEGADAS_MARITIMAS'] = [ordered]@{ filas = $nMar; ultimo_mes = $(if ($ultimoMar) { $ultimoMar.Substring(0, 7) } else { $null }) }

        $metadatos.fuentes['BCRD_OCUPACION_ZONAS'] = [ordered]@{ filas = $nOcup; ultimo_mes = $(if ($ultimoDo) { $ultimoDo.Substring(0, 7) } else { $null }) }
        $metadatos.fuentes['BCRD_LLEGADAS_AEROPUERTO'] = [ordered]@{ filas = $nLleg; ultimo_mes = $null }
        Write-Host ("  {0,-34} {1,7} datos de ocupación, {2} de llegadas" -f 'Banco Central RD', $nOcup, $nLleg)
    }
}

# ---------------------------------------------------------------- dimensiones
Write-Host 'Escribiendo modelo...'
$dimIndicador = @($cfg.Indicadores | Group-Object { $_.Id } | ForEach-Object { $_.Group[0] } | ForEach-Object {
        [pscustomobject][ordered]@{ indicador_id = $_.Id; nombre = $_.Nombre; unidad = $_.Unidad; agregacion = $_.Agregacion; tabla = 'fact_alojamiento' }
    })
$dimIndicador += [pscustomobject][ordered]@{ indicador_id = 'pasajeros'; nombre = 'Pasajeros (AENA)'; unidad = 'pasajeros'; agregacion = 'suma'; tabla = 'fact_aereo' }
$dimIndicador += [pscustomobject][ordered]@{ indicador_id = 'llegadas_pasajeros'; nombre = 'Llegadas de pasajeros por vía aérea'; unidad = 'pasajeros'; agregacion = 'suma'; tabla = 'fact_aereo' }
$dimIndicador += [pscustomobject][ordered]@{ indicador_id = 'cruceristas'; nombre = 'Pasajeros de crucero'; unidad = 'pasajeros'; agregacion = 'suma'; tabla = 'fact_cruceros' }
$dimIndicador += [pscustomobject][ordered]@{ indicador_id = 'escalas_cruceros'; nombre = 'Escalas de cruceros'; unidad = 'buques'; agregacion = 'suma'; tabla = 'fact_cruceros' }

$mesesEs = 'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'
$dimFecha = for ($y = $anioMinModelo; $y -le $HastaAnio; $y++) {
    for ($m = 1; $m -le 12; $m++) {
        [pscustomobject][ordered]@{
            fecha = Get-Fecha $y $m; anio = $y; mes = $m; mes_nombre = $mesesEs[$m - 1]
            mes_corto = $mesesEs[$m - 1].Substring(0, 3); trimestre = "T$([math]::Ceiling($m / 3))"
            anio_mes = '{0}-{1:00}' -f $y, $m; temporada = $(if ($m -ge 6 -and $m -le 9) { 'Alta (jun-sep)' } else { 'Resto del año' })
        }
    }
}

Export-Utf8Csv $factAloj    (Join-Path $modelDir 'fact_alojamiento.csv')
Export-Utf8Csv $factAereo   (Join-Path $modelDir 'fact_aereo.csv')
Export-Utf8Csv $factConect  (Join-Path $modelDir 'fact_conectividad.csv')
Export-Utf8Csv $factFrontur (Join-Path $modelDir 'fact_frontur.csv')
Export-Utf8Csv $factCruceros (Join-Path $modelDir 'fact_cruceros.csv')
Export-Utf8Csv @($territorios.Values | Sort-Object orden_nivel, ccaa, provincia, nombre) (Join-Path $modelDir 'dim_territorio.csv')
Export-Utf8Csv $dimIndicador (Join-Path $modelDir 'dim_indicador.csv')
Export-Utf8Csv $dimFecha     (Join-Path $modelDir 'dim_fecha.csv')

$metadatos.filas_modelo = [ordered]@{
    fact_alojamiento = $factAloj.Count; fact_aereo = $factAereo.Count
    fact_conectividad = $factConect.Count; fact_frontur = $factFrontur.Count; fact_cruceros = $factCruceros.Count
    dim_territorio = $territorios.Count
}
$metadatos.avisos = @($avisos)
[IO.File]::WriteAllText((Join-Path $modelDir 'metadatos.json'), ($metadatos | ConvertTo-Json -Depth 5), (New-Object Text.UTF8Encoding($false)))

& (Join-Path $PSScriptRoot 'Export-PortalData.ps1') -Modelo $modelDir

Write-Host ''
Write-Host ("Listo en {0:0} s. Filas del modelo:" -f $reloj.Elapsed.TotalSeconds)
$metadatos.filas_modelo.GetEnumerator() | ForEach-Object { Write-Host ("  {0,-18} {1,8}" -f $_.Key, $_.Value) }
if ($avisos.Count) { Write-Host "Avisos: $($avisos.Count) (ver metadatos.json)" }
