<#
.SYNOPSIS
  Descarga TODOS los datasets de la API abierta de Dataestur (SEGITTUR) para España.

.DESCRIPTION
  Lee la especificación OpenAPI vigente de Dataestur (así incluye los datasets nuevos sin tocar el código)
  y descarga cada endpoint *_DL completo:
    - Los filtros que admiten 'Todos' se piden con 'Todos'.
    - Si con 'Todos' la API devuelve sólo el agregado (falta esa columna en el resultado, como pasa con
      AENA), se repite la descarga valor a valor para tener el desglose.
    - Los filtros obligatorios sin 'Todos' (p. ej. CCAA del IPC) se recorren valor a valor.
    - Los periodos se piden año a año (y mes a mes si un año completo no responde).

  Salida en data/dataestur/:
    <ENDPOINT>.csv     Datos tal cual los publica Dataestur (UTF-8, separador ',').
    catalogo.csv       Un registro por dataset: descripción, filas, columnas, periodo, estado y errores.
    openapi.json       Copia de la especificación usada.

.EXAMPLE
  .\Update-Dataestur.ps1
.EXAMPLE
  .\Update-Dataestur.ps1 -Solo EOH_PROV_DL, PUERTOS_DL -Paralelo 2
#>
[CmdletBinding()]
param(
    [int]$DesdeAnio = 2024,
    [int]$HastaAnio = 2026,
    [string]$Salida,
    [string[]]$Solo,          # limitar a algunos endpoints (sin la barra inicial)
    [int]$Paralelo = 4        # descargas simultáneas
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if (-not $Salida) { $Salida = Join-Path $PSScriptRoot 'data\dataestur' }
# Con 'powershell -File' una lista llega como un único texto "A,B,C".
if ($Solo) { $Solo = @($Solo | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim().TrimStart('/') } | Where-Object { $_ }) }
$modulo = Join-Path $PSScriptRoot 'src\Dataestur.psm1'
Import-Module $modulo -Force
New-Item -ItemType Directory -Force -Path $Salida | Out-Null
$reloj = [Diagnostics.Stopwatch]::StartNew()

Write-Host 'Leyendo la especificación de la API de Dataestur...'
$spec = Get-DataesturSpec
[IO.File]::WriteAllText((Join-Path $Salida 'openapi.json'), ($spec | ConvertTo-Json -Depth 20), (New-Object Text.UTF8Encoding($false)))

# ------------------------------------------------------------ plan de descarga de cada endpoint
function Get-Prop($o, [string]$n) { if ($null -ne $o -and $o.PSObject.Properties.Name -contains $n) { $o.$n } else { $null } }
function Get-Enum($par) {
    $s = Get-Prop $par 'schema'
    @(@(Get-Prop (Get-Prop $s 'items') 'enum') + @(Get-Prop $s 'enum')) | Where-Object { $null -ne $_ -and $_ -ne '' }
}
$planes = foreach ($p in $spec.paths.PSObject.Properties) {
    $ep = $p.Name.TrimStart('/')
    if ($Solo -and $Solo -notcontains $ep) { continue }
    $g = $p.Value.get
    if (-not $g) { continue }
    $fijos = @{}; $bucles = @{}; $todos = @{}; $opcionales = @{}
    $tieneAnios = $false; $tieneMeses = $false; $anioUnico = $null
    foreach ($par in @($g.parameters)) {
        $n = $par.name
        $enum = @(Get-Enum $par)
        $req = [bool]($par.PSObject.Properties.Name -contains 'required' -and $par.required)
        if ($n -eq 'desde (año)' -or $n -eq 'hasta (año)') { $tieneAnios = $true; continue }
        if ($n -eq 'desde (mes)' -or $n -eq 'hasta (mes)') { $tieneMeses = $true; continue }
        if ($n -eq 'año') { $anioUnico = $n; continue }
        if ($enum -contains 'Todos') { $fijos[$n] = 'Todos'; $todos[$n] = @($enum | Where-Object { $_ -notmatch '^(Todos|Total|Total Nacional|España \(todas\))$' }) }
        elseif ($req -and $enum.Count) { $bucles[$n] = $enum }
        elseif ($enum.Count) { $opcionales[$n] = $enum }   # opcional sin 'Todos': primero se omite
    }
    [pscustomobject]@{
        Endpoint = $ep; Resumen = [string](Get-Prop $g 'summary'); Descripcion = [string](Get-Prop $g 'description')
        Fijos = $fijos; Bucles = $bucles; Todos = $todos; Opcionales = $opcionales
        TieneAnios = $tieneAnios; TieneMeses = $tieneMeses; AnioUnico = $anioUnico
    }
}
Write-Host ("{0} datasets a descargar, {1}-{2}, {3} en paralelo." -f @($planes).Count, $DesdeAnio, $HastaAnio, $Paralelo)

# ------------------------------------------------------------ trabajo de un endpoint (se ejecuta en un job)
$trabajo = {
    param($plan, $modulo, $salida, $desde, $hasta)
    Set-StrictMode -Version Latest
    $ErrorActionPreference = 'Stop'
    Import-Module $modulo -Force
    $t = [Diagnostics.Stopwatch]::StartNew()
    $ruta = Join-Path $salida "$($plan.Endpoint).csv"
    $estado = 'ok'; $errores = New-Object System.Collections.Generic.List[string]
    $cabecera = $null; $filas = 0; $notas = New-Object System.Collections.Generic.List[string]

    function Get-Clave([string]$s) {
        $n = $s.Normalize([Text.NormalizationForm]::FormD)
        (-join ($n.ToCharArray() | Where-Object { [Globalization.CharUnicodeInfo]::GetUnicodeCategory($_) -ne 'NonSpacingMark' })).ToUpperInvariant() -replace '[^A-Z0-9]', ''
    }
    # Combinaciones de los filtros que se recorren valor a valor
    function Get-Combinaciones([hashtable]$bucles) {
        $comb = @(@{})
        foreach ($k in $bucles.Keys) {
            $nuevo = foreach ($c in $comb) { foreach ($v in $bucles[$k]) { $x = $c.Clone(); $x[$k] = $v; $x } }
            $comb = @($nuevo)
        }
        return $comb
    }
    # Periodos: año a año; $null = sin periodo
    function Get-Periodos {
        if ($plan.TieneAnios) {
            for ($y = $desde; $y -le $hasta; $y++) {
                $q = @{ 'desde (año)' = $y; 'hasta (año)' = $y }
                if ($plan.TieneMeses) { $q['desde (mes)'] = 1; $q['hasta (mes)'] = 12 }
                , $q
            }
        } elseif ($plan.AnioUnico) {
            for ($y = $desde; $y -le $hasta; $y++) { , @{ $plan.AnioUnico = $y } }
        } else { , @{} }
    }
    function Get-Bloque([hashtable]$q) {
        try { return , (Get-DataesturTabla -Endpoint $plan.Endpoint -Query $q) }
        catch {
            # Si un año entero no responde, se intenta mes a mes.
            if ($plan.TieneMeses -and $q.ContainsKey('desde (año)') -and $q['desde (mes)'] -eq 1 -and $q['hasta (mes)'] -eq 12) {
                $todo = $null
                for ($m = 1; $m -le 12; $m++) {
                    $qm = $q.Clone(); $qm['desde (mes)'] = $m; $qm['hasta (mes)'] = $m
                    $b = Get-DataesturTabla -Endpoint $plan.Endpoint -Query $qm
                    if ($null -eq $todo) { $todo = $b } elseif ($b.Count -gt 1) { $todo.AddRange($b.GetRange(1, $b.Count - 1)) }
                }
                return , $todo
            }
            throw
        }
    }

    # Descarga todas las combinaciones de periodo y filtros y las une en una sola tabla. Si algún bloque trae
    # columnas distintas, se alinean por nombre (las nuevas se añaden al final).
    function Invoke-Pasada([hashtable]$fijos, [hashtable]$bucles, $periodos) {
        $cab = New-Object System.Collections.Generic.List[string]
        $filasOut = New-Object 'System.Collections.Generic.List[string[]]'
        $bloques = New-Object 'System.Collections.Generic.List[object]'
        foreach ($per in $periodos) {
            foreach ($comb in (Get-Combinaciones $bucles)) {
                $q = $per.Clone()
                foreach ($k in $fijos.Keys) { $q[$k] = $fijos[$k] }
                foreach ($k in $comb.Keys) { $q[$k] = $comb[$k] }
                try {
                    $b = Get-Bloque $q
                    if ($b -and $b.Count -gt 1) {
                        foreach ($c in $b[0]) { if (-not $cab.Contains([string]$c)) { $cab.Add([string]$c) } }
                        $bloques.Add($b)
                    }
                }
                catch {
                    $filtro = ($q.GetEnumerator() | Sort-Object Name | ForEach-Object { "$($_.Name)=$($_.Value)" }) -join '&'
                    $errores.Add("$filtro : $($_.Exception.Message)")
                }
            }
        }
        $distintas = $false
        foreach ($b in $bloques) {
            $map = @(foreach ($c in $b[0]) { $cab.IndexOf([string]$c) })
            if ($b[0].Length -ne $cab.Count) { $distintas = $true }
            for ($i = 1; $i -lt $b.Count; $i++) {
                $src = $b[$i]; $dst = New-Object string[] $cab.Count
                for ($j = 0; $j -lt $map.Count -and $j -lt $src.Length; $j++) { $dst[$map[$j]] = $src[$j] }
                $filasOut.Add($dst)
            }
        }
        if ($distintas) { $notas.Add('bloques con columnas distintas: alineadas por nombre') }
        return @{ Cabecera = $cab.ToArray(); Filas = $filasOut }
    }

    $res = $null
    if (Test-Path $ruta) { Remove-Item $ruta -Force }
    try {
        $fijos = $plan.Fijos.Clone()
        $bucles = $plan.Bucles.Clone()
        $periodos = @(Get-Periodos)

        # Prueba con el primer periodo: si los valores de un filtro 'Todos' no aparecen en ninguna columna del
        # resultado, la API ha devuelto sólo el agregado (p. ej. AENA) y hay que recorrer sus valores.
        # Se mira el contenido y no el nombre de las columnas ('Lugar de residencia' -> LUGAR_RESIDENCIA).
        if ($plan.Todos.Count) {
            $q0 = $periodos[0].Clone(); foreach ($k in $fijos.Keys) { $q0[$k] = $fijos[$k] }
            $prueba = $null
            try { $prueba = Get-Bloque $q0 } catch { }
            if ($prueba -and $prueba.Count -gt 1) {
                $valoresVistos = New-Object 'System.Collections.Generic.HashSet[string]'
                for ($i = 1; $i -lt $prueba.Count; $i++) { foreach ($v in $prueba[$i]) { if ($v) { [void]$valoresVistos.Add((Get-Clave $v)) } } }
                foreach ($k in @($plan.Todos.Keys)) {
                    $esta = @($plan.Todos[$k] | Where-Object { $valoresVistos.Contains((Get-Clave ([string]$_))) }).Count -gt 0
                    if (-not $esta -and $plan.Todos[$k].Count -gt 0 -and $plan.Todos[$k].Count -le 250) {
                        $fijos.Remove($k); $bucles[$k] = $plan.Todos[$k]
                        $notas.Add("'$k' con Todos devuelve agregado: se descarga valor a valor ($($plan.Todos[$k].Count))")
                    }
                }
            }
        }

        $res = Invoke-Pasada $fijos $bucles $periodos
        # Vacío sin el filtro opcional (p. ej. 'Saldo' en la balanza de pagos): se recorren sus valores.
        if ($res.Filas.Count -eq 0 -and $plan.Opcionales.Count) {
            foreach ($k in $plan.Opcionales.Keys) { $bucles[$k] = $plan.Opcionales[$k] }
            $notas.Add("sin datos sin filtro: se recorren $(@($plan.Opcionales.Keys) -join ', ')")
            $res = Invoke-Pasada $fijos $bucles $periodos
        }
        # Sin datos en el periodo pedido (p. ej. museos, publicado hasta 2022): se descarga el histórico disponible.
        if ($res.Filas.Count -eq 0 -and ($plan.TieneAnios -or $plan.AnioUnico)) {
            $notas.Add("sin datos en ${desde}-${hasta}: se descarga el histórico disponible")
            $res = Invoke-Pasada $fijos $bucles @(, @{})
        }

        if ($res.Filas.Count) {
            $tabla = New-Object 'System.Collections.Generic.List[string[]]'
            $tabla.Add($res.Cabecera); $tabla.AddRange($res.Filas)
            Save-TablaCsv -Tabla $tabla -Ruta $ruta
            $script:cabecera = $res.Cabecera; $script:filas = $res.Filas.Count
        }
        if ($script:filas -eq 0) { $estado = $(if ($errores.Count) { 'error' } else { 'vacio' }) }
        elseif ($errores.Count) { $estado = 'parcial' }
    }
    catch { $estado = 'error'; $errores.Add($_.Exception.Message) }

    [pscustomobject][ordered]@{
        endpoint = $plan.Endpoint; resumen = $plan.Resumen; estado = $estado; filas = $script:filas
        columnas = $(if ($script:cabecera) { ($script:cabecera -join '|') } else { '' })
        segundos = [int]$t.Elapsed.TotalSeconds; notas = ($notas -join '; '); errores = ($errores | Select-Object -First 5) -join ' || '
        descripcion = $plan.Descripcion; fichero = $(if ($script:filas) { "$($plan.Endpoint).csv" } else { '' })
    }
}

# ------------------------------------------------------------ ejecución en paralelo
$resultados = New-Object System.Collections.Generic.List[object]
$pendientes = New-Object System.Collections.Queue
foreach ($pl in $planes) { $pendientes.Enqueue($pl) }
$activos = @()
$hechos = 0; $total = @($planes).Count
while ($pendientes.Count -or $activos.Count) {
    while ($pendientes.Count -and $activos.Count -lt $Paralelo) {
        $pl = $pendientes.Dequeue()
        $activos += Start-Job -Name $pl.Endpoint -ScriptBlock $trabajo -ArgumentList $pl, $modulo, $Salida, $DesdeAnio, $HastaAnio
    }
    $fin = Wait-Job -Job $activos -Any -Timeout 30
    foreach ($j in @($activos | Where-Object { $_.State -in 'Completed', 'Failed', 'Stopped' })) {
        $hechos++
        try { $r = Receive-Job $j -ErrorAction Stop | Select-Object -Last 1 }
        catch { $r = [pscustomobject][ordered]@{ endpoint = $j.Name; resumen = ''; estado = 'error'; filas = 0; columnas = ''; segundos = 0; notas = ''; errores = $_.Exception.Message; descripcion = ''; fichero = '' } }
        if (-not $r) { $r = [pscustomobject][ordered]@{ endpoint = $j.Name; resumen = ''; estado = 'error'; filas = 0; columnas = ''; segundos = 0; notas = ''; errores = 'el trabajo no devolvió resultado'; descripcion = ''; fichero = '' } }
        $resultados.Add($r)
        Write-Host ("  [{0,3}/{1}] {2,-46} {3,-7} {4,9:N0} filas {5,5}s {6}" -f $hechos, $total, $r.endpoint, $r.estado, $r.filas, $r.segundos, $(if ($r.notas) { "· $($r.notas)" } else { '' }))
        Remove-Job $j -Force
        $activos = @($activos | Where-Object { $_.Id -ne $j.Id })
    }
}

$catalogo = @($resultados | Select-Object endpoint, resumen, estado, filas, columnas, segundos, notas, errores, descripcion, fichero)
# Con -Solo se actualizan esas filas del catálogo y se conservan las demás.
$rutaCatalogo = Join-Path $Salida 'catalogo.csv'
if ($Solo -and (Test-Path $rutaCatalogo)) {
    $nuevos = @($catalogo | ForEach-Object { $_.endpoint })
    $catalogo += @(Import-Csv $rutaCatalogo -Encoding UTF8 | Where-Object { $nuevos -notcontains $_.endpoint })
}
$catalogo = $catalogo | Sort-Object endpoint
$lineas = @($catalogo | ConvertTo-Csv -NoTypeInformation)
[IO.File]::WriteAllLines((Join-Path $Salida 'catalogo.csv'), [string[]]$lineas, (New-Object Text.UTF8Encoding($true)))

Write-Host ''
Write-Host ("Listo en {0:0} min. Datasets: {1}" -f $reloj.Elapsed.TotalMinutes, $resultados.Count)
$resultados | Group-Object estado | ForEach-Object { Write-Host ("  {0,-8} {1}" -f $_.Name, $_.Count) }
$totalFilas = 0; foreach ($r in $resultados) { $totalFilas += [long]$r.filas }
Write-Host ("Filas totales: {0:N0}. Catálogo: {1}" -f $totalFilas, (Join-Path $Salida 'catalogo.csv'))
