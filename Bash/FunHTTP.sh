#!/bin/bash
source ./FunGENERALES.sh
# Coleres para output primera vez que los utilizo xd
ROJO='\033[0;31m'
VERDE='\033[0;32m'
AMARILLO='\033[1;33m'
CYAN='\033[0;36m'
RESET='\033[0m'

#puertos reservados no permitidos
PUERTOS_RESERVADOS=(22 21 25 443 3306 5432 53 67 68 110 143)

mostrar_menu() {
    clear
    echo -e "${CYAN}"
    echo "╔══════════════════════════════════════════════════╗"
    echo "║   DESPLIEGUE DINÁMICO DE SERVIDORES HTTP - Linux  ║"
    echo "╠══════════════════════════════════════════════════╣"
    echo "║  1. Instalar Apache2                              ║"
    echo "║  2. Instalar Nginx                                ║"
    echo "║  3. Instalar Tomcat                               ║"
    echo "║  4. Verificar estado de servicios                 ║"
    echo "║  5. Salir                                         ║"
    echo "╚══════════════════════════════════════════════════╝"
    echo -e "${RESET}"
}

#BLOQUE 1: VALIDACIONES

# Valida que el puerto no esté reservado ni ocupado
validar_puerto() {
    local PUERTO=$1

    # Verificar que sea número
    if ! [[ "$PUERTO" =~ ^[0-9]+$ ]]; then
        echo -e "${ROJO}[ERROR] El puerto debe ser un número entero.${RESET}"
        return 1
    fi

    # Verificar rango válido
    if [ "$PUERTO" -lt 1 ] || [ "$PUERTO" -gt 65535 ]; then
        echo -e "${ROJO}[ERROR] Puerto fuera de rango (1-65535).${RESET}"
        return 1
    fi

    # Verificar si es puerto reservado
    for reservado in "${PUERTOS_RESERVADOS[@]}"; do
        if [ "$PUERTO" -eq "$reservado" ]; then
            echo -e "${ROJO}[ERROR] Puerto $PUERTO está reservado por otro servicio crítico.${RESET}"
            return 1
        fi
    done

    # Verificar si está ocupado
    if sudo ss -tlnp | grep -q ":${PUERTO}[^0-9]"; then
        local PROCESO
        PROCESO=$(sudo ss -tlnp | grep ":${PUERTO}" | awk '{print $NF}')
        echo -e "${ROJO}[ERROR] Puerto $PUERTO ya está en uso por: $PROCESO${RESET}"
        return 1
    fi

    echo -e "${VERDE}[OK] Puerto $PUERTO disponible.${RESET}"
    return 0
}

# Version de esta funcion solo cambia que incluye colores
validar_input() {
    local VALOR=$1
    local NOMBRE=$2

    if [ -z "$VALOR" ]; then
        echo -e "${ROJO}[ERROR] El campo '$NOMBRE' no puede estar vacío.${RESET}"
        return 1
    fi

    if [[ "$VALOR" =~ [[\`\;\|\&\$\>\<] ]]; then
        echo -e "${ROJO}[ERROR] El campo '$NOMBRE' contiene caracteres no permitidos.${RESET}"
        return 1
    fi

    return 0
}


verificar_todos() {

    echo -e "${CYAN}════ Estado de Servicios HTTP ════${RESET}"

    for SERVICIO in apache2 nginx tomcat9 tomcat10; do

        if systemctl is-active --quiet "$SERVICIO" 2>/dev/null; then

            PID=$(systemctl show -p MainPID --value "$SERVICIO")

            PUERTO=$(ss -ltnp 2>/dev/null | grep "$PID" | awk '{print $4}' | cut -d':' -f2 | head -1)

            echo -e "${VERDE}[ACTIVO]${RESET} $SERVICIO → Puerto: ${PUERTO:-desconocido}"

        else
            echo -e "${ROJO}[INACTIVO]${RESET} $SERVICIO"
        fi

    done
}


# BLOQUE 2: CONSULTA DE VERSIONES DINÁMICAS

obtener_versiones() {

    local PAQUETE=$1

    echo -e "${CYAN}[INFO] Consultando versiones disponibles de $PAQUETE...${RESET}"

    apt-get update -qq 2>/dev/null

    if [[ "$PAQUETE" == "tomcat" ]]; then

        # Tomcat se maneja por paquetes (tomcat9, tomcat10)
        apt-cache search "^tomcat" 2>/dev/null | grep -E "^tomcat[0-9]" | awk '{print $1}' | sort

    else

        # Latest (Candidate)
        LATEST=$(apt-cache policy "$PAQUETE" | awk '/Candidate:/ {print $2}')

        # Estable (segunda versión disponible)
        LTS=$(apt-cache madison "$PAQUETE" | awk '{print $3}' | sed -n '2p')

        echo "$LATEST|Latest"
        echo "$LTS|Estable"

    fi
}

seleccionar_version() {

    local SERVICIO=$1

    echo -e "${CYAN}════ Versiones disponibles de $SERVICIO ════${RESET}"

    mapfile -t VERSIONES < <(obtener_versiones "$SERVICIO")

    if [ ${#VERSIONES[@]} -eq 0 ]; then
        echo -e "${ROJO}[ERROR] No se encontraron versiones disponibles.${RESET}"
        return 1
    fi

    local i=1
    for v in "${VERSIONES[@]}"; do

        VERSION=$(echo "$v" | cut -d'|' -f1)
        TIPO=$(echo "$v" | cut -d'|' -f2)

        echo " $i) $VERSION ($TIPO)"
        ((i++))

    done

    while true; do

        read -rp "Selecciona una versión [1-${#VERSIONES[@]}]: " ELECCION

        validar_input "$ELECCION" "selección" || continue

        if [[ "$ELECCION" =~ ^[0-9]+$ ]] && \
           [ "$ELECCION" -ge 1 ] && \
           [ "$ELECCION" -le "${#VERSIONES[@]}" ]; then

            VERSION_ELEGIDA=$(echo "${VERSIONES[$((ELECCION-1))]}" | cut -d'|' -f1)
            break
        fi

        echo -e "${ROJO}Opción inválida.${RESET}"

    done

    echo -e "${VERDE}[OK] Versión seleccionada: $VERSION_ELEGIDA${RESET}"
}

# BLOQUE 3: INSTALACIÓN DE SERVIDORES


instalar_apache() {
    local VERSION=$1
    local PUERTO=$2

    # Directorio web exclusivo para Apache2
    local WEBROOT="/var/www/apache2"

    echo -e "${CYAN}[INFO] Instalando Apache2 versión: $VERSION en puerto: $PUERTO${RESET}"

    # Instalación silenciosa
    DEBIAN_FRONTEND=noninteractive apt-get install -y apache2="${VERSION}" 2>/dev/null || \
    DEBIAN_FRONTEND=noninteractive apt-get install -y apache2 2>/dev/null

    if [ $? -ne 0 ]; then
        echo -e "${ROJO}[ERROR] Falló la instalación de Apache2.${RESET}"
        return 1
    fi

    # Crear usuario dedicado si no existe
    crear_usuario_servicio "www-data" "$WEBROOT"

    # Apuntar DocumentRoot al directorio exclusivo de Apache2
    local VHOST="/etc/apache2/sites-enabled/000-default.conf"
    if [ -f "$VHOST" ]; then
        sed -i "s|DocumentRoot .*|DocumentRoot $WEBROOT|g" "$VHOST"
    fi

    # Permitir acceso al nuevo DocumentRoot
    cat > "/etc/apache2/conf-available/webroot-apache2.conf" <<EOF
<Directory $WEBROOT>
    Options -Indexes +FollowSymLinks
    AllowOverride None
    Require all granted
</Directory>
EOF
    a2enconf webroot-apache2 2>/dev/null

    # Cambiar puerto
    cambiar_puerto_apache "$PUERTO"

    # Seguridad de encabezados
    configurar_seguridad_apache

    # Configurar firewall
    configurar_firewall "$PUERTO"

    # Crear página index personalizada en su propio directorio
    crear_index_html "Apache2" "$VERSION" "$PUERTO" "$WEBROOT"

    # Habilitar y reiniciar servicio
    systemctl enable apache2 --quiet
    systemctl restart apache2

    echo -e "${VERDE}[OK] Apache2 instalado y configurado correctamente en puerto $PUERTO.${RESET}"
    echo -e "${CYAN}[INFO] Sirviendo contenido desde: $WEBROOT${RESET}"
}


instalar_nginx() {
    local VERSION=$1
    local PUERTO=$2

    # Directorio web exclusivo para Nginx
    local WEBROOT="/var/www/nginx"

    echo -e "${CYAN}[INFO] Instalando Nginx versión: $VERSION en puerto: $PUERTO${RESET}"

    DEBIAN_FRONTEND=noninteractive apt-get install -y nginx="${VERSION}" 2>/dev/null || \
    DEBIAN_FRONTEND=noninteractive apt-get install -y nginx 2>/dev/null

    if [ $? -ne 0 ]; then
        echo -e "${ROJO}[ERROR] Falló la instalación de Nginx.${RESET}"
        return 1
    fi

    # Crear usuario dedicado
    crear_usuario_servicio "www-data" "$WEBROOT"

    # Reescribir el site default de Nginx apuntando al directorio exclusivo
    # Se usa heredoc para evitar que un sed falle si el archivo tiene formato distinto
    local NGINX_DEFAULT="/etc/nginx/sites-enabled/default"
    local NGINX_AVAILABLE="/etc/nginx/sites-available/default"
    cat > "$NGINX_AVAILABLE" <<NGINXCONF
server {
    listen $PUERTO default_server;
    listen [::]:$PUERTO default_server;

    root $WEBROOT;
    index index.html index.htm;

    server_name _;

    location / {
        try_files \$uri \$uri/ =404;
    }
}
NGINXCONF

    # Asegurar que el enlace simbólico existe
    ln -sf "$NGINX_AVAILABLE" "$NGINX_DEFAULT" 2>/dev/null

    # Cambiar puerto
    cambiar_puerto_nginx "$PUERTO"

    # Seguridad de encabezados
    configurar_seguridad_nginx

    # Configurar firewall
    configurar_firewall "$PUERTO"

    # Crear página index personalizada en su propio directorio
    crear_index_html "Nginx" "$VERSION" "$PUERTO" "$WEBROOT"

    systemctl enable nginx --quiet
    systemctl restart nginx

    echo -e "${VERDE}[OK] Nginx instalado y configurado correctamente en puerto $PUERTO.${RESET}"
    echo -e "${CYAN}[INFO] Sirviendo contenido desde: $WEBROOT${RESET}"
}


instalar_tomcat() {
    local PAQUETE=$1   # ej: tomcat10
    local PUERTO=$2

    echo -e "${CYAN}[INFO] Instalando $PAQUETE en puerto: $PUERTO${RESET}"

    DEBIAN_FRONTEND=noninteractive apt-get install -y "$PAQUETE" 2>/dev/null

    if [ $? -ne 0 ]; then
        echo -e "${ROJO}[ERROR] Falló la instalación de $PAQUETE.${RESET}"
        return 1
    fi

    # Detectar versión instalada
    local VERSION
    VERSION=$(dpkg -l "$PAQUETE" 2>/dev/null | grep "^ii" | awk '{print $3}')

    # Directorio web exclusivo para este paquete Tomcat
    # Cada versión (tomcat9/tomcat10) ya tiene su propio path en /var/lib/
    local WEBROOT="/var/lib/${PAQUETE}/webapps/ROOT"

    # Crear usuario dedicado
    crear_usuario_servicio "tomcat" "/var/lib/${PAQUETE}"

    # Cambiar puerto en server.xml
    cambiar_puerto_tomcat "$PAQUETE" "$PUERTO"

    # Configurar firewall
    configurar_firewall "$PUERTO"

    # Crear página index personalizada en su propio directorio
    mkdir -p "$WEBROOT"
    crear_index_html "$PAQUETE" "$VERSION" "$PUERTO" "$WEBROOT"

    systemctl enable "$PAQUETE" --quiet
    systemctl restart "$PAQUETE"

    echo -e "${VERDE}[OK] $PAQUETE instalado y configurado en puerto $PUERTO.${RESET}"
    echo -e "${CYAN}[INFO] Sirviendo contenido desde: $WEBROOT${RESET}"
}


# BLOQUE 4: CAMBIO DE PUERTOS


cambiar_puerto_apache() {
    local PUERTO=$1
    local PORTS_CONF="/etc/apache2/ports.conf"
    local VHOST="/etc/apache2/sites-enabled/000-default.conf"

    echo -e "${CYAN}[INFO] Configurando puerto $PUERTO en Apache2...${RESET}"

    # Reemplazar puerto en ports.conf
    sed -i "s/Listen [0-9]*/Listen $PUERTO/g" "$PORTS_CONF"

    # Reemplazar VirtualHost
    if [ -f "$VHOST" ]; then
        sed -i "s/<VirtualHost \*:[0-9]*>/<VirtualHost *:$PUERTO>/g" "$VHOST"
    fi

    echo -e "${VERDE}[OK] Puerto de Apache2 cambiado a $PUERTO.${RESET}"
}

cambiar_puerto_nginx() {
    local PUERTO=$1
    local NGINX_AVAILABLE="/etc/nginx/sites-available/default"
    local NGINX_DEFAULT="/etc/nginx/sites-enabled/default"
    local NGINX_CONF="/etc/nginx/nginx.conf"

    echo -e "${CYAN}[INFO] Configurando puerto $PUERTO en Nginx...${RESET}"

    # Si el site default ya fue generado por instalar_nginx (heredoc), actualizar el puerto ahí
    if [ -f "$NGINX_AVAILABLE" ]; then
        sed -i -E "s/listen [0-9]+ default_server/listen $PUERTO default_server/g" "$NGINX_AVAILABLE"
        sed -i -E "s/listen \[::\]:[0-9]+ default_server/listen [::]:$PUERTO default_server/g" "$NGINX_AVAILABLE"
        ln -sf "$NGINX_AVAILABLE" "$NGINX_DEFAULT" 2>/dev/null
    else
        sed -i "s/listen[[:space:]]*[0-9]*/listen $PUERTO/g" "$NGINX_CONF"
    fi

    echo -e "${VERDE}[OK] Puerto de Nginx cambiado a $PUERTO.${RESET}"
}

cambiar_puerto_tomcat() {

    local PAQUETE=$1
    local PUERTO=$2
    local SERVER_XML="/etc/${PAQUETE}/server.xml"

    echo -e "${CYAN}[INFO] Configurando puerto $PUERTO en $PAQUETE...${RESET}"

    if [ ! -f "$SERVER_XML" ]; then
        echo -e "${ROJO}[ERROR] No existe $SERVER_XML${RESET}"
        return 1
    fi

    # Cambiar SOLO el conector HTTP
    sed -i -E 's/Connector port="[0-9]+"/Connector port="'"$PUERTO"'"/' "$SERVER_XML"

    echo -e "${VERDE}[OK] Puerto actualizado en server.xml${RESET}"

}

solicitar_puerto() {
    local PUERTO_INPUT
    while true; do
        read -rp "Ingresa el puerto de escucha (ej. 80, 8080, 8888): " PUERTO_INPUT
        validar_input "$PUERTO_INPUT" "puerto" || continue
        validar_puerto "$PUERTO_INPUT" && break
    done
    PUERTO_ELEGIDO=$PUERTO_INPUT
}

# BLOQUE 5: SEGURIDAD DE ENCABEZADOS


configurar_seguridad_apache() {
    echo -e "${CYAN}[INFO] Aplicando configuración de seguridad en Apache2...${RESET}"

    local SECURITY_CONF="/etc/apache2/conf-available/security.conf"

    if [ -f "$SECURITY_CONF" ]; then
        # Ocultar versión del servidor
        sed -i "s/^ServerTokens.*/ServerTokens Prod/" "$SECURITY_CONF"
        sed -i "s/^ServerSignature.*/ServerSignature Off/" "$SECURITY_CONF"

        # Si no existen las directivas, agregarlas
        grep -q "ServerTokens" "$SECURITY_CONF" || echo "ServerTokens Prod" >> "$SECURITY_CONF"
        grep -q "ServerSignature" "$SECURITY_CONF" || echo "ServerSignature Off" >> "$SECURITY_CONF"
    fi

    # Agregar encabezados de seguridad
    local HEADERS_CONF="/etc/apache2/conf-available/security-headers.conf"
 cat > "$HEADERS_CONF" <<EOF
<IfModule mod_headers.c>
    Header always set X-Frame-Options "SAMEORIGIN"
    Header always set X-Content-Type-Options "nosniff"
    Header always set X-XSS-Protection "1; mode=block"
</IfModule>

<Directory /var/www/>
    <LimitExcept GET POST HEAD>
        Require all denied
    </LimitExcept>
</Directory>
EOF

    a2enconf security-headers 2>/dev/null
    a2enmod headers 2>/dev/null

    echo -e "${VERDE}[OK] Seguridad de Apache2 configurada.${RESET}"
}

configurar_seguridad_nginx() {
    echo -e "${CYAN}[INFO] Aplicando configuración de seguridad en Nginx...${RESET}"

    local NGINX_CONF="/etc/nginx/nginx.conf"
    local SNIPPET="/etc/nginx/snippets/security-headers.conf"

    mkdir -p /etc/nginx/snippets

    # Ocultar versión del servidor (solo si no existe)
    if ! grep -q "server_tokens off" "$NGINX_CONF"; then
        
        sed -i '/http {/a\    server_tokens off;' "$NGINX_CONF"
    fi

    # Snippet solo con directivas globales
    cat > "$SNIPPET" <<EOF
# Ocultar versión de Nginx ya esta por deffault

# Encabezados de seguridad
add_header X-Frame-Options "SAMEORIGIN" always;
add_header X-Content-Type-Options "nosniff" always;
add_header X-XSS-Protection "1; mode=block" always;
EOF

    # Incluir snippet en el bloque http si no está ya
    if ! grep -q "security-headers.conf" "$NGINX_CONF"; then
        sed -i "/http {/a\\    include /etc/nginx/snippets/security-headers.conf;" "$NGINX_CONF"
    fi

    echo -e "${VERDE}[OK] Seguridad de Nginx configurada.${RESET}"
}



# BLOQUE 6: FIREWALL UFW


configurar_firewall() {
    local PUERTO=$1

    echo -e "${CYAN}[INFO] Configurando UFW para puerto $PUERTO...${RESET}"

    # Habilitar UFW si no está activo
    ufw --force enable 2>/dev/null

    # Permitir el puerto solicitado
    ufw allow "${PUERTO}/tcp" 2>/dev/null

    # Cerrar puertos HTTP por defecto si no son el elegido
    for PUERTO_DEFAULT in 80 8080 8888; do
        if [ "$PUERTO_DEFAULT" -ne "$PUERTO" ]; then
            # Solo cerrar si no hay otro servicio usándolo
            if ! sudo ss -tlnp | grep -q ":${PUERTO_DEFAULT}[^0-9]"; then
                ufw deny "${PUERTO_DEFAULT}/tcp" 2>/dev/null
                echo -e "${AMARILLO}[INFO] Puerto $PUERTO_DEFAULT cerrado (no utilizado).${RESET}"
            fi
        fi
    done

    ufw reload 2>/dev/null
    echo -e "${VERDE}[OK] Firewall configurado. Puerto $PUERTO abierto.${RESET}"
}


# BLOQUE 7: USUARIO DEDICADO POR SERVICIO


crear_usuario_servicio() {
    local USUARIO=$1
    local DIRECTORIO=$2

    if id "$USUARIO" &>/dev/null; then
        echo -e "${AMARILLO}[INFO] Usuario '$USUARIO' ya existe.${RESET}"
    else
        # -U asegura que se cree también el grupo con el mismo nombre
        useradd -r -s /sbin/nologin -d "$DIRECTORIO" -U "$USUARIO" 2>/dev/null
        echo -e "${VERDE}[OK] Usuario dedicado '$USUARIO' creado.${RESET}"
    fi

    # Asignar permisos al directorio web
    # 755 en directorios: el servidor (y otros procesos) pueden traversar
    # 644 en archivos:    lectura pública, escritura solo del dueño
    if [ -d "$DIRECTORIO" ]; then
        chown -R "$USUARIO:$USUARIO" "$DIRECTORIO"
        find "$DIRECTORIO" -type d -exec chmod 755 {} \;
        find "$DIRECTORIO" -type f -exec chmod 644 {} \;
        echo -e "${VERDE}[OK] Permisos aplicados en $DIRECTORIO para '$USUARIO'.${RESET}"
    fi
}



# BLOQUE 8: PÁGINA INDEX PERSONALIZADA


crear_index_html() {
    local SERVICIO=$1
    local VERSION=$2
    local PUERTO=$3
    local WEBROOT=$4
    VERSION=$(echo "$VERSION" | grep -oP '^\d+(\.\d+)+')
    VERSION="${VERSION:-N/A}"
    mkdir -p "$WEBROOT"

    cat > "${WEBROOT}/index.html" <<EOF
<!DOCTYPE html>
<html lang="es">
<head>
    <meta charset="UTF-8">
    <title>Servidor $SERVICIO</title>
    <style>
        body { font-family: Arial, sans-serif; background: #1e1e2e; color: #cdd6f4; 
               display: flex; justify-content: center; align-items: center; height: 100vh; margin: 0; }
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
        <p class="info">Servidor: <span class="badge">$SERVICIO</span></p>
        <p class="info">Versión: <span class="badge">$VERSION</span></p>
        <p class="info">Puerto: <span class="badge">$PUERTO</span></p>
        <hr style="border-color:#45475a; margin: 1rem 0;">
        <small style="color:#6c7086;">Desplegado automáticamente - Tarea 6</small>
    </div>
</body>
</html>
EOF

    echo -e "${VERDE}[OK] Página index.html creada en $WEBROOT.${RESET}"
}


# BLOQUE 9: VERIFICACIÓN FINAL


verificar_servicio() {
    local SERVICIO=$1
    local PUERTO=$2

    echo -e "${CYAN}[INFO] Verificando servicio $SERVICIO en puerto $PUERTO...${RESET}"
    sleep 10

    if sudo ss -tlnp | grep -q ":${PUERTO}"; then
        echo -e "${VERDE}[OK] Servicio escuchando en puerto $PUERTO.${RESET}"
        echo -e "${CYAN}[INFO] Encabezados HTTP:${RESET}"
        curl -sI "http://localhost:${PUERTO}" 2>/dev/null | head -10 || \
            echo -e "${AMARILLO}[AVISO] curl no disponible. Instala con: apt install curl${RESET}"
    else
        echo -e "${ROJO}[ERROR] El servicio no está escuchando en el puerto $PUERTO.${RESET}"
        echo -e "${AMARILLO}[DEBUG] Revisa logs: journalctl -xe | grep $SERVICIO${RESET}"
    fi
}
