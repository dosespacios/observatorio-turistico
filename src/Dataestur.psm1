# Cliente para la API abierta de Dataestur (SEGITTUR).
# Documentación: https://www.dataestur.es/apidata/
# Cada endpoint *_DL devuelve un .xlsx de una sola hoja con formato tabular
# (algunos, como CONECTIVIDAD_AEREA_*, devuelven CSV ';' en Latin-1).
#
# La lectura de xlsx y la escritura de CSV están en C# (compilado al importar el módulo) porque
# algunos datasets tienen cientos de miles de filas y en PowerShell puro serían muy lentos.

Set-StrictMode -Version Latest

if (-not ('ObservatorioTabla' -as [type])) {
    Add-Type -ReferencedAssemblies System.IO.Compression, System.Xml -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Text;
using System.Xml;

public static class ObservatorioTabla
{
    static int Columna(string r)
    {
        int n = 0;
        foreach (char ch in r)
        {
            if (ch >= 'A' && ch <= 'Z') n = n * 26 + (ch - 'A' + 1);
            else if (ch >= 'a' && ch <= 'z') n = n * 26 + (ch - 'a' + 1);
            else break;
        }
        return n - 1;
    }

    /// Primera hoja de un .xlsx como filas de texto (la primera fila es la cabecera).
    public static List<string[]> LeerXlsx(byte[] bytes)
    {
        var filas = new List<string[]>();
        using (var ms = new MemoryStream(bytes))
        using (var zip = new ZipArchive(ms, ZipArchiveMode.Read))
        {
            var compartidas = new List<string>();
            var ss = zip.GetEntry("xl/sharedStrings.xml");
            if (ss != null)
            {
                using (var xr = XmlReader.Create(ss.Open()))
                {
                    StringBuilder sb = null;
                    bool mas = xr.Read();
                    while (mas)
                    {
                        if (xr.NodeType == XmlNodeType.Element && xr.LocalName == "si") sb = new StringBuilder();
                        else if (xr.NodeType == XmlNodeType.Element && xr.LocalName == "t" && sb != null)
                        {
                            sb.Append(xr.ReadElementContentAsString());
                            mas = !xr.EOF;
                            continue;
                        }
                        else if (xr.NodeType == XmlNodeType.EndElement && xr.LocalName == "si") compartidas.Add(sb.ToString());
                        mas = xr.Read();
                    }
                }
            }

            ZipArchiveEntry hoja = zip.GetEntry("xl/worksheets/sheet1.xml");
            if (hoja == null)
                foreach (var e in zip.Entries)
                    if (e.FullName.StartsWith("xl/worksheets/") && e.FullName.EndsWith(".xml")) { hoja = e; break; }
            if (hoja == null) return filas;

            var crudas = new List<Dictionary<int, string>>();
            int maxCol = -1;
            using (var xr = XmlReader.Create(hoja.Open()))
            {
                Dictionary<int, string> fila = null;
                int col = -1, siguiente = 0;
                string tipo = null;
                StringBuilder valor = null;
                bool mas = xr.Read();
                while (mas)
                {
                    if (xr.NodeType == XmlNodeType.Element)
                    {
                        switch (xr.LocalName)
                        {
                            case "row":
                                fila = new Dictionary<int, string>(); siguiente = 0;
                                if (xr.IsEmptyElement) { crudas.Add(fila); fila = null; }
                                break;
                            case "c":
                                string r = xr.GetAttribute("r");
                                col = r != null ? Columna(r) : siguiente;
                                siguiente = col + 1;
                                tipo = xr.GetAttribute("t");
                                valor = new StringBuilder();
                                if (xr.IsEmptyElement) { fila[col] = null; valor = null; }
                                break;
                            case "v":
                            case "t":
                                if (valor != null)
                                {
                                    valor.Append(xr.ReadElementContentAsString());
                                    mas = !xr.EOF;
                                    continue;
                                }
                                break;
                        }
                    }
                    else if (xr.NodeType == XmlNodeType.EndElement)
                    {
                        if (xr.LocalName == "c" && valor != null)
                        {
                            string v = valor.ToString();
                            if (tipo == "s")
                            {
                                int i;
                                v = int.TryParse(v, out i) && i >= 0 && i < compartidas.Count ? compartidas[i] : v;
                            }
                            fila[col] = v.Length == 0 ? null : v;
                            if (col > maxCol) maxCol = col;
                            valor = null;
                        }
                        else if (xr.LocalName == "row" && fila != null) { crudas.Add(fila); fila = null; }
                    }
                    mas = xr.Read();
                }
            }

            foreach (var d in crudas)
            {
                var arr = new string[maxCol + 1];
                foreach (var kv in d) if (kv.Key <= maxCol) arr[kv.Key] = kv.Value;
                filas.Add(arr);
            }
        }
        return filas;
    }

    /// CSV con separador configurable (comillas dobles opcionales).
    public static List<string[]> LeerCsv(string texto, char sep)
    {
        var filas = new List<string[]>();
        var campo = new StringBuilder();
        var fila = new List<string>();
        bool comillas = false;
        for (int i = 0; i < texto.Length; i++)
        {
            char c = texto[i];
            if (comillas)
            {
                if (c == '"') { if (i + 1 < texto.Length && texto[i + 1] == '"') { campo.Append('"'); i++; } else comillas = false; }
                else campo.Append(c);
            }
            else if (c == '"') comillas = true;
            else if (c == sep) { fila.Add(campo.ToString()); campo.Clear(); }
            else if (c == '\n' || c == '\r')
            {
                if (c == '\r' && i + 1 < texto.Length && texto[i + 1] == '\n') i++;
                fila.Add(campo.ToString()); campo.Clear();
                if (!(fila.Count == 1 && fila[0].Length == 0)) filas.Add(fila.ToArray());
                fila = new List<string>();
            }
            else campo.Append(c);
        }
        if (campo.Length > 0 || fila.Count > 0) { fila.Add(campo.ToString()); filas.Add(fila.ToArray()); }
        return filas;
    }

    static string Escapar(string s)
    {
        if (s == null) return "";
        if (s.IndexOfAny(new[] { ',', '"', '\n', '\r' }) < 0) return s;
        return "\"" + s.Replace("\"", "\"\"") + "\"";
    }

    /// Escribe filas como CSV UTF-8 (con BOM al crear), separador ',' y comillas cuando hace falta.
    public static void EscribirCsv(string ruta, IList<string[]> filas, int desde, bool anadir)
    {
        using (var w = new StreamWriter(ruta, anadir, new UTF8Encoding(!anadir)))
        {
            for (int i = desde; i < filas.Count; i++)
            {
                var f = filas[i];
                for (int j = 0; j < f.Length; j++) { if (j > 0) w.Write(','); w.Write(Escapar(f[j])); }
                w.Write("\r\n");
            }
        }
    }
}
'@
}

$script:BaseUrl = 'https://www.dataestur.es/API-SEGITTUR-v2'
$script:SpecUrl = 'https://www.dataestur.es/app/themes/mini-mandrake/apidata/openapi.json'

function Invoke-DataesturBytes {
    <# Descarga la respuesta de un endpoint con reintentos (cortes de red, DNS, 5xx). #>
    param([Parameter(Mandatory)][string]$Endpoint, [hashtable]$Query = @{}, [int]$MaxRetries = 6, [int]$TimeoutSec = 300)
    $qs = ($Query.GetEnumerator() | Sort-Object Name | ForEach-Object {
            [Uri]::EscapeDataString($_.Name) + '=' + [Uri]::EscapeDataString([string]$_.Value)
        }) -join '&'
    $url = "$script:BaseUrl/$Endpoint" + $(if ($qs) { "?$qs" } else { '' })

    for ($attempt = 1; $attempt -le $MaxRetries; $attempt++) {
        try {
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
            $req = [Net.HttpWebRequest]::Create($url)
            $req.UserAgent = 'observatorio-turistico/1.0 (PowerShell)'
            $req.Timeout = $TimeoutSec * 1000
            $req.ReadWriteTimeout = $TimeoutSec * 1000
            $res = $req.GetResponse()
            try {
                $ms = New-Object IO.MemoryStream
                $res.GetResponseStream().CopyTo($ms)
                return , $ms.ToArray()
            } finally { $res.Close() }
        }
        catch {
            if ($attempt -eq $MaxRetries) { throw "Fallo descargando $url : $($_.Exception.Message)" }
            # Espera creciente (5, 10, 20, 40, 60 s): cubre cortes breves de red o de DNS.
            $espera = [Math]::Min(60, 5 * [Math]::Pow(2, $attempt - 1))
            Write-Warning "Reintento $attempt/$MaxRetries de $Endpoint en $espera s: $($_.Exception.Message)"
            Start-Sleep -Seconds $espera
        }
    }
}

function Get-DataesturTabla {
    <#
    .SYNOPSIS
      Descarga un endpoint y lo devuelve como tabla de texto: lista de string[] con la cabecera en la posición 0.
      Es la forma rápida (no crea objetos de PowerShell); la usa la descarga completa de Dataestur.
    #>
    param([Parameter(Mandatory)][string]$Endpoint, [hashtable]$Query = @{})
    $bytes = Invoke-DataesturBytes -Endpoint $Endpoint -Query $Query
    if ($bytes.Length -ge 2 -and $bytes[0] -eq 0x50 -and $bytes[1] -eq 0x4B) {
        return , [ObservatorioTabla]::LeerXlsx($bytes)
    }
    $text = [Text.Encoding]::UTF8.GetString($bytes)
    if ($text.Contains([char]0xFFFD)) { $text = [Text.Encoding]::GetEncoding(1252).GetString($bytes) }
    $text = $text.TrimStart([char]0xFEFF)
    if ($text -notmatch '^[^\r\n]*;') { throw "Respuesta de $Endpoint no reconocida ($($bytes.Length) bytes): $($text.Substring(0, [Math]::Min(120, $text.Length)))" }
    return , [ObservatorioTabla]::LeerCsv($text, [char]';')
}

function ConvertTo-ObjetosTabla {
    <# Convierte una tabla (cabecera + filas) en objetos de PowerShell. #>
    param($Tabla)
    if ($null -eq $Tabla -or $Tabla.Count -lt 1) { return }
    $cab = $Tabla[0]
    $nombres = for ($j = 0; $j -lt $cab.Length; $j++) { if ($cab[$j]) { $cab[$j] } else { "COL$j" } }
    for ($i = 1; $i -lt $Tabla.Count; $i++) {
        $f = $Tabla[$i]
        $o = [ordered]@{}
        for ($j = 0; $j -lt $nombres.Count; $j++) { $o[$nombres[$j]] = $(if ($j -lt $f.Length) { $f[$j] } else { $null }) }
        [pscustomobject]$o
    }
}

function Invoke-DataesturDownload {
    <#
    .SYNOPSIS
      Descarga un endpoint *_DL de Dataestur y devuelve las filas como objetos.
    .PARAMETER Endpoint  Nombre del endpoint, p. ej. 'EOH_PROV_DL'.
    .PARAMETER Query     Parámetros con su nombre exacto de la API, p. ej. @{ 'desde (año)' = 2024; 'Provincia' = 'Lugo' }.
    #>
    param([Parameter(Mandatory)][string]$Endpoint, [hashtable]$Query = @{})
    ConvertTo-ObjetosTabla (Get-DataesturTabla -Endpoint $Endpoint -Query $Query)
}

function Get-DataesturSpec {
    <# Especificación OpenAPI vigente de Dataestur (lista de endpoints y parámetros). #>
    $wc = New-Object Net.WebClient
    $wc.Encoding = [Text.Encoding]::UTF8
    $wc.Headers['User-Agent'] = 'observatorio-turistico/1.0 (PowerShell)'
    return ($wc.DownloadString($script:SpecUrl) | ConvertFrom-Json)
}

function Save-TablaCsv {
    <# Guarda una tabla como CSV UTF-8. Con -Anadir omite la cabecera y añade al final. #>
    param([Parameter(Mandatory)]$Tabla, [Parameter(Mandatory)][string]$Ruta, [switch]$Anadir)
    [ObservatorioTabla]::EscribirCsv($Ruta, $Tabla, $(if ($Anadir) { 1 } else { 0 }), [bool]$Anadir)
}

Export-ModuleMember -Function Invoke-DataesturDownload, Get-DataesturTabla, ConvertTo-ObjetosTabla, Get-DataesturSpec, Save-TablaCsv
