# Observatorio turístico internacional

Descarga y normaliza datos de **volumen de visitantes y ocupación** turística y los deja en un **modelo en
estrella de CSV** listo para Power BI y en un **portal web** del estilo del sistema FOCUS de Visit València
(comparativas interanuales y desglose por zona).

| País | Fuente | Cobertura |
|---|---|---|
| España | Dataestur (INE, AENA, Frontur) | Total nacional, 19 comunidades, provincias, zonas turísticas (incl. parques naturales), puntos turísticos y 50 aeropuertos. 2024–2026. |
| México | DataTur (SECTUR), vía datos.gob.mx | Destinos configurados (de momento Cozumel y Querétaro). El dato abierto llega hasta diciembre de 2024. |
| República Dominicana | Banco Central (BCRD), con datos de ASONAHORES | Tasa de ocupación hotelera nacional y de 9 zonas turísticas (Punta Cana/Bávaro, Santo Domingo, Puerto Plata…) y llegada de pasajeros por aeropuerto. 2023–2026. |

## Uso

```powershell
.\Update-Observatorio.ps1                              # observatorio (modelo + portal), 2024-2026
.\Update-Observatorio.ps1 -DesdeAnio 2023              # incluye 2023 para comparar 2024 con el año anterior
.\Update-Dataestur.ps1                                 # descarga completa de los ~124 datasets de Dataestur
```

Sólo necesita Windows PowerShell 5.1 (sin dependencias). El observatorio tarda unos 15 minutos; la
descarga completa de Dataestur, alrededor de una hora.

**México**: el servidor de datos de México bloquea las descargas automáticas, así que el fichero de DataTur
se descarga a mano (instrucciones en `data/manual/mexico/LEEME.txt`). Para añadir destinos mexicanos,
añádelos en `config/fuentes.psd1` → `Mexico.Centros` (nombre exacto en DataTur → estado). Hay 70
disponibles, como Cancún, Riviera Maya, Puerto Vallarta, Los Cabos o Ciudad de México.

**República Dominicana**: los ficheros anuales del Banco Central se descargan solos. Son `.xls` antiguos y
se leen con el proveedor *Microsoft ACE OLEDB*, que viene con Office (o con el instalable gratuito
"Microsoft Access Database Engine"). Si falta, el script lo avisa y sigue sin ese país. Si el Banco
Central añade una zona nueva, el script avisa y basta con añadirla en `RepublicaDominicana.Zonas`.

`-ReutilizarDescargas` regenera el modelo y el portal sin volver a descargar España (usa `data/raw`), por
ejemplo tras cambiar la configuración o añadir destinos.

El ámbito de España se elige en `config/fuentes.psd1` → `Ambito`: `@('*')` para toda España, o una lista
de comunidades, por ejemplo `@('Galicia', 'Principado de Asturias')`.
Si se ejecuta varias veces, sobrescribe los ficheros: se puede programar con el Programador de tareas
(por ejemplo, el día 5 de cada mes) y Power BI sólo tiene que refrescar.

## Descarga completa de Dataestur (`Update-Dataestur.ps1`)

Descarga **todos** los datasets publicados en la API de Dataestur (empleo, gasto con tarjeta, conectividad,
precios, clima, puertos, turismo interno y receptor por municipio, etc.). Lee la especificación vigente de
la API, así que incluye automáticamente los datasets nuevos. Deja en `data/dataestur/` un CSV por dataset,
tal como lo publica Dataestur, y `catalogo.csv`, con la descripción, filas, columnas, estado y avisos de
cada uno.

Cómo se pide cada dataset:

- Con el filtro territorial en "Todos". Si con "Todos" la API sólo devuelve el agregado (como pasa con
  AENA), se descarga valor a valor para tener el desglose.
- Año a año (y mes a mes si un año no responde).
- Si un dataset no tiene datos en el periodo (p. ej. museos, publicado hasta 2022), se descarga el
  histórico disponible. Si sólo responde con un filtro opcional (p. ej. balanza de pagos), se recorren
  sus valores. Ambos casos quedan anotados en el catálogo.

```powershell
.\Update-Dataestur.ps1 -Solo EOH_PROV_DL,PUERTOS_DL   # sólo algunos datasets
```

## Portal web

`portal/` es un portal estático. Arriba tiene selectores de **País → Comunidad / Estado → Provincia →
Destino** (zonas y puntos turísticos), además de año y tipo de alojamiento. Las etiquetas se adaptan al
país: en México no hay provincia, y como DataTur sólo publica destinos, el portal muestra el destino y una
comparativa entre los destinos mexicanos. En España la primera opción es **España (total nacional)**, con la
comparativa entre comunidades, y también se puede elegir directamente una provincia. Debajo:

- **Alojamiento**: KPIs con variación interanual (viajeros, pernoctaciones, estancia media, ocupación,
  plazas o habitaciones, % de no residentes), evolución mensual frente al año anterior, origen de los
  viajeros (residentes / no residentes) y una tabla comparativa. Al pulsar un territorio de la tabla, se
  selecciona.
- **Conectividad aérea** (España): pasajeros AENA de los aeropuertos del ámbito y asientos programados
  por mercado internacional.
- **Cruceros**: pasajeros de crucero y escalas por puerto, con variación interanual, en España (28
  autoridades portuarias, Puertos del Estado vía Dataestur) y República Dominicana (terminales de la
  Autoridad Portuaria Dominicana vía Banco Central; se excluye el ferri de Santo Domingo).
- **Mercados internacionales** (España, Frontur, dato autonómico): turistas por país de residencia.

Las secciones sin datos para el país elegido se ocultan. Los filtros se guardan en la URL
(`#pais=es&region=Galicia&prov=Pontevedra&dest=…`), así que cualquier vista se puede compartir con un enlace.

Para verlo en local:

```powershell
.\Serve-Portal.ps1          # http://localhost:8090/
```

**Publicarlo**: sube el contenido de `portal/` a cualquier hosting estático (Azure Static Web Apps,
Vercel, Netlify, un bucket o el servidor web de la entidad). No necesita backend. Para actualizar los datos,
ejecuta `Update-Observatorio.ps1`, que regenera `portal/data/`, y vuelve a subir esa carpeta. Si sólo
cambias el modelo, `Export-PortalData.ps1` regenera los datos del portal sin volver a descargar nada.

Los datos del portal están divididos para que cargue rápido:

- `portal/data/observatorio.js` es el índice: total nacional, nivel autonómico y pasajeros de todos los
  aeropuertos. Se carga al abrir el portal.
- `portal/data/regiones/<región>.js` contiene el detalle de cada comunidad o estado (provincias, zonas,
  destinos, conectividad y Frontur). Se descarga sólo cuando se elige esa región.

La librería de gráficos (Chart.js 4.4.1) se carga desde cdnjs. Para un entorno sin internet, descarga
`chart.umd.min.js` en `portal/js/` y cambia la ruta en `index.html`.

## Fuente

Todo procede de la **API abierta de Dataestur** (SEGITTUR, Ministerio de Industria y Turismo),
<https://www.dataestur.es/apidata/>, que republica datos oficiales:

| Dato | Origen | Nivel territorial | Desfase habitual |
|---|---|---|---|
| Ocupación hotelera (EOH) | INE | CCAA, provincia, zona turística, punto turístico | ~1 mes |
| Apartamentos turísticos (EOAP) | INE | CCAA, provincia, zona, punto | ~2 meses |
| Campings (EOAC) | INE | CCAA, provincia, zona, punto | ~2 meses |
| Turismo rural (EOTR) | INE | CCAA, provincia, zonas del Pirineo | ~2 meses |
| Albergues (EOAL) | INE | CCAA | ~2 meses |
| Pasajeros por aeropuerto | AENA | Los 50 aeropuertos y helipuertos de la red | ~1 mes |
| Asientos programados | Dataestur (conectividad aérea) | Aeropuerto destino × país de origen | incluye meses futuros |
| Visitantes internacionales (Frontur) | INE | CCAA × país de residencia | ~2 meses |

`data/raw/` guarda una copia literal de cada descarga para poder auditar cualquier cifra.

## Modelo de datos (`data/model/`)

CSV en UTF-8, separador `,`, decimal `.`, fechas `AAAA-MM-01`.

```
               dim_fecha (fecha)
                    │
 dim_territorio ────┼──── fact_alojamiento ──── dim_indicador
 (territorio_id)    ├──── fact_aereo ────────── dim_indicador
                    ├──── fact_conectividad
                    └──── fact_frontur
```

| Tabla | Grano | Columnas clave |
|---|---|---|
| `fact_alojamiento` | mes × tipo de alojamiento × territorio × residencia × indicador | `fecha, tipo_alojamiento, nivel, territorio_id, residencia, indicador_id, valor` |
| `fact_aereo` | mes × aeropuerto | `fecha, territorio_id, indicador_id (=pasajeros), valor` |
| `fact_conectividad` | mes × aeropuerto × país de origen | `fecha, territorio_id, tipo_origen, pais_origen, asientos, distancia_media_km` |
| `fact_frontur` | mes × CCAA × país × tipo de visitante | `fecha, territorio_id, pais_residencia, tipo_visitante, visitantes` |
| `fact_cruceros` | mes × puerto × indicador | `fecha, territorio_id, indicador_id (cruceristas / escalas_cruceros), valor` |
| `dim_territorio` | territorio | `territorio_id, pais, nombre, nivel (País / Región / Provincia / Zona turística / Punto turístico / Aeropuerto), region, provincia, provincias, orden_nivel` |
| `dim_indicador` | indicador | `indicador_id, nombre, unidad, agregacion (suma / ratio)` |
| `dim_fecha` | mes | `fecha, anio, mes, mes_nombre, trimestre, anio_mes, temporada` |
| `metadatos.json` | — | fecha de actualización, filas y último mes disponible por fuente |

**Reglas importantes al construir informes**

- `fact_alojamiento` mezcla niveles territoriales (país, región, provincia, zona y punto turístico).
  Filtra siempre por un único `nivel`, porque si no se suman cifras solapadas: las zonas y los puntos
  están dentro de las provincias, las provincias dentro de la región (comunidad autónoma o estado) y las
  regiones dentro del total nacional (`territorio_id = es`).
- Filtra también `residencia`: `Total`, o bien `Residentes` + `No residentes` (residentes en el país del
  destino o no). Si sumas los tres, duplicas.
- Para comparar países usa `dim_territorio[pais]`. España publica la ocupación por plazas; México y
  República Dominicana, por habitaciones (`ocupacion_habitaciones`).
- `fact_aereo` tiene dos indicadores que no se deben sumar entre sí: `pasajeros` (AENA, España) y
  `llegadas_pasajeros` (Banco Central, República Dominicana).
- Los indicadores de oferta y grado de ocupación (plazas, establecimientos, ocupación…) sólo existen con
  `residencia = Total`.
- Los indicadores con `agregacion = ratio` (estancia media y grados de ocupación) **no se suman**. La
  estancia media se recalcula como pernoctaciones / viajeros. Los grados de ocupación se pueden promediar
  dentro de un mismo territorio, pero no tiene sentido sumarlos entre territorios.
- Un valor ausente significa "no publicado / secreto estadístico". El INE lo marca con `.` y Dataestur
  lo devuelve como 0; el script no lo carga para que no aparezcan ceros falsos.

## Carga en Power BI

1. *Obtener datos → Texto/CSV* con cada fichero de `data/model/`, o *Carpeta* apuntando a `data/model`.
2. Relaciones (de muchos a uno, filtro único):
   - `fact_*[fecha]` → `dim_fecha[fecha]`
   - `fact_*[territorio_id]` → `dim_territorio[territorio_id]`
   - `fact_alojamiento[indicador_id]` y `fact_aereo[indicador_id]` → `dim_indicador[indicador_id]`
3. Marca `dim_fecha` como tabla de fechas.
4. Medidas base (DAX):

```DAX
Viajeros =
CALCULATE ( SUM ( fact_alojamiento[valor] ), fact_alojamiento[indicador_id] = "viajeros" )

Pernoctaciones =
CALCULATE ( SUM ( fact_alojamiento[valor] ), fact_alojamiento[indicador_id] = "pernoctaciones" )

Estancia media = DIVIDE ( [Pernoctaciones], [Viajeros] )

Ocupación plazas % =
CALCULATE ( AVERAGE ( fact_alojamiento[valor] ),
            fact_alojamiento[indicador_id] = "ocupacion_plazas",
            fact_alojamiento[residencia] = "Total" ) / 100

Pasajeros aeropuerto = SUM ( fact_aereo[valor] )

Asientos programados = SUM ( fact_conectividad[asientos] )

Visitantes internacionales = SUM ( fact_frontur[visitantes] )
```

5. Comparativa con el año anterior, como en FOCUS:

```DAX
Viajeros año anterior =
CALCULATE ( [Viajeros], SAMEPERIODLASTYEAR ( dim_fecha[fecha] ) )

Viajeros % interanual = DIVIDE ( [Viajeros] - [Viajeros año anterior], [Viajeros año anterior] )
```

   Para que 2024 tenga año anterior, ejecuta el script con `-DesdeAnio 2023`.

6. Segmentadores recomendados: `dim_territorio[pais]`, `dim_territorio[nivel]` (selección única), `dim_territorio[region]`,
   `fact_alojamiento[tipo_alojamiento]`, `fact_alojamiento[residencia]` y `dim_fecha[anio]`.

## Configuración (`config/fuentes.psd1`)

- `Ambito`: `@('*')` (toda España) o una lista de comunidades. `IncluirTotalNacional` añade el nivel España.
- `CCAA` y `Provincias`: nombres canónicos y alias. Cada fuente escribe los nombres a su manera
  ("Balears, Illes", "Islas Baleares"…). Si una fuente trae un nombre nuevo, el script lo avisa
  (consulta `avisos` en `metadatos.json`) y basta con añadir el alias.
- `Zonas`: en qué provincias está cada zona turística. Lo usa el selector de destino del portal.
- `Aeropuertos` y `ConectividadSinAena`: provincia de cada aeropuerto y su nombre en el dataset de
  conectividad aérea.
- `Alojamiento` e `Indicadores`: qué endpoints se descargan y qué columnas pasan al modelo.

## Limitaciones conocidas

- **Turismo rural por zona turística**: Dataestur sólo publica zonas del Pirineo.
- **Puntos turísticos de apartamentos y campings**: el INE publica pocos y a menudo con secreto
  estadístico. Los de hoteles están mucho más completos (más de 100 municipios).
- **México**: el dato abierto de DataTur llega hasta diciembre de 2024, y sólo hay ocupación hotelera por
  destino (sin total nacional ni estatal, aeropuertos ni mercados emisores).
- **República Dominicana**: el Banco Central publica la tasa de ocupación por zona, pero no viajeros ni
  pernoctaciones. Los aeropuertos dan llegadas de pasajeros (no llegadas + salidas como AENA), así que no
  son comparables directamente con España. No hay nivel regional: el portal va de País a Destino.
- **Cruceros en México**: SEMAR publica la estadística mensual de cruceros por puerto (incluido Cozumel)
  en datos.gob.mx, pero sólo desde diciembre de 2025, un CSV por mes, y su servidor bloquea las descargas
  automáticas. No está incluido.
- **Ferrocarril**: los datos abiertos de Adif son de infraestructura, no de viajeros. Los de Renfe sólo
  tienen viajeros de Cercanías por franja horaria (foto fija de 2020), así que no se usan.
- **Conectividad de Tenerife**: el dataset agrega Tenerife Norte y Sur en un único destino, que se asigna
  a Tenerife Sur. A nivel de provincia o comunidad el total es correcto.
- **2026** llega hasta el último mes publicado (consulta `metadatos.json`). La conectividad aérea incluye
  asientos programados para meses futuros.
- **Viviendas de uso turístico** (oferta tipo Airbnb) no está incluida. Dataestur la tiene
  (`VIVIENDA_TURISTICA_INE_*`) y se podría añadir.
