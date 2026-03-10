#!/bin/bash
# ============================================================
# Urbina Trujillo Cesar Manuel
# Tarea 6: Despliegue Dinámico de Servicios HTTP Multi-Versión
# ============================================================

# Cargar funciones desde archivo externo
#SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
#source "${SCRIPT_DIR}/http_functions.sh"
source ./FunGENERALES.sh
source ./FunHTTP.sh

main() {
    VerificarRoot

    local OPCION
    while true; do
        mostrar_menu
        read -rp "Selecciona una opción [1-5]: " OPCION
        validar_input "$OPCION" "opción" || continue

        case $OPCION in
            1)
                seleccionar_version apache2
                solicitar_puerto
                instalar_apache "$VERSION_ELEGIDA" "$PUERTO_ELEGIDO"
                verificar_servicio "apache2" "$PUERTO_ELEGIDO"
                read -rp "Presiona ENTER para continuar..."
                ;;
            2)
                seleccionar_version nginx
                solicitar_puerto
                instalar_nginx "$VERSION_ELEGIDA" "$PUERTO_ELEGIDO"
                verificar_servicio "nginx" "$PUERTO_ELEGIDO"
                read -rp "Presiona ENTER para continuar..."
                ;;
            3)
                seleccionar_version tomcat
                solicitar_puerto
                instalar_tomcat "$VERSION_ELEGIDA" "$PUERTO_ELEGIDO"
                verificar_servicio "$VERSION_ELEGIDA" "$PUERTO_ELEGIDO"
                read -rp "Presiona ENTER para continuar..."
                ;;
            4)
                verificar_todos
                read -rp "Presiona ENTER para continuar..."
                ;;
            5)
                echo -e "${VERDE}Saliendo...${RESET}"
                exit 0
                ;;
            *)
                echo -e "${ROJO}Opción inválida. Elige entre 1 y 5.${RESET}"
                sleep 1
                ;;
        esac
    done
}

# Ejecutar main
main
