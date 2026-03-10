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
    Write-Host "|  6. Reasignar puerto de un servicio              |" -ForegroundColor White
    Write-Host "|  7. Salir                                        |" -ForegroundColor White
    Write-Host "+==================================================+" -ForegroundColor Cyan
}


# VERIFICACION DE TODOS LOS SERVICIOS

function Verificar-Todos-Win {
    Write-Host "`n==== Estado de Servicios HTTP ====" -ForegroundColor Cyan

    $TodasLasConexiones = Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue
    # ---- ISS ----
    $SvcIIS = Get-Service -Name "W3SVC" -ErrorAction SilentlyContinue
    if ($SvcIIS -and $SvcIIS.Status -eq "Running") {
        $PuertoIIS = $null
        try {
            Import-Module WebAdministration -ErrorAction SilentlyContinue
            $Binding = Get-WebBinding -Name "Default Web Site" -Protocol "http" `
                -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($Binding) {
                $PuertoIIS = ($Binding.bindingInformation -split ":")[1]
            }
        } catch {}

        if (-not $PuertoIIS) {
            $PuertoIIS = $TodasLasConexiones |
                Where-Object { $_.OwningProcess -eq 4 } |
                Where-Object { $_.LocalPort -notin @(135, 445, 139, 443, 5985, 5986, 47001) } |
                Select-Object -ExpandProperty LocalPort -First 1
        }

        $PuertoStr = if ($PuertoIIS) { "Puerto: $PuertoIIS" } else { "Puerto: N/D" }
        Write-Host "[ACTIVO]   IIS    - $PuertoStr" -ForegroundColor Green
    } else {
        Write-Host "[INACTIVO] IIS" -ForegroundColor Red
    }

    # ---- Apache ----
    $SvcApache = Get-Service -Name "Apache2.4" -ErrorAction SilentlyContinue
    $ProcApache = Get-Process -Name "httpd" -ErrorAction SilentlyContinue | Select-Object -First 1

    if (($SvcApache -and $SvcApache.Status -eq "Running") -or $ProcApache) {
        $PuertoApache = $null

        if ($ProcApache) {
            $PuertoApache = $TodasLasConexiones |
                Where-Object { $_.OwningProcess -eq $ProcApache.Id } |
                Select-Object -ExpandProperty LocalPort -First 1
        }

        if (-not $PuertoApache) {
            $ApacheConf = Get-ChildItem -Path @("C:", "$env:ProgramFiles", "$env:ProgramW6432") `
                -Filter "httpd.conf" -Recurse -ErrorAction SilentlyContinue |
                Select-Object -First 1 -ExpandProperty FullName
            if ($ApacheConf) {
                $LineaListen = Get-Content $ApacheConf -Encoding UTF8 |
                    Where-Object { $_ -match "^\s*Listen\s+\d+" } | Select-Object -First 1
                if ($LineaListen -match "Listen\s+(\d+)") { $PuertoApache = $Matches[1] }
            }
        }

        $PuertoStr = if ($PuertoApache) { "Puerto: $PuertoApache" } else { "Puerto: N/D" }
        Write-Host "[ACTIVO]   Apache - $PuertoStr" -ForegroundColor Green
    } else {
        Write-Host "[INACTIVO] Apache" -ForegroundColor Red
    }

    # ---- Nginx ----
    $ProcNginx = Get-Process -Name "nginx" -ErrorAction SilentlyContinue | Select-Object -First 1

    if ($ProcNginx) {
        $PuertoNginx = $TodasLasConexiones |
            Where-Object { $_.OwningProcess -eq $ProcNginx.Id } |
            Select-Object -ExpandProperty LocalPort -First 1

        if (-not $PuertoNginx) {
            $NginxConf = Get-ChildItem -Path @("C:\tools", "C:\nginx", "$env:ProgramFiles") `
                -Filter "nginx.conf" -Recurse -ErrorAction SilentlyContinue |
                Select-Object -First 1 -ExpandProperty FullName
            if ($NginxConf) {
                $LineaListen = Get-Content $NginxConf -Encoding UTF8 |
                    Where-Object { $_ -match "^\s*listen\s+\d+;" } | Select-Object -First 1
                if ($LineaListen -match "listen\s+(\d+)") { $PuertoNginx = $Matches[1] }
            }
        }

        $PuertoStr = if ($PuertoNginx) { "Puerto: $PuertoNginx" } else { "Puerto: N/D" }
        Write-Host "[ACTIVO]   Nginx  - $PuertoStr" -ForegroundColor Green
    } else {
        Write-Host "[INACTIVO] Nginx" -ForegroundColor Red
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

    try {
        $Uri = "https://community.chocolatey.org/api/v2/FindPackagesById()?id='apache-httpd'&`$orderby=Version%20desc&`$top=8"
        $Resp = Invoke-RestMethod -Uri $Uri -UseBasicParsing -TimeoutSec 10 -ErrorAction Stop

        $Versiones = @($Resp.entry |
            ForEach-Object { $_.properties.Version } |
            Where-Object { $_ -match "^\d+\.\d+\.\d+" } |
            Select-Object -Unique -First 6)

        if ($Versiones.Count -eq 0) { throw "Sin resultados de API" }

        $Resultado = [System.Collections.Generic.List[string]]::new()
        for ($i = 0; $i -lt $Versiones.Count; $i++) {
            if ($i -eq 0) { $Resultado.Add("$($Versiones[$i]) (Latest - Desarrollo)") }
            elseif ($i -eq 1) { $Resultado.Add("$($Versiones[$i]) (LTS - Estable)") }
            else { $Resultado.Add($Versiones[$i]) }
        }
        Write-Ok "Versiones obtenidas via API Chocolatey."
        return $Resultado

    } catch {
        Write-Warn "API Chocolatey no disponible. Usando versiones de referencia."
        return @(
            "2.4.62 (Latest - Desarrollo)",
            "2.4.59 (LTS - Estable)"
        )
    }
}

# Obtiene versiones de Nginx para Windows y las etiqueta como Latest / Estable
function Obtener-Versiones-Nginx-Win {
    Write-Info "Consultando versiones disponibles de Nginx (Windows)..."

    try {
        # FIX: usar la API REST de Chocolatey (mismo motivo que Apache)
        $Uri = "https://community.chocolatey.org/api/v2/FindPackagesById()?id='nginx'&`$orderby=Version%20desc&`$top=8"
        $Resp = Invoke-RestMethod -Uri $Uri -UseBasicParsing -TimeoutSec 10 -ErrorAction Stop

        $Versiones = @($Resp.entry |
            ForEach-Object { $_.properties.Version } |
            Where-Object { $_ -match "^\d+\.\d+\.\d+" } |
            Select-Object -Unique -First 6)

        if ($Versiones.Count -eq 0) { throw "Sin resultados de API" }

        $Resultado = [System.Collections.Generic.List[string]]::new()
        for ($i = 0; $i -lt $Versiones.Count; $i++) {
            if ($i -eq 0) { $Resultado.Add("$($Versiones[$i]) (Latest - Desarrollo)") }
            elseif ($i -eq 1) { $Resultado.Add("$($Versiones[$i]) (LTS - Estable)") }
            else { $Resultado.Add($Versiones[$i]) }
        }
        Write-Ok "Versiones obtenidas via API Chocolatey."
        return $Resultado

    } catch {
        Write-Warn "API Chocolatey no disponible. Usando versiones de referencia."
        return @(
            "1.27.2 (Latest - Desarrollo)",
            "1.26.2 (LTS - Estable)"
        )
    }
}

# Extrae solo el numero de version de una cadena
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


# BLOQUE 3: INSTALACION DE SERVIDORES


function Instalar-IIS {
    param([int]$Puerto)

    Write-Info "Instalando IIS en puerto $Puerto..."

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

    $Version = Extraer-Version -VersionConEtiqueta $VersionConEtiqueta

    Write-Info "Instalando Apache $Version en puerto $Puerto..."
    Asegurar-Chocolatey

    choco install apache-httpd --version="$Version" --yes 2>$null
    if ($LASTEXITCODE -ne 0) {
        Write-Warn "Version especifica no disponible. Instalando la version mas reciente..."
        choco install apache-httpd --yes 2>$null
    }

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

    if ($ApacheBase) {
        $WebRoot = Join-Path $ApacheBase "htdocs"
    } else {
        $WebRoot = "C:\Apache24\htdocs"
    }
    if (-not (Test-Path $WebRoot)) { New-Item -ItemType Directory -Path $WebRoot -Force | Out-Null }
    Crear-Index-HTML-Win -Servicio "Apache" -Version $Version -Puerto $Puerto -WebRoot $WebRoot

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

    Write-Info "Buscando nginx.conf en el sistema..."
    $NginxConfFile = Get-ChildItem -Path @("C:\tools", "C:\nginx", "$env:ProgramFiles") `
        -Filter "nginx.conf" -Recurse -ErrorAction SilentlyContinue |
        Select-Object -First 1

    if ($NginxConfFile) {
        $NginxConf = $NginxConfFile.FullName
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

    if ($NginxBase) {
        $WebRoot = Join-Path $NginxBase "html"
    } else {
        # Buscar el directorio html de nginx instalado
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

    if ($NginxBase) {
        $NginxExe = Join-Path $NginxBase "nginx.exe"
    } else {
        $NginxExe = Get-ChildItem -Path "C:\tools" -Filter "nginx.exe" `
            -Recurse -ErrorAction SilentlyContinue |
            Select-Object -First 1 -ExpandProperty FullName
    }

    if ($NginxExe -and (Test-Path $NginxExe)) {
        $WorkDir = Split-Path $NginxExe
        #detener instancia anterior si existe
        Get-Process nginx -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
        Start-Sleep -Seconds 1
        #verificar configuracion antes de iniciar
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


# BLOQUE 4: CAMBIO DE PUERTOS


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
    #UTF8 para evitar corrupcion de archivo
    (Get-Content $Conf -Encoding UTF8) `
        -replace "Listen \d+", "Listen $Puerto" |
        Set-Content $Conf -Encoding UTF8
    Write-Ok "Puerto de Apache cambiado a $Puerto."
}

function Cambiar-Puerto-Nginx-Win {
    param([string]$Conf, [int]$Puerto)

    Write-Info "Cambiando puerto en Nginx ($Conf) a $Puerto..."
    #regex mas preciso para no reemplazar otros numeros en el archivo
    $Lineas = (Get-Content $Conf -Encoding UTF8) -replace "listen\s+\d+;", "listen $Puerto;"
    [System.IO.File]::WriteAllText($Conf, ($Lineas -join "`r`n"), [System.Text.UTF8Encoding]::new($false))
    Write-Ok "Puerto de Nginx cambiado a $Puerto."
}


# BLOQUE 4B: REASIGNACION DE PUERTOS EN CALIENTE


function Reasignar-Puerto-IIS {
    param([int]$PuertoNuevo)

    Import-Module WebAdministration -ErrorAction SilentlyContinue

    # Detectar el puerto actual leyendo todos los bindings del Default Web Site
    $BindingActual = Get-WebBinding -Name "Default Web Site" -ErrorAction SilentlyContinue |
        Where-Object { $_.protocol -eq "http" } |
        Select-Object -First 1

    if (-not $BindingActual) {
        Write-Err "No se encontro binding HTTP activo en IIS."
        return $false
    }

    # El formato de bindingInformation es "*:PUERTO:"
    $PuertoActual = ($BindingActual.bindingInformation -split ":")[1]
    Write-Info "Puerto actual de IIS: $PuertoActual -> Nuevo: $PuertoNuevo"

    try {
        # Eliminar binding viejo y crear el nuevo
        Remove-WebBinding -Name "Default Web Site" `
            -BindingInformation "*:${PuertoActual}:" -ErrorAction SilentlyContinue
        New-WebBinding -Name "Default Web Site" `
            -Protocol "http" -Port $PuertoNuevo -IPAddress "*" -ErrorAction Stop

        # Actualizar regla de firewall: eliminar la vieja, crear la nueva
        Remove-NetFirewallRule -DisplayName "HTTP-Custom-$PuertoActual" -ErrorAction SilentlyContinue
        Configurar-Firewall-Windows -Puerto $PuertoNuevo

        # Actualizar index.html con el nuevo puerto
        $OSVersion = [System.Environment]::OSVersion.Version.ToString()
        Crear-Index-HTML-Win -Servicio "IIS" -Version $OSVersion `
            -Puerto $PuertoNuevo -WebRoot "C:\inetpub\wwwroot"

        # Reiniciar el servicio para aplicar cambios
        Restart-Service W3SVC -Force -ErrorAction SilentlyContinue
        Start-Sleep -Seconds 3

        Write-Ok "IIS reasignado: puerto $PuertoActual -> $PuertoNuevo"
        return $true
    } catch {
        Write-Err "Error reasignando puerto de IIS: $_"
        return $false
    }
}

function Reasignar-Puerto-Apache-Win {
    param([int]$PuertoNuevo)

    # Localizar httpd.conf dinamicamente
    $ApacheConf = Get-ChildItem -Path @(
        "C:", "$env:APPDATA", "$env:ProgramFiles", "$env:ProgramW6432"
    ) -Filter "httpd.conf" -Recurse -ErrorAction SilentlyContinue |
        Select-Object -First 1 -ExpandProperty FullName

    if (-not $ApacheConf) {
        Write-Err "No se encontro httpd.conf. Apache no esta instalado o no es detectable."
        return $false
    }

    # Leer el puerto actual desde el archivo de configuracion
    $LineaListen = Get-Content $ApacheConf -Encoding UTF8 |
        Where-Object { $_ -match "^\s*Listen\s+\d+" } | Select-Object -First 1
    $PuertoActual = if ($LineaListen -match "Listen\s+(\d+)") { $Matches[1] } else { "desconocido" }
    Write-Info "Puerto actual de Apache: $PuertoActual -> Nuevo: $PuertoNuevo"

    try {
        # Cambiar puerto en httpd.conf
        Cambiar-Puerto-Apache-Win -Conf $ApacheConf -Puerto $PuertoNuevo

        # Actualizar regla de firewall
        Remove-NetFirewallRule -DisplayName "HTTP-Custom-$PuertoActual" -ErrorAction SilentlyContinue
        Configurar-Firewall-Windows -Puerto $PuertoNuevo

        # Actualizar index.html con el nuevo puerto
        $ApacheBase = Split-Path (Split-Path $ApacheConf)
        $WebRoot    = Join-Path $ApacheBase "htdocs"
        # Leer version actual desde el index.html existente si existe
        $Version = "N/D"
        $IndexPath = Join-Path $WebRoot "index.html"
        if (Test-Path $IndexPath) {
            $HtmlContent = Get-Content $IndexPath -Raw -Encoding UTF8
            if ($HtmlContent -match '(?<=badge">)[\d.]+') { $Version = $Matches[0] }
        }
        Crear-Index-HTML-Win -Servicio "Apache" -Version $Version `
            -Puerto $PuertoNuevo -WebRoot $WebRoot

        # Verificar config y reiniciar
        $ApacheExe = Join-Path $ApacheBase "bin\httpd.exe"
        if (Test-Path $ApacheExe) {
            $TestResult = & $ApacheExe -t 2>&1
            if ($TestResult -match "Syntax OK") {
                Restart-Service "Apache2.4" -Force -ErrorAction SilentlyContinue
                Start-Sleep -Seconds 3
                Write-Ok "Apache reasignado: puerto $PuertoActual -> $PuertoNuevo"
            } else {
                Write-Err "Error de sintaxis en httpd.conf: $TestResult"
                return $false
            }
        } else {
            Write-Warn "httpd.exe no encontrado. Reinicia Apache manualmente."
        }
        return $true
    } catch {
        Write-Err "Error reasignando puerto de Apache: $_"
        return $false
    }
}

function Reasignar-Puerto-Nginx-Win {
    param([int]$PuertoNuevo)

    # Localizar nginx.conf dinamicamente
    $NginxConfFile = Get-ChildItem -Path @("C:\tools", "C:\nginx", "$env:ProgramFiles") `
        -Filter "nginx.conf" -Recurse -ErrorAction SilentlyContinue |
        Select-Object -First 1

    if (-not $NginxConfFile) {
        Write-Err "No se encontro nginx.conf. Nginx no esta instalado o no es detectable."
        return $false
    }

    $NginxConf = $NginxConfFile.FullName
    $NginxBase = Split-Path (Split-Path $NginxConf)

    # Leer el puerto actual desde el archivo de configuracion
    $LineaListen = Get-Content $NginxConf -Encoding UTF8 |
        Where-Object { $_ -match "^\s*listen\s+\d+;" } | Select-Object -First 1
    $PuertoActual = if ($LineaListen -match "listen\s+(\d+)") { $Matches[1] } else { "desconocido" }
    Write-Info "Puerto actual de Nginx: $PuertoActual -> Nuevo: $PuertoNuevo"

    try {
        # Cambiar puerto en nginx.conf
        Cambiar-Puerto-Nginx-Win -Conf $NginxConf -Puerto $PuertoNuevo

        # Actualizar regla de firewall
        Remove-NetFirewallRule -DisplayName "HTTP-Custom-$PuertoActual" -ErrorAction SilentlyContinue
        Configurar-Firewall-Windows -Puerto $PuertoNuevo

        # Actualizar index.html con el nuevo puerto
        $WebRoot   = Join-Path $NginxBase "html"
        $Version   = "N/D"
        $IndexPath = Join-Path $WebRoot "index.html"
        if (Test-Path $IndexPath) {
            $HtmlContent = Get-Content $IndexPath -Raw -Encoding UTF8
            if ($HtmlContent -match '(?<=badge">)[\d.]+') { $Version = $Matches[0] }
        }
        Crear-Index-HTML-Win -Servicio "Nginx" -Version $Version `
            -Puerto $PuertoNuevo -WebRoot $WebRoot

        # Recargar Nginx con -s reload (no mata conexiones activas)
        $NginxExe = Join-Path $NginxBase "nginx.exe"
        if (Test-Path $NginxExe) {
            $TestResult = & $NginxExe -t -p $NginxBase 2>&1
            if ($TestResult -match "successful") {
                & $NginxExe -s reload -p $NginxBase 2>$null
                Start-Sleep -Seconds 2
                Write-Ok "Nginx reasignado: puerto $PuertoActual -> $PuertoNuevo"
            } else {
                Write-Err "Error de sintaxis en nginx.conf: $TestResult"
                return $false
            }
        } else {
            Write-Warn "nginx.exe no encontrado. Reinicia Nginx manualmente."
        }
        return $true
    } catch {
        Write-Err "Error reasignando puerto de Nginx: $_"
        return $false
    }
}

# Funcion principal de reasignacion - detecta el servicio y llama la funcion correcta
function Reasignar-Puerto {
    Write-Host "`n==== Reasignar Puerto de Servicio HTTP ====" -ForegroundColor Cyan
    Write-Host "  1) IIS"
    Write-Host "  2) Apache"
    Write-Host "  3) Nginx"

    $Op = Read-Host "Servicio a reasignar [1-3]"
    if (-not (Validar-Input -Valor $Op -Nombre "opcion")) { return }

    # Solicitar y validar el nuevo puerto
    # Se usa una version de Validar-Puerto que omite la comprobacion de "en uso"
    # porque el puerto viejo puede estar ocupado por el mismo servicio que vamos a reasignar
    while ($true) {
        $PuertoStr = Read-Host "Nuevo puerto de escucha (ej. 8080, 8888, 9090)"
        if (-not (Validar-Input -Valor $PuertoStr -Nombre "puerto")) { continue }

        [int]$PuertoNuevo = 0
        if (-not [int]::TryParse($PuertoStr, [ref]$PuertoNuevo)) {
            Write-Err "El puerto debe ser un numero entero."
            continue
        }

        $PuertosReservados = @(22, 21, 25, 443, 3306, 5432, 53, 67, 68, 110, 143, 3389)
        if ($PuertoNuevo -lt 1 -or $PuertoNuevo -gt 65535) {
            Write-Err "Puerto fuera de rango (1-65535)."; continue
        }
        if ($PuertosReservados -contains $PuertoNuevo) {
            Write-Err "Puerto $PuertoNuevo esta reservado."; continue
        }

        # Verificar que el puerto no este ocupado por OTRO proceso distinto al servicio
        $EnUso = Get-NetTCPConnection -LocalPort $PuertoNuevo -State Listen `
            -ErrorAction SilentlyContinue
        if ($EnUso) {
            Write-Err "Puerto $PuertoNuevo ya esta en uso por otro proceso."
            continue
        }

        Write-Ok "Puerto $PuertoNuevo disponible."
        break
    }

    $Ok = $false
    switch ($Op) {
        "1" { $Ok = Reasignar-Puerto-IIS    -PuertoNuevo $PuertoNuevo }
        "2" { $Ok = Reasignar-Puerto-Apache-Win -PuertoNuevo $PuertoNuevo }
        "3" { $Ok = Reasignar-Puerto-Nginx-Win  -PuertoNuevo $PuertoNuevo }
        default { Write-Err "Opcion invalida."; return }
    }

    if ($Ok) {
        Write-Ok "Reasignacion completada. Verifica con: curl -I http://localhost:$PuertoNuevo"
        Verificar-Servicio-Win -Servicio $Op -Puerto $PuertoNuevo
    } else {
        Write-Err "La reasignacion fallo. Revisa los mensajes anteriores."
    }
}


# BLOQUE 5: SEGURIDAD DE ENCABEZADOS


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

    $ConfLines = Get-Content $Conf -Encoding UTF8
    $ConfLines = $ConfLines | ForEach-Object {
        if ($_ -match "^#\s*LoadModule headers_module") {
            $_ -replace "^#\s*", ""
        } elseif ($_ -match "^#\s*LoadModule rewrite_module") {
            $_ -replace "^#\s*", ""
        } else { $_ }
    }
    $ConfLines | Set-Content $Conf -Encoding UTF8
    Write-Ok "mod_headers y mod_rewrite habilitados."

    # Recargar contenido actualizado para la siguiente verificacion
    $Contenido = Get-Content $Conf -Encoding UTF8 -Raw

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

    # Se lee el contenido, se modifica y se reescribe completo
    $Contenido = Get-Content $Conf -Encoding UTF8 -Raw

    # El bloque "if" NO esta permitido en http{}, solo en server{} o location{} tarde mucho encontrando esto xd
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


# BLOQUE 6: FIREWALL WINDOWS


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
                # verificar si ya existe la regla de bloqueo antes de crearla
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

# BLOQUE 7: USUARIO DEDICADO POR SERVICIO

function Crear-Usuario-IIS {
    $Usuario = "iis-service"

    try {
        $Existe = Get-LocalUser -Name $Usuario -ErrorAction SilentlyContinue
        if (-not $Existe) {
            # max 14 chars para net user
            # exactamente 10 chars seguros
            $Rnd      = Get-Random -Minimum 10000 -Maximum 99999
            $PwdPlain = "Aa!${Rnd}@T6"   # 11 chars: cumple complejidad y limite 14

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


# BLOQUE 8: PAGINA INDEX PERSONALIZADA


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


# BLOQUE 9: VERIFICACION FINAL


function Verificar-Servicio-Win {
    param(
        [string]$Servicio,
        [int]$Puerto
    )

    Write-Info "Verificando $Servicio en puerto $Puerto..."
    Start-Sleep -Seconds 3

    $Escuchando = Get-NetTCPConnection -LocalPort $Puerto -State Listen `
        -ErrorAction SilentlyContinue

    if ($Escuchando) {
        Write-Ok "Servicio escuchando en puerto $Puerto."
        Write-Info "Encabezados HTTP:"
        try {
            # Headers para mostrar encabezados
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


# BLOQUE 10: PRUEBAS CURL AUTOMATIZADAS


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
        # IIS devuelve 404 (Request Filtering), Apache/Nginx devuelven 403 o 405
        # Los tres codigos indican bloqueo exitoso del metodo
        if ($Code -eq 405 -or $Code -eq 403 -or $Code -eq 404) {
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
    $PuertosReservados = @(22, 21, 3306, 443, 3389)
    foreach ($P in $PuertosReservados) {
        # Validar-Puerto usa Write-Host (stream de informacion, no pipeline)
        # Por eso capturamos el resultado booleano directo en lugar de parsear texto
        $Resultado = Validar-Puerto -Puerto $P
        if ($Resultado -eq $false) {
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
