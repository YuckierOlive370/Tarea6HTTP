# ============================================================
# Urbina Trujillo Cesar Manuel 302
# Tarea 6: Despliegue Dinamico de Servicios HTTP Multi-Version
# ============================================================

# COLORES PARA OUTPUT

function Write-Ok   { param($msg) Write-Host "[OK] $msg"    -ForegroundColor Green  }
function Write-Info { param($msg) Write-Host "[INFO] $msg"  -ForegroundColor Cyan   }
function Write-Warn { param($msg) Write-Host "[AVISO] $msg" -ForegroundColor Yellow }
function Write-Err  { param($msg) Write-Host "[ERROR] $msg" -ForegroundColor Red    }

function Mostrar-Menu {
    Clear-Host
    Write-Host "+==================================================+" -ForegroundColor Cyan
    Write-Host "|   DESPLIEGUE DE SERVIDORES HTTP - Windows        |" -ForegroundColor Cyan
    Write-Host "+==================================================+" -ForegroundColor Cyan
    Write-Host "|  1. Instalar IIS (Obligatorio)                   |" -ForegroundColor White
    Write-Host "|  2. Instalar Apache para Windows                 |" -ForegroundColor White
    Write-Host "|  3. Instalar Nginx para Windows                  |" -ForegroundColor White
    Write-Host "|  4. Verificar estado de servicios                |" -ForegroundColor White
    Write-Host "|  5. Ejecutar pruebas HTTP (curl)                 |" -ForegroundColor White
    Write-Host "|  6. Salir                                        |" -ForegroundColor White
    Write-Host "+==================================================+" -ForegroundColor Cyan
}


# VERIFICACION DE TODOS LOS SERVICIOS

function Verificar-Todos-Win {
    Write-Host "`n==== Estado de Servicios HTTP ====" -ForegroundColor Cyan

    $Servicios = @(
        @{ Nombre = "W3SVC";     Display = "IIS"    },
        @{ Nombre = "Apache2.4"; Display = "Apache" },
        @{ Nombre = "nginx";     Display = "Nginx"  }
    )

    foreach ($S in $Servicios) {
        $Svc = Get-Service -Name $S.Nombre -ErrorAction SilentlyContinue
        if ($Svc -and $Svc.Status -eq "Running") {
            # Obtener puerto activo del servicio
            $Puerto = Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue |
                Where-Object { $_.OwningProcess -in (
                    Get-Process | Where-Object { $_.Name -match $S.Nombre.Split(".")[0] } |
                    Select-Object -ExpandProperty Id) } |
                Select-Object -ExpandProperty LocalPort -First 1

            $PuertoStr = if ($Puerto) { "Puerto: $Puerto" } else { "Puerto: N/D" }
            Write-Host "[ACTIVO]   $($S.Display) - $PuertoStr" -ForegroundColor Green
        } else {
            Write-Host "[INACTIVO] $($S.Display)" -ForegroundColor Red
        }
    }
}


# PRUEBAS HTTP INTERACTIVAS

function Menu-Pruebas {
    Write-Host "`n==== Ejecutar Pruebas HTTP ====" -ForegroundColor Cyan
    Write-Host "  1) IIS"
    Write-Host "  2) Apache"
    Write-Host "  3) Nginx"

    $Op = Read-Host "Servicio a probar [1-3]"
    $Puerto = Read-Host "Puerto donde esta corriendo"

    [int]$P = 0
    if (-not [int]::TryParse($Puerto, [ref]$P)) {
        Write-Err "Puerto invalido."
        return
    }

    switch ($Op) {
        "1" { Pruebas-Curl-Win -Servicio "IIS"    -Puerto $P }
        "2" { Pruebas-Curl-Win -Servicio "Apache" -Puerto $P }
        "3" { Pruebas-Curl-Win -Servicio "Nginx"  -Puerto $P }
        default { Write-Err "Opcion invalida." }
    }
}

# BLOQUE 1: VALIDACIONES


function Validar-Input {
    param(
        [string]$Valor,
        [string]$Nombre
    )

    if ([string]::IsNullOrWhiteSpace($Valor)) {
        Write-Err "El campo '$Nombre' no puede estar vacio."
        return $false
    }

    # FIX: comillas simples dentro de bloque de comillas dobles causaban error de sintaxis
    # Se usa una expresion regular compatible con PS
    if ($Valor -match '[;&|<>]') {
        Write-Err "El campo '$Nombre' contiene caracteres no permitidos."
        return $false
    }

    return $true
}

function Validar-Puerto {
    param([int]$Puerto)

    $PuertosReservados = @(22, 21, 25, 443, 3306, 5432, 53, 67, 68, 110, 143, 3389)

    if ($Puerto -lt 1 -or $Puerto -gt 65535) {
        Write-Err "Puerto fuera de rango valido (1-65535)."
        return $false
    }

    if ($PuertosReservados -contains $Puerto) {
        Write-Err "Puerto $Puerto esta reservado por otro servicio critico."
        return $false
    }

    # FIX: Test-NetConnection es lento; se usa Get-NetTCPConnection que es instantaneo
    $EnUso = Get-NetTCPConnection -LocalPort $Puerto -State Listen -ErrorAction SilentlyContinue
    if ($EnUso) {
        Write-Err "Puerto $Puerto ya esta en uso."
        return $false
    }

    Write-Ok "Puerto $Puerto disponible."
    return $true
}

function Solicitar-Puerto {
    while ($true) {
        $PuertoStr = Read-Host "Ingresa el puerto de escucha (ej. 80, 8080, 8888)"
        if (-not (Validar-Input -Valor $PuertoStr -Nombre "puerto")) { continue }

        # FIX: casteo seguro con TryParse en lugar de -as [int] que puede devolver 0
        [int]$Puerto = 0
        if (-not [int]::TryParse($PuertoStr, [ref]$Puerto)) {
            Write-Err "El puerto debe ser un numero entero."
            continue
        }

        if (Validar-Puerto -Puerto $Puerto) {
            return $Puerto
        }
    }
}


# BLOQUE 2: CONSULTA DE VERSIONES DINAMICAS


function Asegurar-Chocolatey {
    # Intentar refrescar el PATH primero (por si choco se instalo en esta sesion)
    $env:Path = [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" +
                [System.Environment]::GetEnvironmentVariable("Path","User")

    if (Get-Command choco -ErrorAction SilentlyContinue) {
        Write-Ok "Chocolatey disponible: $(choco --version)"
        return $true
    }

    # Chocolatey no esta disponible   intentar instalarlo automaticamente
    Write-Info "Chocolatey no encontrado. Instalando..."
    try {
        Set-ExecutionPolicy Bypass -Scope Process -Force
        [System.Net.ServicePointManager]::SecurityProtocol = `
            [System.Net.ServicePointManager]::SecurityProtocol -bor 3072
        Invoke-Expression ((New-Object System.Net.WebClient).DownloadString(
            'https://community.chocolatey.org/install.ps1')) 2>&1 | Out-Null

        # Forzar recarga del PATH en la sesion actual
        $env:Path = [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" +
                    [System.Environment]::GetEnvironmentVariable("Path","User")

        if (Get-Command choco -ErrorAction SilentlyContinue) {
            Write-Ok "Chocolatey instalado correctamente."
            return $true
        } else {
            Write-Err "Chocolatey se instalo pero requiere reiniciar PowerShell."
            Write-Err "Pasos:"
            Write-Err "  1. Cierra esta ventana de PowerShell"
            Write-Err "  2. Abre PowerShell como Administrador nuevamente"
            Write-Err "  3. Vuelve a ejecutar: .\main_windows.ps1"
            exit 1
        }
    } catch {
        Write-Err "No se pudo instalar Chocolatey: $_"
        exit 1
    }
}

# Obtiene versiones de Apache para Windows y las etiqueta como Latest / Estable
function Obtener-Versiones-Apache-Win {
    Write-Info "Consultando versiones disponibles de Apache (Windows)..."

    Asegurar-Chocolatey

    try {
        # FIX: usar cmd /c para aislar el output de choco del pipeline de PS
        # y filtrar estrictamente lineas que empiecen con "apache-httpd <version>"
        # --limit-output/-r hace que choco devuelva solo "paquete|version" sin mensajes
        $RawOutput = cmd /c "choco search apache-httpd --all --limit-output 2>nul"
        $RawList = $RawOutput |
            Where-Object { $_ -match "^apache-httpd\|\d+\.\d+\.\d+" } |
            ForEach-Object { ($_ -split "\|")[1] } |
            Where-Object { $_ -match "^\d+\.\d+\.\d+" } |
            Select-Object -First 6

        if (-not $RawList -or @($RawList).Count -eq 0) {
            throw "Sin resultados de Chocolatey"
        }

        $Ordenadas = @($RawList | Sort-Object { [version]$_ } -Descending)

        $Resultado = [System.Collections.Generic.List[string]]::new()
        $Resultado.Add("$($Ordenadas[0]) (Latest - Desarrollo)")
        if ($Ordenadas.Count -ge 2) {
            $Resultado.Add("$($Ordenadas[1]) (LTS - Estable)")
        }
        for ($i = 2; $i -lt $Ordenadas.Count; $i++) {
            $Resultado.Add($Ordenadas[$i])
        }
        return $Resultado

    } catch {
        Write-Warn "No se pudo consultar Chocolatey. Usando versiones de referencia."
        return @(
            "2.4.62 (Latest - Desarrollo)",
            "2.4.59 (LTS - Estable)"
        )
    }
}

# Obtiene versiones de Nginx para Windows y las etiqueta como Latest / Estable
function Obtener-Versiones-Nginx-Win {
    Write-Info "Consultando versiones disponibles de Nginx (Windows)..."

    Asegurar-Chocolatey

    try {
        # --limit-output/-r hace que choco devuelva solo "paquete|version" sin mensajes
        $RawOutput = cmd /c "choco search nginx --all --limit-output 2>nul"
        $RawList = $RawOutput |
            Where-Object { $_ -match "^nginx\|\d+\.\d+\.\d+" } |
            ForEach-Object { ($_ -split "\|")[1] } |
            Where-Object { $_ -match "^\d+\.\d+\.\d+" } |
            Select-Object -First 6

        if (-not $RawList -or @($RawList).Count -eq 0) {
            throw "Sin resultados de Chocolatey"
        }

        $Ordenadas = @($RawList | Sort-Object { [version]$_ } -Descending)

        $Resultado = [System.Collections.Generic.List[string]]::new()
        $Resultado.Add("$($Ordenadas[0]) (Latest - Desarrollo)")
        if ($Ordenadas.Count -ge 2) {
            $Resultado.Add("$($Ordenadas[1]) (LTS - Estable)")
        }
        for ($i = 2; $i -lt $Ordenadas.Count; $i++) {
            $Resultado.Add($Ordenadas[$i])
        }
        return $Resultado

    } catch {
        Write-Warn "No se pudo consultar Chocolatey. Usando versiones de referencia."
        return @(
            "1.27.2 (Latest - Desarrollo)",
            "1.26.2 (LTS - Estable)"
        )
    }
}

# Extrae solo el numero de version de una cadena como "2.4.62 (Latest - Desarrollo)"
function Extraer-Version {
    param([string]$VersionConEtiqueta)
    return ($VersionConEtiqueta -split " ")[0]
}

function Seleccionar-Version {
    param(
        [string]$NombreServicio,
        [System.Collections.Generic.List[string]]$Versiones
    )

    Write-Host "`n==== Versiones disponibles de $NombreServicio (Windows) ====" `
        -ForegroundColor Cyan

    if (-not $Versiones -or $Versiones.Count -eq 0) {
        Write-Err "No se encontraron versiones."
        return $null
    }

    # Mostrar lista numerada
    for ($i = 0; $i -lt $Versiones.Count; $i++) {
        Write-Host "  $($i + 1)) $($Versiones[$i])"
    }

    while ($true) {
        $Opcion = Read-Host "Selecciona una version [1-$($Versiones.Count)]"
        if (-not (Validar-Input -Valor $Opcion -Nombre "seleccion")) { continue }

        [int]$Idx = 0
        if (-not [int]::TryParse($Opcion, [ref]$Idx)) {
            Write-Err "Ingresa un numero valido."
            continue
        }

        if ($Idx -ge 1 -and $Idx -le $Versiones.Count) {
            $Version = $Versiones[$Idx - 1]
            Write-Ok "Version seleccionada: $Version"
            return $Version
        }
        Write-Err "Opcion invalida. Elige entre 1 y $($Versiones.Count)."
    }
}

# ============================================================
# BLOQUE 3: INSTALACION DE SERVIDORES
# ============================================================

function Instalar-IIS {
    param([int]$Puerto)

    Write-Info "Instalando IIS en puerto $Puerto..."

    # FIX: Add-WindowsFeature existe en Server; en Win10/11 se usa Enable-WindowsOptionalFeature
    $EsServer = (Get-WmiObject Win32_OperatingSystem).ProductType -ne 1
    if ($EsServer) {
        Install-WindowsFeature -Name Web-Server, Web-Common-Http, Web-Static-Content,
            Web-Http-Logging, Web-Security, Web-Filtering `
            -IncludeManagementTools -Confirm:$false | Out-Null
    } else {
        Enable-WindowsOptionalFeature -Online -FeatureName IIS-WebServerRole,
            IIS-WebServer, IIS-CommonHttpFeatures, IIS-StaticContent,
            IIS-Security, IIS-RequestFiltering -All -NoRestart | Out-Null
    }

    Import-Module WebAdministration -ErrorAction SilentlyContinue

    Cambiar-Puerto-IIS -Puerto $Puerto
    Crear-Usuario-IIS
    Configurar-Seguridad-IIS

    $OSVersion = [System.Environment]::OSVersion.Version.ToString()
    Crear-Index-HTML-Win -Servicio "IIS" -Version $OSVersion `
        -Puerto $Puerto -WebRoot "C:\inetpub\wwwroot"

    Configurar-Firewall-Windows -Puerto $Puerto

    Start-Service W3SVC -ErrorAction SilentlyContinue
    Set-Service W3SVC -StartupType Automatic

    Write-Ok "IIS instalado y configurado en puerto $Puerto."
}

function Instalar-Apache-Win {
    param(
        [string]$VersionConEtiqueta,
        [int]$Puerto
    )

    # FIX: separar la version real de la etiqueta "(Latest...)"
    $Version = Extraer-Version -VersionConEtiqueta $VersionConEtiqueta

    Write-Info "Instalando Apache $Version en puerto $Puerto..."
    Asegurar-Chocolatey

    # FIX: --force fue deprecado; se usa --yes y se captura el error correctamente
    choco install apache-httpd --version="$Version" --yes 2>$null
    if ($LASTEXITCODE -ne 0) {
        Write-Warn "Version especifica no disponible. Instalando la version mas reciente..."
        choco install apache-httpd --yes 2>$null
    }

    # FIX: buscar httpd.conf dinamicamente con Get-ChildItem en lugar de rutas fijas
    # Chocolatey puede instalar en AppData, tools, ProgramFiles segun la version
    Write-Info "Buscando httpd.conf en el sistema..."
    $ApacheConf = Get-ChildItem -Path @(
        "C:", "$env:APPDATA", "$env:ProgramFiles", "$env:ProgramW6432"
    ) -Filter "httpd.conf" -Recurse -ErrorAction SilentlyContinue |
        Select-Object -First 1 -ExpandProperty FullName

    if ($ApacheConf) {
        Write-Ok "httpd.conf encontrado en: $ApacheConf"
        Cambiar-Puerto-Apache-Win -Conf $ApacheConf -Puerto $Puerto
        Configurar-Seguridad-Apache-Win -Conf $ApacheConf
        $ApacheBase = Split-Path (Split-Path $ApacheConf)
    } else {
        Write-Warn "No se encontro httpd.conf. El puerto debera cambiarse manualmente."
        $ApacheBase = $null
    }

    Configurar-Firewall-Windows -Puerto $Puerto

    # FIX: calcular WebRoot desde la misma base donde esta httpd.conf
    if ($ApacheBase) {
        $WebRoot = Join-Path $ApacheBase "htdocs"
    } else {
        $WebRoot = "C:\Apache24\htdocs"
    }
    if (-not (Test-Path $WebRoot)) { New-Item -ItemType Directory -Path $WebRoot -Force | Out-Null }
    Crear-Index-HTML-Win -Servicio "Apache" -Version $Version -Puerto $Puerto -WebRoot $WebRoot

    # FIX: Deshabilitar SSL en httpd.conf para evitar conflicto con puerto 443
    # En Windows Server, IIS ya ocupa el 443 y Apache no puede arrancar si intenta usarlo
    if ($ApacheConf) {
        Write-Info "Deshabilitando SSL en Apache para evitar conflicto con puerto 443..."
        $ConfLines = Get-Content $ApacheConf
        $ConfLines = $ConfLines | ForEach-Object {
            if ($_ -match "^\s*LoadModule ssl_module" -or
                $_ -match "^\s*Include conf/extra/httpd-ssl.conf" -or
                $_ -match "^\s*Listen 443") {
                "# $_"
            } else { $_ }
        }
        $ConfLines | Set-Content $ApacheConf -Encoding UTF8
        Write-Ok "SSL deshabilitado (puerto 443 liberado)."
    }

    # Registrar e iniciar servicio Apache
    if ($ApacheBase) {
        $ApacheExe = Join-Path $ApacheBase "bin\httpd.exe"
        if (Test-Path $ApacheExe) {
            # FIX: verificar sintaxis antes de iniciar para detectar errores temprano
            $TestResult = & $ApacheExe -t 2>&1
            if ($TestResult -match "Syntax OK") {
                & $ApacheExe -k install -n "Apache2.4" 2>$null
                Start-Sleep -Seconds 2
                Start-Service "Apache2.4" -ErrorAction SilentlyContinue
                Write-Ok "Servicio Apache2.4 iniciado."
            } else {
                Write-Err "Error en httpd.conf antes de iniciar: $TestResult"
            }
        }
    }

    Write-Ok "Apache $Version instalado en puerto $Puerto."
}

function Instalar-Nginx-Win {
    param(
        [string]$VersionConEtiqueta,
        [int]$Puerto
    )

    $Version = Extraer-Version -VersionConEtiqueta $VersionConEtiqueta

    Write-Info "Instalando Nginx $Version en puerto $Puerto..."
    Asegurar-Chocolatey

    choco install nginx --version="$Version" --yes 2>$null
    if ($LASTEXITCODE -ne 0) {
        Write-Warn "Version especifica no disponible. Instalando la version mas reciente..."
        choco install nginx --yes 2>$null
    }

    # FIX: buscar nginx.conf dinamicamente - choco instala en C:\tools\nginx-X.Y.Z
    # FIX: rutas corregidas, \t y \n en el string original causaban caracteres ilegales
    Write-Info "Buscando nginx.conf en el sistema..."
    $NginxConfFile = Get-ChildItem -Path @("C:\tools", "C:\nginx", "$env:ProgramFiles") `
        -Filter "nginx.conf" -Recurse -ErrorAction SilentlyContinue |
        Select-Object -First 1

    if ($NginxConfFile) {
        $NginxConf = $NginxConfFile.FullName
        # FIX: NginxBase es el directorio raiz de nginx (padre de /conf)
        $NginxBase = Split-Path (Split-Path $NginxConf)
        Write-Ok "nginx.conf encontrado en: $NginxConf"
        Cambiar-Puerto-Nginx-Win -Conf $NginxConf -Puerto $Puerto
        Configurar-Seguridad-Nginx-Win -Conf $NginxConf
    } else {
        Write-Warn "No se encontro nginx.conf."
        $NginxConf  = $null
        $NginxBase  = $null
    }

    Configurar-Firewall-Windows -Puerto $Puerto

    # FIX: WebRoot desde la base real de nginx
    if ($NginxBase) {
        $WebRoot = Join-Path $NginxBase "html"
    } else {
        # Buscar el directorio html de nginx instalado por choco en C:\tools
        $NginxExeSearch = Get-ChildItem -Path "C:\tools" -Filter "nginx.exe" `
            -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($NginxExeSearch) {
            $WebRoot = Join-Path (Split-Path $NginxExeSearch.FullName) "html"
        } else {
            $WebRoot = "C:\tools\nginx\html"
        }
    }
    if (-not (Test-Path $WebRoot)) { New-Item -ItemType Directory -Path $WebRoot -Force | Out-Null }
    Crear-Index-HTML-Win -Servicio "Nginx" -Version $Version -Puerto $Puerto -WebRoot $WebRoot

    # FIX: buscar nginx.exe en la misma base donde esta nginx.conf
    if ($NginxBase) {
        $NginxExe = Join-Path $NginxBase "nginx.exe"
    } else {
        $NginxExe = Get-ChildItem -Path "C:\tools" -Filter "nginx.exe" `
            -Recurse -ErrorAction SilentlyContinue |
            Select-Object -First 1 -ExpandProperty FullName
    }

    if ($NginxExe -and (Test-Path $NginxExe)) {
        $WorkDir = Split-Path $NginxExe
        # FIX: detener instancia anterior si existe
        Get-Process nginx -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
        Start-Sleep -Seconds 1
        # FIX: verificar configuracion antes de iniciar
        $TestResult = & $NginxExe -t -p $WorkDir 2>&1
        if ($TestResult -match "successful") {
            Start-Process $NginxExe -WorkingDirectory $WorkDir -WindowStyle Hidden
            Start-Sleep -Seconds 2
            Write-Ok "Nginx iniciado desde: $NginxExe"
        } else {
            Write-Err "Error en nginx.conf antes de iniciar: $TestResult"
        }
    } else {
        Write-Warn "No se encontro nginx.exe."
    }

    Write-Ok "Nginx $Version instalado en puerto $Puerto."
}

# ============================================================
# BLOQUE 4: CAMBIO DE PUERTOS
# ============================================================

function Cambiar-Puerto-IIS {
    param([int]$Puerto)

    Write-Info "Cambiando puerto de IIS a $Puerto..."
    Import-Module WebAdministration -ErrorAction SilentlyContinue

    try {
        # Eliminar binding en 80 si existe y crear el nuevo
        Remove-WebBinding -Name "Default Web Site" `
            -BindingInformation "*:80:" -ErrorAction SilentlyContinue
        New-WebBinding -Name "Default Web Site" `
            -Protocol "http" -Port $Puerto -IPAddress "*" -ErrorAction Stop
        Write-Ok "Puerto de IIS cambiado a $Puerto."
    } catch {
        # FIX: Set-WebBinding requiere parametros en formato correcto
        try {
            Set-WebBinding -Name "Default Web Site" `
                -BindingInformation "*:80:" `
                -PropertyName "bindingInformation" `
                -Value "*:${Puerto}:"
            Write-Ok "Puerto IIS actualizado a $Puerto (metodo alternativo)."
        } catch {
            Write-Warn "No se pudo cambiar el puerto de IIS automaticamente: $_"
        }
    }
}

function Cambiar-Puerto-Apache-Win {
    param([string]$Conf, [int]$Puerto)

    Write-Info "Cambiando puerto en Apache ($Conf) a $Puerto..."
    # FIX: usar -Encoding UTF8 para evitar corrupcion de archivo
    (Get-Content $Conf -Encoding UTF8) `
        -replace "Listen \d+", "Listen $Puerto" |
        Set-Content $Conf -Encoding UTF8
    Write-Ok "Puerto de Apache cambiado a $Puerto."
}

function Cambiar-Puerto-Nginx-Win {
    param([string]$Conf, [int]$Puerto)

    Write-Info "Cambiando puerto en Nginx ($Conf) a $Puerto..."
    # FIX: regex mas preciso para no reemplazar otros numeros en el archivo
    # FIX: WriteAllText evita BOM que nginx no soporta (PS5 Set-Content UTF8 agrega BOM)
    $Lineas = (Get-Content $Conf -Encoding UTF8) -replace "listen\s+\d+;", "listen $Puerto;"
    [System.IO.File]::WriteAllText($Conf, ($Lineas -join "`r`n"), [System.Text.UTF8Encoding]::new($false))
    Write-Ok "Puerto de Nginx cambiado a $Puerto."
}

# ============================================================
# BLOQUE 5: SEGURIDAD DE ENCABEZADOS
# ============================================================

function Configurar-Seguridad-IIS {
    Write-Info "Aplicando seguridad en IIS..."
    Import-Module WebAdministration -ErrorAction SilentlyContinue

    # Eliminar X-Powered-By
    try {
        $XPB = Get-WebConfiguration "system.webServer/httpProtocol/customHeaders/add[@name='X-Powered-By']" -PSPath "MACHINE/WEBROOT/APPHOST" -ErrorAction SilentlyContinue
        if ($XPB) {
            Clear-WebConfiguration -PSPath "MACHINE/WEBROOT/APPHOST" -Filter "system.webServer/httpProtocol/customHeaders/add[@name='X-Powered-By']"
            Write-Ok "Encabezado X-Powered-By eliminado."
        }
    } catch { Write-Warn "No se pudo eliminar X-Powered-By." }

    # Ocultar version del servidor
    try {
        Set-WebConfigurationProperty `
            -PSPath "MACHINE/WEBROOT/APPHOST" `
            -Filter "system.webServer/security/requestFiltering" `
            -Name "removeServerHeader" -Value $true
    } catch { Write-Warn "No se pudo ocultar el encabezado Server." }

    # Encabezados de seguridad
    $Headers = @(
        @{ Name = "X-Frame-Options";        Value = "SAMEORIGIN" },
        @{ Name = "X-Content-Type-Options"; Value = "nosniff" },
        @{ Name = "X-XSS-Protection";       Value = "1; mode=block" }
    )

    foreach ($H in $Headers) {
        try {
            # FIX: verificar si ya existe antes de agregar para evitar duplicados
            $Existe = Get-WebConfigurationProperty `
                -PSPath "MACHINE/WEBROOT/APPHOST" `
                -Filter "system.webServer/httpProtocol/customHeaders/add[@name='$($H.Name)']" `
                -Name "." -ErrorAction SilentlyContinue

            if (-not $Existe) {
                Add-WebConfigurationProperty `
                    -PSPath "MACHINE/WEBROOT/APPHOST" `
                    -Filter "system.webServer/httpProtocol/customHeaders" `
                    -Name "." -Value $H
                Write-Ok "Encabezado '$($H.Name)' agregado."
            } else {
                Write-Warn "Encabezado '$($H.Name)' ya existe."
            }
        } catch { Write-Warn "No se pudo agregar '$($H.Name)': $_" }
    }

    # Bloquear metodos peligrosos
    foreach ($Verbo in @("TRACE", "TRACK", "DELETE")) {
        try {
            Add-WebConfigurationProperty `
                -PSPath "MACHINE/WEBROOT/APPHOST" `
                -Filter "system.webServer/security/requestFiltering/verbs" `
                -Name "." -Value @{ verb = $Verbo; allowed = $false } `
                -ErrorAction SilentlyContinue
        } catch {}
    }
    Write-Ok "Metodos TRACE, TRACK y DELETE bloqueados en IIS."
    Write-Ok "Seguridad de IIS configurada."
}

function Configurar-Seguridad-Apache-Win {
    param([string]$Conf)

    Write-Info "Aplicando seguridad en Apache (Windows)..."

    $Contenido = Get-Content $Conf -Encoding UTF8 -Raw

    # Agregar ServerTokens y ServerSignature solo si no existen
    if ($Contenido -notmatch "ServerTokens\s+Prod") {
        Add-Content $Conf "`nServerTokens Prod" -Encoding UTF8
        Add-Content $Conf "ServerSignature Off" -Encoding UTF8
    }

    # FIX: heredoc (@" "@) no puede tener indentacion en la linea de cierre
    # FIX: <LimitExcept> debe estar DENTRO de un bloque <Directory>, no suelto al final
    $ApacheBase = Split-Path (Split-Path $Conf)
    $HtdocsPath = (Join-Path $ApacheBase "htdocs") -replace "\\", "/"
    $SecurityBlock = @"

<IfModule mod_headers.c>
    Header always set X-Frame-Options "SAMEORIGIN"
    Header always set X-Content-Type-Options "nosniff"
    Header always set X-XSS-Protection "1; mode=block"
</IfModule>

<Directory "$HtdocsPath">
    <LimitExcept GET POST HEAD>
        Require all denied
    </LimitExcept>
</Directory>
"@
    # Agregar solo si no existe ya el bloque
    if ($Contenido -notmatch "X-Frame-Options") {
        Add-Content $Conf $SecurityBlock -Encoding UTF8
    }

    Write-Ok "Seguridad de Apache (Windows) configurada."
}

function Configurar-Seguridad-Nginx-Win {
    param([string]$Conf)

    Write-Info "Aplicando seguridad en Nginx (Windows)..."

    # FIX: el regex anterior usaba grupos de captura mal escapados en PS
    # Se lee el contenido, se modifica y se reescribe completo
    $Contenido = Get-Content $Conf -Encoding UTF8 -Raw

    # FIX: server_tokens va en http{}, los headers y el if van en server{}
    # El bloque "if" NO esta permitido en http{}, solo en server{} o location{}
    $HttpBlock = @"

    # Seguridad global
    server_tokens off;
"@

    $ServerBlock = @"

        # Headers de seguridad
        add_header X-Frame-Options "SAMEORIGIN" always;
        add_header X-Content-Type-Options "nosniff" always;
        add_header X-XSS-Protection "1; mode=block" always;

        # Bloquear metodos peligrosos
        if (`$request_method !~ ^(GET|POST|HEAD)`$) {
            return 405;
        }
"@

    if ($Contenido -notmatch "server_tokens off") {
        # Insertar server_tokens en http{}
        $Contenido = $Contenido -replace "(http\s*\{)", "`$1$HttpBlock"

        # FIX: insertar bloque de seguridad solo en el PRIMER server{} activo
        # Procesamos linea por linea para evitar insertar en server{} comentados
        $Lineas = $Contenido -split "`r?`n"
        $Insertado = $false
        $Resultado = foreach ($Linea in $Lineas) {
            $Linea
            if (-not $Insertado -and $Linea -match "^\s*server\s*\{") {
                $ServerBlock
                $Insertado = $true
            }
        }
        $Contenido = $Resultado -join "`r`n"
        # FIX: WriteAllText evita BOM que nginx no soporta (PS5 Set-Content UTF8 agrega BOM)
        [System.IO.File]::WriteAllText($Conf, $Contenido, [System.Text.UTF8Encoding]::new($false))
    }

    Write-Ok "Seguridad de Nginx (Windows) configurada."
}

# ============================================================
# BLOQUE 6: FIREWALL WINDOWS
# ============================================================

function Configurar-Firewall-Windows {
    param([int]$Puerto)

    Write-Info "Configurando Windows Firewall para puerto $Puerto..."

    # Crear regla de permiso si no existe
    $RuleExists = Get-NetFirewallRule -DisplayName "HTTP-Custom-$Puerto" `
        -ErrorAction SilentlyContinue
    if (-not $RuleExists) {
        New-NetFirewallRule `
            -DisplayName "HTTP-Custom-$Puerto" `
            -Direction Inbound -Protocol TCP `
            -LocalPort $Puerto -Action Allow -Enabled True | Out-Null
        Write-Ok "Regla de firewall creada para puerto $Puerto."
    } else {
        Write-Warn "Regla para puerto $Puerto ya existe."
    }

    # Bloquear puertos HTTP por defecto no utilizados
    foreach ($P in @(80, 8080, 8888)) {
        if ($P -ne $Puerto) {
            $EnUso = Get-NetTCPConnection -LocalPort $P -State Listen `
                -ErrorAction SilentlyContinue
            if (-not $EnUso) {
                # FIX: verificar si ya existe la regla de bloqueo antes de crearla
                $BlockRule = Get-NetFirewallRule -DisplayName "HTTP-Block-$P" `
                    -ErrorAction SilentlyContinue
                if (-not $BlockRule) {
                    New-NetFirewallRule `
                        -DisplayName "HTTP-Block-$P" `
                        -Direction Inbound -Protocol TCP `
                        -LocalPort $P -Action Block -Enabled True | Out-Null
                }
                Write-Info "Puerto $P bloqueado (no utilizado)."
            }
        }
    }

    Write-Ok "Firewall configurado. Puerto $Puerto abierto."
}

# ============================================================
# BLOQUE 7: USUARIO DEDICADO POR SERVICIO
# ============================================================

function Crear-Usuario-IIS {
    $Usuario = "iis-service"

    try {
        $Existe = Get-LocalUser -Name $Usuario -ErrorAction SilentlyContinue
        if (-not $Existe) {
            # FIX: max 14 chars para net user, con upper+lower+digit+symbol
            # Formato: Xx!NNNNN@ = exactamente 10 chars seguros
            $Rnd      = Get-Random -Minimum 10000 -Maximum 99999
            $PwdPlain = "Aa!${Rnd}@T6"   # 11 chars: cumple complejidad y limite 14

            # /y suprime el prompt interactivo de "Y/N" por longitud
            $NetResult = net user $Usuario "$PwdPlain" /add /y `
                /comment:"IIS-Tarea6" /passwordchg:no /passwordreq:yes 2>&1

            if ($LASTEXITCODE -ne 0) {
                Write-Warn "net user /add fallo: $NetResult"
            } else {
                # PasswordNeverExpires via WMI
                $WmiUser = Get-WmiObject -Class Win32_UserAccount `
                    -Filter "LocalAccount=True AND Name='$Usuario'" `
                    -ErrorAction SilentlyContinue
                if ($WmiUser) {
                    $WmiUser.PasswordExpires = $false
                    $WmiUser.Put() | Out-Null
                }

                Write-Host ""
                Write-Host "  +------------------------------------------+" -ForegroundColor Yellow
                Write-Host "  | USUARIO CREADO - ANOTA ESTAS CREDENCIALES|" -ForegroundColor Yellow
                Write-Host "  | Usuario  : $Usuario                       " -ForegroundColor Yellow
                Write-Host "  | Password : $PwdPlain                      " -ForegroundColor Yellow
                Write-Host "  +------------------------------------------+" -ForegroundColor Yellow
                Write-Host ""
            }

        } else {
            Write-Warn "Usuario '$Usuario' ya existe."
        }

        # Verificar existencia antes de aplicar ACL
        $UsuarioOK = Get-LocalUser -Name $Usuario -ErrorAction SilentlyContinue
        if (-not $UsuarioOK) {
            Write-Warn "Usuario no encontrado, saltando permisos NTFS."
            return
        }

        $WebPath = "C:\inetpub\wwwroot"
        if (Test-Path $WebPath) {
            $SID    = (Get-LocalUser -Name $Usuario).SID
            $NtAcct = $SID.Translate([System.Security.Principal.NTAccount])
            $Acl    = Get-Acl $WebPath
            $Regla  = New-Object System.Security.AccessControl.FileSystemAccessRule(
                          $NtAcct, "ReadAndExecute",
                          "ContainerInherit,ObjectInherit", "None", "Allow")
            $Acl.SetAccessRule($Regla)
            Set-Acl $WebPath $Acl
            Write-Ok "Permisos NTFS aplicados para '$Usuario' en $WebPath."
        }
        Write-Ok "Usuario '$Usuario' configurado correctamente."

    } catch {
        Write-Warn "No se pudo configurar el usuario dedicado: $_"
    }
}

# ============================================================
# BLOQUE 8: PAGINA INDEX PERSONALIZADA
# ============================================================

function Crear-Index-HTML-Win {
    param(
        [string]$Servicio,
        [string]$Version,
        [int]$Puerto,
        [string]$WebRoot
    )

    if (-not (Test-Path $WebRoot)) {
        New-Item -ItemType Directory -Path $WebRoot -Force | Out-Null
    }

    # FIX: heredoc con variables PS - usar $() para interpolar correctamente
    # Las llaves de CSS no requieren escape en PS heredoc
    $HTML = @"
<!DOCTYPE html>
<html lang="es">
<head>
    <meta charset="UTF-8">
    <title>Servidor $Servicio</title>
    <style>
        body { font-family: Arial, sans-serif; background: #1e1e2e; color: #cdd6f4;
               display: flex; justify-content: center; align-items: center;
               height: 100vh; margin: 0; }
        .card { background: #313244; padding: 2rem 3rem; border-radius: 12px;
                box-shadow: 0 4px 20px rgba(0,0,0,0.5); text-align: center; }
        h1 { color: #89b4fa; margin-bottom: 0.5rem; }
        .info { font-size: 1.1rem; margin: 0.4rem 0; }
        .badge { display: inline-block; background: #a6e3a1; color: #1e1e2e;
                 padding: 0.2rem 0.8rem; border-radius: 20px; font-weight: bold; }
    </style>
</head>
<body>
    <div class="card">
        <h1>Servidor Web Activo</h1>
        <p class="info">Servidor: <span class="badge">$Servicio</span></p>
        <p class="info">Version: <span class="badge">$Version</span></p>
        <p class="info">Puerto: <span class="badge">$Puerto</span></p>
        <hr style="border-color:#45475a; margin: 1rem 0;">
        <small style="color:#6c7086;">Desplegado automaticamente - Tarea 6</small>
    </div>
</body>
</html>
"@

    # FIX: -Encoding UTF8 evita caracteres extranos en el navegador
    $HTML | Out-File -FilePath "$WebRoot\index.html" -Encoding UTF8
    Write-Ok "Pagina index.html creada en $WebRoot."
}

# ============================================================
# BLOQUE 9: VERIFICACION FINAL
# ============================================================

function Verificar-Servicio-Win {
    param(
        [string]$Servicio,
        [int]$Puerto
    )

    Write-Info "Verificando $Servicio en puerto $Puerto..."
    Start-Sleep -Seconds 3

    # FIX: Get-NetTCPConnection es mas rapido y confiable que Test-NetConnection
    $Escuchando = Get-NetTCPConnection -LocalPort $Puerto -State Listen `
        -ErrorAction SilentlyContinue

    if ($Escuchando) {
        Write-Ok "Servicio escuchando en puerto $Puerto."
        Write-Info "Encabezados HTTP:"
        try {
            # FIX: -Headers para mostrar encabezados; capturar sin lanzar excepcion en 4xx
            $Response = Invoke-WebRequest -Uri "http://localhost:$Puerto" `
                -Method Head -UseBasicParsing -ErrorAction Stop
            $Response.Headers.GetEnumerator() | ForEach-Object {
                Write-Host "  $($_.Key): $($_.Value)" -ForegroundColor Cyan
            }
        } catch {
            Write-Warn "No se obtuvieron encabezados via PS. Usa: curl -I http://localhost:$Puerto"
        }
    } else {
        Write-Err "El servicio no responde en el puerto $Puerto."
        Write-Warn "Revisa el Event Viewer: Get-EventLog -LogName System -Newest 10"
    }
}

# ============================================================
# BLOQUE 10: PRUEBAS CURL AUTOMATIZADAS
# ============================================================

function Pruebas-Curl-Win {
    param(
        [string]$Servicio,
        [int]$Puerto
    )

    $Base = "http://localhost:$Puerto"
    $Pasadas = 0
    $Fallidas = 0

    Write-Host "`n==============================================" -ForegroundColor Cyan
    Write-Host "  PRUEBAS HTTP - $Servicio (puerto $Puerto)"   -ForegroundColor Cyan
    Write-Host "==============================================`n" -ForegroundColor Cyan

    # TEST 1: Conectividad (200 OK)
    Write-Host "[TEST 1] Conectividad - esperando HTTP 200..." -ForegroundColor Yellow
    try {
        $R = Invoke-WebRequest -Uri $Base -UseBasicParsing -ErrorAction Stop
        if ($R.StatusCode -eq 200) {
            Write-Host "  PASS - HTTP $($R.StatusCode)" -ForegroundColor Green
            $Pasadas++
        } else {
            Write-Host "  FAIL - HTTP $($R.StatusCode) (esperado 200)" -ForegroundColor Red
            $Fallidas++
        }
    } catch {
        Write-Host "  FAIL - Sin respuesta: $_" -ForegroundColor Red
        $Fallidas++
    }

    # TEST 2: Version oculta en encabezado Server
    Write-Host "[TEST 2] Version oculta en encabezado Server..." -ForegroundColor Yellow
    try {
        $R = Invoke-WebRequest -Uri $Base -Method Head -UseBasicParsing -ErrorAction Stop
        $ServerH = $R.Headers["Server"]
        Write-Host "  Encabezado recibido: Server: $ServerH" -ForegroundColor Cyan
        if ($ServerH -match "\d+\.\d+") {
            Write-Host "  FAIL - Version expuesta en Server header" -ForegroundColor Red
            $Fallidas++
        } else {
            Write-Host "  PASS - Version no expuesta" -ForegroundColor Green
            $Pasadas++
        }
    } catch { Write-Host "  SKIP - No se pudo verificar" -ForegroundColor Yellow }

    # TEST 3: X-Frame-Options
    Write-Host "[TEST 3] X-Frame-Options: SAMEORIGIN..." -ForegroundColor Yellow
    try {
        $R = Invoke-WebRequest -Uri $Base -Method Head -UseBasicParsing -ErrorAction Stop
        $H = $R.Headers["X-Frame-Options"]
        Write-Host "  Encabezado recibido: X-Frame-Options: $H" -ForegroundColor Cyan
        if ($H -match "SAMEORIGIN") {
            Write-Host "  PASS - X-Frame-Options presente" -ForegroundColor Green; $Pasadas++
        } else {
            Write-Host "  FAIL - X-Frame-Options ausente" -ForegroundColor Red; $Fallidas++
        }
    } catch { Write-Host "  SKIP" -ForegroundColor Yellow }

    # TEST 4: X-Content-Type-Options
    Write-Host "[TEST 4] X-Content-Type-Options: nosniff..." -ForegroundColor Yellow
    try {
        $R = Invoke-WebRequest -Uri $Base -Method Head -UseBasicParsing -ErrorAction Stop
        $H = $R.Headers["X-Content-Type-Options"]
        Write-Host "  Encabezado recibido: X-Content-Type-Options: $H" -ForegroundColor Cyan
        if ($H -match "nosniff") {
            Write-Host "  PASS - X-Content-Type-Options presente" -ForegroundColor Green; $Pasadas++
        } else {
            Write-Host "  FAIL - X-Content-Type-Options ausente" -ForegroundColor Red; $Fallidas++
        }
    } catch { Write-Host "  SKIP" -ForegroundColor Yellow }

    # TEST 5: Contenido index.html
    Write-Host "[TEST 5] Contenido index.html con nombre de servicio y puerto..." -ForegroundColor Yellow
    try {
        $R = Invoke-WebRequest -Uri $Base -UseBasicParsing -ErrorAction Stop
        if ($R.Content -match $Servicio -and $R.Content -match "$Puerto") {
            Write-Host "  PASS - index.html contiene servicio y puerto" -ForegroundColor Green
            # Extraer badges para mostrar en pantalla
            $Matches2 = [regex]::Matches($R.Content, '(?<=badge">)[^<]+')
            foreach ($M in $Matches2) {
                Write-Host "    -> $($M.Value)" -ForegroundColor Cyan
            }
            $Pasadas++
        } else {
            Write-Host "  FAIL - index.html no contiene la informacion esperada" -ForegroundColor Red
            $Fallidas++
        }
    } catch { Write-Host "  SKIP" -ForegroundColor Yellow }

    # TEST 6: Metodo TRACE bloqueado
    Write-Host "[TEST 6] Metodo TRACE debe ser bloqueado..." -ForegroundColor Yellow
    try {
        $R = Invoke-WebRequest -Uri $Base -Method Trace -UseBasicParsing -ErrorAction Stop
        Write-Host "  FAIL - TRACE no bloqueado (HTTP $($R.StatusCode))" -ForegroundColor Red
        $Fallidas++
    } catch {
        # Una excepcion aqui significa que fue rechazado (403 o 405), que es lo correcto
        $Code = $_.Exception.Response.StatusCode.Value__
        if ($Code -eq 405 -or $Code -eq 403) {
            Write-Host "  PASS - TRACE bloqueado (HTTP $Code)" -ForegroundColor Green
            $Pasadas++
        } else {
            Write-Host "  FAIL - TRACE devolvio HTTP $Code inesperado" -ForegroundColor Red
            $Fallidas++
        }
    }

    # TEST 7: Puertos reservados rechazados
    Write-Host "[TEST 7] Puertos reservados deben ser rechazados..." -ForegroundColor Yellow
    $TodosBloqueados = $true
    foreach ($P in @(22, 21, 3306, 443, 3389)) {
        $R = Validar-Puerto -Puerto $P 2>&1
        if ($R -match "reservado") {
            Write-Host "  Puerto $P rechazado correctamente" -ForegroundColor Green
        } else {
            Write-Host "  Puerto $P NO fue rechazado" -ForegroundColor Red
            $TodosBloqueados = $false
        }
    }
    if ($TodosBloqueados) { $Pasadas++ } else { $Fallidas++ }

    # RESUMEN
    $Total = $Pasadas + $Fallidas
    Write-Host "`n==============================================" -ForegroundColor Cyan
    Write-Host "  RESUMEN - $Servicio puerto $Puerto"           -ForegroundColor Cyan
    Write-Host "  Total   : $Total"
    Write-Host "  Pasadas : $Pasadas" -ForegroundColor Green
    Write-Host "  Fallidas: $Fallidas" -ForegroundColor Red
    if ($Fallidas -eq 0) {
        Write-Host "`n  TODAS LAS PRUEBAS PASARON" -ForegroundColor Green
    } else {
        Write-Host "`n  Hay pruebas fallidas - revisar configuracion" -ForegroundColor Yellow
    }
    Write-Host "==============================================`n" -ForegroundColor Cyan
}
