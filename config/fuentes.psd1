@{
    # ------------------------------------------------------------------ ámbito
    # Comunidades autónomas que se incluyen (nombres canónicos de la sección CCAA de abajo).
    # '*' = toda España. Ejemplo para limitar: @('Galicia', 'Principado de Asturias')
    Ambito = @('*')

    # Incluir el total nacional de España (datos del nivel 'País', id 'es').
    IncluirTotalNacional = $true

    # ------------------------------------------------------------------ países
    # Id: código del país en el modelo. PrefijoRegion: prefijo del id de sus regiones.
    # EtiquetaRegion / EtiquetaProvincia: cómo se llaman esos niveles en el portal ($null = el país no lo tiene).
    Paises = @{
        'España' = @{ Id = 'es'; PrefijoRegion = 'ccaa'; EtiquetaRegion = 'Comunidad'; EtiquetaProvincia = 'Provincia'; TotalNacional = $true;  Fuentes = 'INE, AENA, Frontur (Dataestur)' }
        'México' = @{ Id = 'mx'; PrefijoRegion = 'est';  EtiquetaRegion = 'Estado';    EtiquetaProvincia = $null;       TotalNacional = $false; Fuentes = 'DataTur (SECTUR)' }
        'República Dominicana' = @{ Id = 'do'; PrefijoRegion = 'reg-do'; EtiquetaRegion = $null; EtiquetaProvincia = $null; TotalNacional = $true; Fuentes = 'Banco Central (BCRD), ASONAHORES'; EtiquetaPasajeros = 'Llegadas de pasajeros' }
    }

    # ------------------------------------------------------------------ República Dominicana (Banco Central)
    # Ficheros anuales del BCRD (sector turismo): turismo_ocupacion_<año>.xls (tasa de ocupación por zona,
    # fuente ASONAHORES) y lleg_total_<año>.xls (llegada de pasajeros por aeropuerto). Son .xls antiguos:
    # se leen con el proveedor Microsoft ACE OLEDB (viene con Office o con "Access Database Engine").
    # Zonas y Aeropuertos: patrón (texto sin tildes ni signos, en minúsculas) -> datos. 'Provincias' sólo sirve
    # para relacionar cada zona con sus aeropuertos.
    RepublicaDominicana = @{
        UrlBase             = 'https://cdn.bancentral.gov.do/documents/estadisticas/sector-turismo/documents/'
        IncluirAnioAnterior = $true
        Zonas = @{
            'santo domingo'         = @{ Nombre = 'Santo Domingo';            Provincias = @('Santo Domingo') }
            'boca chica|juan dolio' = @{ Nombre = 'Boca Chica / Juan Dolio';  Provincias = @('Santo Domingo', 'San Pedro de Macorís') }
            'romana|bayahibe'       = @{ Nombre = 'La Romana / Bayahíbe';     Provincias = @('La Romana') }
            'punta cana|bavaro'     = @{ Nombre = 'Punta Cana / Bávaro';      Provincias = @('La Altagracia') }
            'puerto plata'          = @{ Nombre = 'Puerto Plata';             Provincias = @('Puerto Plata') }
            'sosua|cabarete'        = @{ Nombre = 'Sosúa / Cabarete';         Provincias = @('Puerto Plata') }
            'samana'                = @{ Nombre = 'Samaná';                   Provincias = @('Samaná') }
            'santiago'              = @{ Nombre = 'Santiago';                 Provincias = @('Santiago') }
            'miches'                = @{ Nombre = 'Miches';                   Provincias = @('El Seibo', 'La Altagracia') }
        }
        Aeropuertos = @{
            'las americas'   = @{ Iata = 'SDQ'; Nombre = 'Las Américas';           Provincia = 'Santo Domingo' }
            'la isabela'     = @{ Iata = 'JBQ'; Nombre = 'La Isabela';             Provincia = 'Santo Domingo' }
            'punta cana'     = @{ Iata = 'PUJ'; Nombre = 'Punta Cana';             Provincia = 'La Altagracia' }
            'la romana'      = @{ Iata = 'LRM'; Nombre = 'La Romana';              Provincia = 'La Romana' }
            'puerto plata'   = @{ Iata = 'POP'; Nombre = 'Puerto Plata (Gregorio Luperón)'; Provincia = 'Puerto Plata' }
            'cibao'          = @{ Iata = 'STI'; Nombre = 'Cibao (Santiago)';       Provincia = 'Santiago' }
            'catey|samana'   = @{ Iata = 'AZS'; Nombre = 'El Catey (Samaná)';      Provincia = 'Samaná' }
            'maria montez'   = @{ Iata = 'BRX'; Nombre = 'María Montez (Barahona)'; Provincia = 'Barahona' }
        }
        # Llegadas por vía marítima (lleg_maritima_*.xls, fuente Autoridad Portuaria Dominicana): terminales.
        # Crucero = $false para los que no son de cruceros (ferri). Las filas de totales por ciudad
        # ("SANTO DOMINGO", "PUERTO PLATA", "TOTAL") se ignoran porque suman sus terminales.
        Puertos = @{
            'sans souci'      = @{ Nombre = 'Sans Souci (Santo Domingo)';  Provincias = @('Santo Domingo');  Crucero = $true }
            'don diego|ferry' = @{ Nombre = 'Don Diego (ferri)';           Provincias = @('Santo Domingo');  Crucero = $false }
            'amber cove'      = @{ Nombre = 'Amber Cove (Puerto Plata)';   Provincias = @('Puerto Plata');   Crucero = $true }
            'taino bay'       = @{ Nombre = 'Taíno Bay (Puerto Plata)';    Provincias = @('Puerto Plata');   Crucero = $true }
            '^la romana'      = @{ Nombre = 'La Romana';                   Provincias = @('La Romana');      Crucero = $true }
            'isla catalina'   = @{ Nombre = 'Isla Catalina';               Provincias = @('La Romana');      Crucero = $true }
            'samana'          = @{ Nombre = 'Samaná';                      Provincias = @('Samaná');         Crucero = $true }
            'cap cana'        = @{ Nombre = 'Cap Cana';                    Provincias = @('La Altagracia');  Crucero = $true }
            'isla saona'      = @{ Nombre = 'Isla Saona';                  Provincias = @('La Altagracia', 'La Romana'); Crucero = $true }
            'cabo rojo|pedernales' = @{ Nombre = 'Cabo Rojo (Pedernales)'; Provincias = @('Pedernales');     Crucero = $true }
        }
        PuertosIgnorar = '^(santo domingo|puerto plata|total)\b'
    }

    # ------------------------------------------------------------------ México (DataTur)
    # Ocupación hotelera de los 70 destinos monitoreados por DataTur (datos.gob.mx). El fichero se descarga
    # a mano: ver data/manual/mexico/LEEME.txt. Centros: nombre exacto en DataTur -> estado.
    # IncluirAnioAnterior: carga también el año previo al periodo para poder calcular variaciones.
    Mexico = @{
        Fichero             = 'data\manual\mexico\Base70centros.csv'
        IncluirAnioAnterior = $true
        Centros             = @{
            'Cozumel'   = 'Quintana Roo'
            'Querétaro' = 'Querétaro'
        }
    }

    # ------------------------------------------------------------------ CCAA
    # Nombre canónico -> patrón (sobre el texto sin tildes y en minúsculas) que reconoce
    # todas las variantes que usan las distintas fuentes ("Balears, Illes", "Islas Baleares", "Baleares (Illes)"...).
    CCAA = @{
        'Andalucía'                  = 'andaluc'
        'Aragón'                     = 'aragon'
        'Principado de Asturias'     = 'asturias'
        'Illes Balears'              = 'balear'
        'Canarias'                   = 'canarias'
        'Cantabria'                  = 'cantabria'
        'Castilla y León'            = 'castilla y leon'
        'Castilla-La Mancha'         = 'mancha'
        'Cataluña'                   = 'catalu'
        'Comunitat Valenciana'       = 'valencian'
        'Extremadura'                = 'extremadura'
        'Galicia'                    = 'galicia'
        'Comunidad de Madrid'        = 'madrid'
        'Región de Murcia'           = 'murcia'
        'Comunidad Foral de Navarra' = 'navarra'
        'País Vasco'                 = 'vasco'
        'La Rioja'                   = 'rioja'
        'Ceuta'                      = 'ceuta'
        'Melilla'                    = 'melilla'
    }

    # ------------------------------------------------------------------ provincias
    # Nombre canónico (el que usan los datos del INE) -> CCAA y alias que aparecen en otras fuentes.
    Provincias = @{
        'Almería'                = @{ CCAA = 'Andalucía'; Alias = @('Almeria') }
        'Cádiz'                  = @{ CCAA = 'Andalucía'; Alias = @() }
        'Córdoba'                = @{ CCAA = 'Andalucía'; Alias = @() }
        'Granada'                = @{ CCAA = 'Andalucía'; Alias = @() }
        'Huelva'                 = @{ CCAA = 'Andalucía'; Alias = @() }
        'Jaén'                   = @{ CCAA = 'Andalucía'; Alias = @() }
        'Málaga'                 = @{ CCAA = 'Andalucía'; Alias = @() }
        'Sevilla'                = @{ CCAA = 'Andalucía'; Alias = @() }
        'Huesca'                 = @{ CCAA = 'Aragón'; Alias = @() }
        'Teruel'                 = @{ CCAA = 'Aragón'; Alias = @() }
        'Zaragoza'               = @{ CCAA = 'Aragón'; Alias = @() }
        'Asturias'               = @{ CCAA = 'Principado de Asturias'; Alias = @() }
        'Illes Balears'          = @{ CCAA = 'Illes Balears'; Alias = @('Islas Baleares', 'Baleares', 'Balears, Illes', 'Balears (Illes)') }
        'Las Palmas'             = @{ CCAA = 'Canarias'; Alias = @('Palmas, Las', 'Palmas (Las)') }
        'Santa Cruz de Tenerife' = @{ CCAA = 'Canarias'; Alias = @() }
        'Cantabria'              = @{ CCAA = 'Cantabria'; Alias = @() }
        'Ávila'                  = @{ CCAA = 'Castilla y León'; Alias = @() }
        'Burgos'                 = @{ CCAA = 'Castilla y León'; Alias = @() }
        'León'                   = @{ CCAA = 'Castilla y León'; Alias = @() }
        'Palencia'               = @{ CCAA = 'Castilla y León'; Alias = @() }
        'Salamanca'              = @{ CCAA = 'Castilla y León'; Alias = @() }
        'Segovia'                = @{ CCAA = 'Castilla y León'; Alias = @() }
        'Soria'                  = @{ CCAA = 'Castilla y León'; Alias = @() }
        'Valladolid'             = @{ CCAA = 'Castilla y León'; Alias = @() }
        'Zamora'                 = @{ CCAA = 'Castilla y León'; Alias = @() }
        'Albacete'               = @{ CCAA = 'Castilla-La Mancha'; Alias = @() }
        'Ciudad Real'            = @{ CCAA = 'Castilla-La Mancha'; Alias = @() }
        'Cuenca'                 = @{ CCAA = 'Castilla-La Mancha'; Alias = @() }
        'Guadalajara'            = @{ CCAA = 'Castilla-La Mancha'; Alias = @() }
        'Toledo'                 = @{ CCAA = 'Castilla-La Mancha'; Alias = @() }
        'Barcelona'              = @{ CCAA = 'Cataluña'; Alias = @() }
        'Girona'                 = @{ CCAA = 'Cataluña'; Alias = @('Gerona') }
        'Lleida'                 = @{ CCAA = 'Cataluña'; Alias = @('Lérida') }
        'Tarragona'              = @{ CCAA = 'Cataluña'; Alias = @() }
        'Alicante/Alacant'       = @{ CCAA = 'Comunitat Valenciana'; Alias = @('Alicante', 'Alacant') }
        'Castellón/Castelló'     = @{ CCAA = 'Comunitat Valenciana'; Alias = @('Castellón', 'Castelló') }
        'Valencia/València'      = @{ CCAA = 'Comunitat Valenciana'; Alias = @('Valencia', 'València') }
        'Badajoz'                = @{ CCAA = 'Extremadura'; Alias = @() }
        'Cáceres'                = @{ CCAA = 'Extremadura'; Alias = @() }
        'A Coruña'               = @{ CCAA = 'Galicia'; Alias = @('La Coruña', 'Coruña, A', 'Coruña (A)') }
        'Lugo'                   = @{ CCAA = 'Galicia'; Alias = @() }
        'Ourense'                = @{ CCAA = 'Galicia'; Alias = @('Orense') }
        'Pontevedra'             = @{ CCAA = 'Galicia'; Alias = @() }
        'Madrid'                 = @{ CCAA = 'Comunidad de Madrid'; Alias = @() }
        'Murcia'                 = @{ CCAA = 'Región de Murcia'; Alias = @() }
        'Navarra'                = @{ CCAA = 'Comunidad Foral de Navarra'; Alias = @() }
        'Araba/Álava'            = @{ CCAA = 'País Vasco'; Alias = @('Álava', 'Alava', 'Araba') }
        'Bizkaia'                = @{ CCAA = 'País Vasco'; Alias = @('Vizcaya') }
        'Gipuzkoa'               = @{ CCAA = 'País Vasco'; Alias = @('Guipúzcoa', 'Guipuzcoa') }
        'La Rioja'               = @{ CCAA = 'La Rioja'; Alias = @('Rioja, La', 'Rioja (La)') }
        'Ceuta'                  = @{ CCAA = 'Ceuta'; Alias = @() }
        'Melilla'                = @{ CCAA = 'Melilla'; Alias = @() }
    }

    # ------------------------------------------------------------------ zonas turísticas
    # El INE no dice en qué provincias está cada zona. Patrón (sobre el nombre sin tildes, en minúsculas)
    # -> provincias. Sirve para el selector de destino del portal. Las zonas que no casen con ningún
    # patrón se muestran en toda su comunidad.
    Zonas = @{
        'mariña lucense|marina lucense' = @('Lugo')
        'costa da morte|rias altas'     = @('A Coruña')
        'rias baixas'                   = @('Pontevedra', 'A Coruña')
        'costa verde'                   = @('Asturias')
        'costa bizkaia'                 = @('Bizkaia')
        'guipuzkoa|gipuzkoa'            = @('Gipuzkoa')
        'pirineo vasco'                 = @('Gipuzkoa', 'Bizkaia')
        'pirineo navarro'               = @('Navarra')
        'pirineo aragones'              = @('Huesca')
        'pirineo catalan|pirineus'      = @('Lleida', 'Girona', 'Barcelona')
        'vall d.aran|terres de lleida'  = @('Lleida')
        'costa brava'                   = @('Girona')
        'costa daurada|terres de l.ebre' = @('Tarragona')
        'barcelona|garraf|maresme|cataluna central' = @('Barcelona')
        'costa azahar|costa de castellon' = @('Castellón/Castelló')
        'costa valencia'                = @('Valencia/València')
        'costa blanca'                  = @('Alicante/Alacant')
        'costa calida'                  = @('Murcia')
        'costa de almeria'              = @('Almería')
        'costa tropical'                = @('Granada')
        'costa del sol'                 = @('Málaga')
        'costa de la luz \(huelva\)'    = @('Huelva')
        'costa de la luz de cadiz'      = @('Cádiz')
        'gran canaria|lanzarote|fuerteventura' = @('Las Palmas')
        'tenerife|gomera|la palma|hierro' = @('Santa Cruz de Tenerife')
        'mallorca|menorca|ibiza|formentera|palma - calvia' = @('Illes Balears')
        'norte de extremadura'          = @('Cáceres')
        # Parques naturales y nacionales (zonas de apartamentos, campings y turismo rural)
        'sierra nevada'                 = @('Granada', 'Almería')
        'grazalema'                     = @('Cádiz', 'Málaga')
        'hornachuelos'                  = @('Córdoba')
        'sierra de las nieves'          = @('Málaga')
        'cazorla'                       = @('Jaén')
        'donana'                        = @('Huelva', 'Sevilla', 'Cádiz')
        'alcornocales'                  = @('Cádiz', 'Málaga')
        'guara|ordesa'                  = @('Huesca')
        'guadarrama'                    = @('Madrid', 'Segovia')
        'calderona'                     = @('Valencia/València', 'Castellón/Castelló')
        'mariola'                       = @('Alicante/Alacant', 'Valencia/València')
        'garrotxa|aiguamolls'           = @('Girona')
        'aiguestortes|alt pirineu'      = @('Lleida')
        'cadi-moixero'                  = @('Lleida', 'Barcelona', 'Girona')
    }

    # ------------------------------------------------------------------ aeropuertos
    # Nombre en AENA_DESTINOS_DL -> datos. 'Conectividad' = ciudad destino en CONECTIVIDAD_AEREA_CAPACIDAD_DL
    # ($null si no tiene). La conectividad de "Tenerife" agrega Tenerife Norte y Sur: se asigna a Tenerife Sur.
    Aeropuertos = @{
        'A Coruña'              = @{ Iata = 'LCG'; Nombre = 'A Coruña';                       Provincia = 'A Coruña';               Conectividad = 'Coruña, A' }
        'Albacete'              = @{ Iata = 'ABC'; Nombre = 'Albacete';                       Provincia = 'Albacete';               Conectividad = 'Albacete' }
        'Algeciras'             = @{ Iata = 'AEI'; Nombre = 'Helipuerto de Algeciras';        Provincia = 'Cádiz';                  Conectividad = $null }
        'Alicante-Elche'        = @{ Iata = 'ALC'; Nombre = 'Alicante-Elche Miguel Hernández'; Provincia = 'Alicante/Alacant';      Conectividad = 'Alacant/Alicante' }
        'Almeria'               = @{ Iata = 'LEI'; Nombre = 'Almería';                        Provincia = 'Almería';                Conectividad = 'Almería' }
        'AS Madrid-Barajas'     = @{ Iata = 'MAD'; Nombre = 'Adolfo Suárez Madrid-Barajas';   Provincia = 'Madrid';                 Conectividad = 'Madrid' }
        'Asturias'              = @{ Iata = 'OVD'; Nombre = 'Asturias';                       Provincia = 'Asturias';               Conectividad = 'Oviedo' }
        'Badajoz'               = @{ Iata = 'BJZ'; Nombre = 'Badajoz';                        Provincia = 'Badajoz';                Conectividad = 'Badajoz' }
        'Bilbao'                = @{ Iata = 'BIO'; Nombre = 'Bilbao';                         Provincia = 'Bizkaia';                Conectividad = 'Bilbao' }
        'Burgos'                = @{ Iata = 'RGS'; Nombre = 'Burgos';                         Provincia = 'Burgos';                 Conectividad = 'Burgos' }
        'Ceuta'                 = @{ Iata = 'JCU'; Nombre = 'Helipuerto de Ceuta';            Provincia = 'Ceuta';                  Conectividad = $null }
        'CM Lanzarote'          = @{ Iata = 'ACE'; Nombre = 'César Manrique-Lanzarote';       Provincia = 'Las Palmas';             Conectividad = 'Lanzarote' }
        'Cordoba'               = @{ Iata = 'ODB'; Nombre = 'Córdoba';                        Provincia = 'Córdoba';                Conectividad = 'Córdoba' }
        'El Hierro'             = @{ Iata = 'VDE'; Nombre = 'El Hierro';                      Provincia = 'Santa Cruz de Tenerife'; Conectividad = 'Valverde' }
        'FGL Granada-Jaen'      = @{ Iata = 'GRX'; Nombre = 'F. García Lorca Granada-Jaén';   Provincia = 'Granada';                Conectividad = 'Granada' }
        'Fuerteventura'         = @{ Iata = 'FUE'; Nombre = 'Fuerteventura';                  Provincia = 'Las Palmas';             Conectividad = 'Fuerteventura' }
        'Girona-Costa Brava'    = @{ Iata = 'GRO'; Nombre = 'Girona-Costa Brava';             Provincia = 'Girona';                 Conectividad = 'Girona' }
        'Gran Canaria'          = @{ Iata = 'LPA'; Nombre = 'Gran Canaria';                   Provincia = 'Las Palmas';             Conectividad = 'Palmas de Gran Canaria, Las' }
        'Huesca-Pirineos'       = @{ Iata = 'HSK'; Nombre = 'Huesca-Pirineos';                Provincia = 'Huesca';                 Conectividad = 'Huesca' }
        'Ibiza'                 = @{ Iata = 'IBZ'; Nombre = 'Ibiza';                          Provincia = 'Illes Balears';          Conectividad = 'Ibiza' }
        'Jerez de la Frontera'  = @{ Iata = 'XRY'; Nombre = 'Jerez de la Frontera';           Provincia = 'Cádiz';                  Conectividad = 'Jerez de la Frontera' }
        'JT Barcelona-El Prat'  = @{ Iata = 'BCN'; Nombre = 'Josep Tarradellas Barcelona-El Prat'; Provincia = 'Barcelona';         Conectividad = 'Barcelona' }
        'La Gomera'             = @{ Iata = 'GMZ'; Nombre = 'La Gomera';                      Provincia = 'Santa Cruz de Tenerife'; Conectividad = 'San Sebastián de la Gomera' }
        'La Palma'              = @{ Iata = 'SPC'; Nombre = 'La Palma';                       Provincia = 'Santa Cruz de Tenerife'; Conectividad = 'Santa Cruz de la Palma' }
        'Leon'                  = @{ Iata = 'LEN'; Nombre = 'León';                           Provincia = 'León';                   Conectividad = 'León' }
        'Logroño'               = @{ Iata = 'RJL'; Nombre = 'Logroño-Agoncillo';              Provincia = 'La Rioja';               Conectividad = 'Logroño' }
        'Madrid-Cuatro Vientos' = @{ Iata = 'MCV'; Nombre = 'Madrid-Cuatro Vientos';          Provincia = 'Madrid';                 Conectividad = $null }
        'Madrid-Torrejón'       = @{ Iata = 'TOJ'; Nombre = 'Madrid-Torrejón';                Provincia = 'Madrid';                 Conectividad = $null }
        'Malaga-Costa del Sol'  = @{ Iata = 'AGP'; Nombre = 'Málaga-Costa del Sol';           Provincia = 'Málaga';                 Conectividad = 'Málaga' }
        'Melilla'               = @{ Iata = 'MLN'; Nombre = 'Melilla';                        Provincia = 'Melilla';                Conectividad = 'Melilla' }
        'Menorca'               = @{ Iata = 'MAH'; Nombre = 'Menorca';                        Provincia = 'Illes Balears';          Conectividad = 'Menorca' }
        'Murcia-San Javier'     = @{ Iata = 'MJV'; Nombre = 'Murcia-San Javier';              Provincia = 'Murcia';                 Conectividad = $null }
        'P. Mallorca'           = @{ Iata = 'PMI'; Nombre = 'Palma de Mallorca';              Provincia = 'Illes Balears';          Conectividad = 'Mallorca' }
        'Pamplona'              = @{ Iata = 'PNA'; Nombre = 'Pamplona';                       Provincia = 'Navarra';                Conectividad = 'Pamplona/Iruña' }
        'Región de Murcia IA'   = @{ Iata = 'RMU'; Nombre = 'Internacional Región de Murcia'; Provincia = 'Murcia';                 Conectividad = 'Murcia' }
        'Reus'                  = @{ Iata = 'REU'; Nombre = 'Reus';                           Provincia = 'Tarragona';              Conectividad = 'Reus' }
        'Sabadell'              = @{ Iata = 'QSA'; Nombre = 'Sabadell';                       Provincia = 'Barcelona';              Conectividad = $null }
        'Salamanca'             = @{ Iata = 'SLM'; Nombre = 'Salamanca';                      Provincia = 'Salamanca';              Conectividad = 'Salamanca' }
        'San Sebastian'         = @{ Iata = 'EAS'; Nombre = 'San Sebastián';                  Provincia = 'Gipuzkoa';               Conectividad = 'Donostia/San Sebastián' }
        'Santiago RC'           = @{ Iata = 'SCQ'; Nombre = 'Santiago-Rosalía de Castro';     Provincia = 'A Coruña';               Conectividad = 'Santiago de Compostela' }
        'SB Santander'          = @{ Iata = 'SDR'; Nombre = 'Seve Ballesteros-Santander';     Provincia = 'Cantabria';              Conectividad = 'Santander' }
        'Sevilla'               = @{ Iata = 'SVQ'; Nombre = 'Sevilla';                        Provincia = 'Sevilla';                Conectividad = 'Sevilla' }
        'Son Bonet'             = @{ Iata = 'SBO'; Nombre = 'Son Bonet';                      Provincia = 'Illes Balears';          Conectividad = $null }
        'Tenerife Norte CL'     = @{ Iata = 'TFN'; Nombre = 'Tenerife Norte-Ciudad de La Laguna'; Provincia = 'Santa Cruz de Tenerife'; Conectividad = $null }
        'Tenerife Sur'          = @{ Iata = 'TFS'; Nombre = 'Tenerife Sur';                   Provincia = 'Santa Cruz de Tenerife'; Conectividad = 'Tenerife' }
        'Valencia'              = @{ Iata = 'VLC'; Nombre = 'Valencia';                       Provincia = 'Valencia/València';      Conectividad = 'València' }
        'Valladolid'            = @{ Iata = 'VLL'; Nombre = 'Valladolid';                     Provincia = 'Valladolid';             Conectividad = 'Valladolid' }
        'Vigo'                  = @{ Iata = 'VGO'; Nombre = 'Vigo';                           Provincia = 'Pontevedra';             Conectividad = 'Vigo' }
        'Vitoria'               = @{ Iata = 'VIT'; Nombre = 'Vitoria';                        Provincia = 'Araba/Álava';            Conectividad = 'Vitoria-Gasteiz' }
        'Zaragoza'              = @{ Iata = 'ZAZ'; Nombre = 'Zaragoza';                       Provincia = 'Zaragoza';               Conectividad = 'Zaragoza' }
    }

    # Puertos (PUERTOS_DL de Dataestur, por autoridad portuaria): patrón del nombre -> provincia.
    # Se cargan los cruceristas y las escalas de cruceros (los pasajeros totales incluyen las líneas regulares).
    Puertos = @{
        'a coruna'               = 'A Coruña'
        'ferrol'                 = 'A Coruña'
        'marin'                  = 'Pontevedra'
        'vigo'                   = 'Pontevedra'
        'vilagarcia'             = 'Pontevedra'
        'aviles'                 = 'Asturias'
        'gijon'                  = 'Asturias'
        'santander'              = 'Cantabria'
        'bilbao'                 = 'Bizkaia'
        'pasaia'                 = 'Gipuzkoa'
        'barcelona'              = 'Barcelona'
        'tarragona'              = 'Tarragona'
        'castellon'              = 'Castellón/Castelló'
        'valencia'               = 'Valencia/València'
        'alicante'               = 'Alicante/Alacant'
        'cartagena'              = 'Murcia'
        'almeria'                = 'Almería'
        'motril'                 = 'Granada'
        'malaga'                 = 'Málaga'
        'algeciras'              = 'Cádiz'
        'bahia de cadiz'         = 'Cádiz'
        'sevilla'                = 'Sevilla'
        'huelva'                 = 'Huelva'
        'baleares'               = 'Illes Balears'
        'las palmas'             = 'Las Palmas'
        'santa cruz de tenerife' = 'Santa Cruz de Tenerife'
        'ceuta'                  = 'Ceuta'
        'melilla'                = 'Melilla'
    }

    # Destinos de conectividad aérea sin aeropuerto de AENA (aeropuertos autonómicos o privados) -> provincia.
    ConectividadSinAena = @{
        'Castelló de la Plana' = @{ Id = 'aep-cdt'; Nombre = 'Castellón (no AENA)';          Provincia = 'Castellón/Castelló' }
        'Lleida'               = @{ Id = 'aep-ild'; Nombre = 'Lleida-Alguaire (no AENA)';    Provincia = 'Lleida' }
        'Seu d''Urgell, La'    = @{ Id = 'aep-leu'; Nombre = 'Andorra-La Seu (no AENA)';     Provincia = 'Lleida' }
        'Teruel'               = @{ Id = 'aep-tev'; Nombre = 'Teruel (no AENA)';             Provincia = 'Teruel' }
        'Huelva'               = @{ Id = 'aep-hue'; Nombre = 'Huelva (destino aéreo)';       Provincia = 'Huelva' }
        'Cádiz'                = @{ Id = 'aep-cad'; Nombre = 'Cádiz (destino aéreo)';        Provincia = 'Cádiz' }
    }

    # ------------------------------------------------------------------ datasets de ocupación (INE vía Dataestur)
    #   Param: parámetro territorial al que se pasa 'Todos' (una sola descarga para toda España).
    Alojamiento = @(
        @{ Endpoint = 'EOH_CCAA_DL';        Tipo = 'Hotel';                 Nivel = 'CCAA';            Param = 'CCAA' }
        @{ Endpoint = 'EOH_PROV_DL';        Tipo = 'Hotel';                 Nivel = 'Provincia';       Param = 'Provincia' }
        @{ Endpoint = 'EOH_ZONA_TUR_DL';    Tipo = 'Hotel';                 Nivel = 'Zona turística';  Param = 'CCAA' }
        @{ Endpoint = 'EOH_PUNT_TUR_DL';    Tipo = 'Hotel';                 Nivel = 'Punto turístico'; Param = 'Provincia' }
        @{ Endpoint = 'EOAP_CCAA_DL';       Tipo = 'Apartamento turístico'; Nivel = 'CCAA';            Param = 'CCAA' }
        @{ Endpoint = 'EOAP_PROVINCIA_DL';  Tipo = 'Apartamento turístico'; Nivel = 'Provincia';       Param = 'Provincia' }
        @{ Endpoint = 'EOAP_ZONA_TUR_DL';   Tipo = 'Apartamento turístico'; Nivel = 'Zona turística';  Param = 'CCAA' }
        @{ Endpoint = 'EOAP_PUNT_TUR_DL';   Tipo = 'Apartamento turístico'; Nivel = 'Punto turístico'; Param = 'Provincia' }
        @{ Endpoint = 'EOAC_CCAA_DL';       Tipo = 'Camping';               Nivel = 'CCAA';            Param = 'CCAA' }
        @{ Endpoint = 'EOAC_PROVINCIA_DL';  Tipo = 'Camping';               Nivel = 'Provincia';       Param = 'Provincia' }
        @{ Endpoint = 'EOAC_ZONA_TUR_DL';   Tipo = 'Camping';               Nivel = 'Zona turística';  Param = 'CCAA' }
        @{ Endpoint = 'EOAC_PUNT_TUR_DL';   Tipo = 'Camping';               Nivel = 'Punto turístico'; Param = 'Provincia' }
        @{ Endpoint = 'EOTR_CCAA_DL';       Tipo = 'Turismo rural';         Nivel = 'CCAA';            Param = 'CCAA' }
        @{ Endpoint = 'EOTR_PROVINCIA_DL';  Tipo = 'Turismo rural';         Nivel = 'Provincia';       Param = 'Provincia' }
        @{ Endpoint = 'EOTR_ZONA_TUR_DL';   Tipo = 'Turismo rural';         Nivel = 'Zona turística';  Param = $null }
        @{ Endpoint = 'EOAL_CCAA_DL';       Tipo = 'Albergue';              Nivel = 'CCAA';            Param = 'CCAA' }
    )

    # Columnas de la API -> indicador del modelo.
    # Las de oferta y grado de ocupación sólo se publican en las filas con residencia 'Total'.
    Indicadores = @(
        @{ Columna = 'VIAJEROS';                      Id = 'viajeros';                  Nombre = 'Viajeros';                                Unidad = 'personas';      Agregacion = 'suma';  Solo_Total = $false }
        @{ Columna = 'PERNOCTACIONES';                Id = 'pernoctaciones';            Nombre = 'Pernoctaciones';                          Unidad = 'noches';        Agregacion = 'suma';  Solo_Total = $false }
        @{ Columna = 'ESTANCIA_MEDIA';                Id = 'estancia_media';            Nombre = 'Estancia media';                          Unidad = 'días';          Agregacion = 'ratio'; Solo_Total = $false }
        @{ Columna = 'ESTABLECIMIENTOS_ESTIMADOS';    Id = 'establecimientos';          Nombre = 'Establecimientos abiertos estimados';     Unidad = 'establecimientos'; Agregacion = 'suma'; Solo_Total = $true }
        @{ Columna = 'APARTAMENTOS_ESTIMADOS';        Id = 'apartamentos';              Nombre = 'Apartamentos estimados';                  Unidad = 'apartamentos';  Agregacion = 'suma';  Solo_Total = $true }
        @{ Columna = 'HABITACIONES_ESTIMADAS';        Id = 'habitaciones';              Nombre = 'Habitaciones estimadas';                  Unidad = 'habitaciones';  Agregacion = 'suma';  Solo_Total = $true }
        @{ Columna = 'PLAZAS_ESTIMADAS';              Id = 'plazas';                    Nombre = 'Plazas estimadas';                        Unidad = 'plazas';        Agregacion = 'suma';  Solo_Total = $true }
        @{ Columna = 'PARCELAS';                      Id = 'parcelas';                  Nombre = 'Parcelas';                                Unidad = 'parcelas';      Agregacion = 'suma';  Solo_Total = $true }
        @{ Columna = 'NUM_PARCELAS_OCUPADAS';         Id = 'parcelas_ocupadas';         Nombre = 'Parcelas ocupadas';                       Unidad = 'parcelas';      Agregacion = 'suma';  Solo_Total = $true }
        @{ Columna = 'GRADO_OCUPA_PLAZAS';            Id = 'ocupacion_plazas';          Nombre = 'Grado de ocupación por plazas';           Unidad = '%';             Agregacion = 'ratio'; Solo_Total = $true }
        @{ Columna = 'GRADO_OCUPA_PLAZAS_FIN_SEMANA'; Id = 'ocupacion_plazas_finde';    Nombre = 'Grado de ocupación por plazas (fin de semana)'; Unidad = '%';     Agregacion = 'ratio'; Solo_Total = $true }
        @{ Columna = 'GRADO_OCUPA_POR_HABITACIONES';  Id = 'ocupacion_habitaciones';    Nombre = 'Grado de ocupación por habitaciones';     Unidad = '%';             Agregacion = 'ratio'; Solo_Total = $true }
        @{ Columna = 'GRADO_OCUPA_HABITACIONES';      Id = 'ocupacion_habitaciones';    Nombre = 'Grado de ocupación por habitaciones';     Unidad = '%';             Agregacion = 'ratio'; Solo_Total = $true }
        @{ Columna = 'GRADO_OCUPA_APART';             Id = 'ocupacion_apartamentos';    Nombre = 'Grado de ocupación por apartamentos';     Unidad = '%';             Agregacion = 'ratio'; Solo_Total = $true }
        @{ Columna = 'GRADO_OCUPA_APART_FIN_SEMANA';  Id = 'ocupacion_apartamentos_finde'; Nombre = 'Grado de ocupación por apartamentos (fin de semana)'; Unidad = '%'; Agregacion = 'ratio'; Solo_Total = $true }
        @{ Columna = 'GRADO_OCUPA_PARCELAS';          Id = 'ocupacion_parcelas';        Nombre = 'Grado de ocupación por parcelas';         Unidad = '%';             Agregacion = 'ratio'; Solo_Total = $true }
        @{ Columna = 'GRADO_OCUPA_PARCELAS_FIN_SEMANA'; Id = 'ocupacion_parcelas_finde'; Nombre = 'Grado de ocupación por parcelas (fin de semana)'; Unidad = '%';   Agregacion = 'ratio'; Solo_Total = $true }
        @{ Columna = 'PERSONAL_EMPLEADO';             Id = 'personal_empleado';         Nombre = 'Personal empleado';                       Unidad = 'personas';      Agregacion = 'suma';  Solo_Total = $true }
    )
}
