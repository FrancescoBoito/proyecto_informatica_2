#include "Medicion.h"
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// :: vincula la función con la clase; la lista tras : inicia los campos al crearla.
// El constructor deja las cuatro lecturas como desconocidas.
Medicion::Medicion()
    : temperaturaDht(NAN), humedad(NAN), temperaturaBmp(NAN), presion(NAN), rssi(0) {}

bool Medicion::cargar(const char *datos, int nuevoRssi) {
    // Arreglo temporal: la medición anterior se conserva si falla cualquier campo.
    float valores[4];
    // campo apunta al carácter donde empieza el campo que se está leyendo.
    const char *campo = datos;

    // Se esperan exactamente cuatro campos, separados por | excepto el último.
    for (int i = 0; i < 4; i++) {
        const char *fin;
        // '\0' es el carácter que marca el final de una cadena C.
        char separador = i == 3 ? '\0' : '|';

        // Los nodos envían nan al faltar un sensor. Se reconoce ese texto
        // directamente y se usa strtof para convertir las mediciones numéricas.
        if (strncmp(campo, "nan", 3) == 0 && campo[3] == separador) {
            // El puntero avanza tres posiciones, justo hasta el separador.
            valores[i] = NAN;
            fin = campo + 3;
        } else {
            char *finNumero;
            // strtof convierte texto a float y deja en finNumero dónde terminó.
            // &finNumero pasa la dirección de esa variable para que strtof la complete.
            valores[i] = strtof(campo, &finNumero);
            // Solo el texto exacto "nan" de arriba representa un sensor ausente.
            // isfinite rechaza infinito y otras escrituras de NaN de strtof.
            if (finNumero == campo || !isfinite(valores[i])) return false;
            fin = finNumero;
        }

        // Cada campo debe terminar exactamente en una barra o al final.
        if (*fin != separador) return false;
        // *fin lee el carácter apuntado; después del separador comienza el siguiente campo.
        if (i < 3) campo = fin + 1;
    }

    // Copiamos el objeto a una candidata local. Así esValida() puede revisar
    // todos los campos juntos sin alterar la última muestra ni su alarma.
    Medicion candidata = *this;
    candidata.temperaturaDht = valores[0];
    candidata.humedad = valores[1];
    candidata.temperaturaBmp = valores[2];
    candidata.presion = valores[3];
    candidata.rssi = nuevoRssi;
    if (!candidata.esValida()) return false;
    // La asignación ocurre una sola vez, después de validar los cuatro valores.
    *this = candidata;
    return true;
}

bool Medicion::esValida() const {
    // isnan permite el dato faltante; isfinite admite solo números ordinarios.
    // Cada sensor tiene su rango: DHT22 (-40..80 °C, cubre al DHT11),
    // humedad DHT (0..100 %), BMP180 (-40..85 °C y 300..1100 hPa).
    // Los límites son inclusivos. && exige que los cuatro campos sean admisibles.
    return (isnan(temperaturaDht) || (isfinite(temperaturaDht) && temperaturaDht >= -40 && temperaturaDht <= 80)) &&
           (isnan(humedad) || (isfinite(humedad) && humedad >= 0 && humedad <= 100)) &&
           (isnan(temperaturaBmp) || (isfinite(temperaturaBmp) && temperaturaBmp >= -40 && temperaturaBmp <= 85)) &&
           (isnan(presion) || (isfinite(presion) && presion >= 300 && presion <= 1100));
}

bool Medicion::prepararLinea(const char *numero, char *linea, unsigned capacidad) const {
    // El prefijo SERENO distingue los datos de los mensajes de diagnóstico.
    // snprintf escribe texto formateado en linea indicando la capacidad del
    // búfer. No escribe fuera de ese espacio, pero sí puede truncar el CSV.
    int escritos = snprintf(linea, capacidad, "SERENO,%s,%.1f,%.1f,%.1f,%.1f,%d",
                            numero, temperaturaDht, humedad, temperaturaBmp, presion, rssi);
    // Devuelve cuántos caracteres habría escrito sin contar el '\0'. Si ese
    // número es >= capacidad, la línea completa con terminador no entra y
    // prepararLinea devuelve false para que no se envíe un CSV truncado.
    return escritos >= 0 && static_cast<unsigned>(escritos) < capacidad;
}

// Usa el BMP180 para el frío en los dos nodos y la humedad que mide el DHT.
bool Medicion::hayAlarma(float limiteFrio, float limiteHumedad) {
    // isfinite descarta NAN e infinitos; un dato faltante no cambia el estado de frío.
    if (isfinite(temperaturaBmp)) {
        // Se libera el aviso con medio grado de margen para evitar encendidos repetidos.
        if (temperaturaBmp <= limiteFrio) alarmaFrio = true;
        else if (temperaturaBmp >= limiteFrio + 0.5f) alarmaFrio = false;
    }
    // || significa «o»: basta frío activo o humedad alta con lectura válida.
    return (isfinite(temperaturaBmp) && alarmaFrio) ||
           (isfinite(humedad) && humedad >= limiteHumedad);
}
