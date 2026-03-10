# ============================================================
# main_windows.ps1 - Script Principal (Solo llamadas a funciones)
# Tarea 6: Despliegue Dinamico de Servicios HTTP Multi-Version
# ============================================================

# Cargar funciones desde archivo externo
#$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
#. "$ScriptDir\http_functions.ps1"
. .\FunGENERALES.ps1
. .\FunHTTP.ps1
# ---------------------------------------------
# MENU PRINCIPAL
# ---------------------------------------------
# ---------------------------------------------
# MAIN - PUNTO DE ENTRADA
# ---------------------------------------------
function Main {
    VerificarRoot

    while ($true) {
        Mostrar-Menu
        $Opcion = Read-Host "Selecciona una opcion [1-6]"

        if (-not (Validar-Input -Valor $Opcion -Nombre "opcion")) { continue }

        switch ($Opcion) {
            "1" {
                $Puerto = Solicitar-Puerto
                Instalar-IIS -Puerto $Puerto
                Verificar-Servicio-Win -Servicio "IIS" -Puerto $Puerto
                Read-Host "`nPresiona ENTER para continuar..."
            }
            "2" {
                # FIX: se usa la funcion generica Seleccionar-Version
                $Versiones = Obtener-Versiones-Apache-Win
                $Version = Seleccionar-Version -NombreServicio "Apache" -Versiones $Versiones
                if ($null -eq $Version) { break }
                $Puerto = Solicitar-Puerto
                Instalar-Apache-Win -VersionConEtiqueta $Version -Puerto $Puerto
                Verificar-Servicio-Win -Servicio "Apache" -Puerto $Puerto
                Read-Host "`nPresiona ENTER para continuar..."
            }
            "3" {
                $Versiones = Obtener-Versiones-Nginx-Win
                $Version = Seleccionar-Version -NombreServicio "Nginx" -Versiones $Versiones
                if ($null -eq $Version) { break }
                $Puerto = Solicitar-Puerto
                Instalar-Nginx-Win -VersionConEtiqueta $Version -Puerto $Puerto
                Verificar-Servicio-Win -Servicio "Nginx" -Puerto $Puerto
                Read-Host "`nPresiona ENTER para continuar..."
            }
            "4" {
                Verificar-Todos-Win
                Read-Host "`nPresiona ENTER para continuar..."
            }
            "5" {
                Menu-Pruebas
                Read-Host "`nPresiona ENTER para continuar..."
            }
            "6" {
                Write-Ok "Saliendo..."
                exit 0
            }
            default {
                Write-Err "Opcion invalida. Elige entre 1 y 6."
                Start-Sleep -Seconds 1
            }
        }
    }
}

# Ejecutar main
Main
