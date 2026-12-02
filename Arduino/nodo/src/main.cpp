#include <Arduino.h>
#include <SPI.h>
#include <LoRa.h>
#include "Sensores.h"

// PlatformIO compila este mismo programa para el nodo 1 o el nodo 2.
#if ID_NODO != 1 && ID_NODO != 2
#error "Compilar para nodo1 o nodo2 desde PlatformIO."
#endif

// Conexiones del RA-02 y los sensores en el ESP32-C3 SuperMini.
constexpr int PIN_SCK = 6, PIN_MISO = 5, PIN_MOSI = 7;
constexpr int PIN_CS = 10, PIN_RST = 0, PIN_DIO0 = 1;
constexpr int PIN_DHT = 4, PIN_BMP_SDA = 3, PIN_BMP_SCL = 20;

// El nodo 1 tiene DHT22; el nodo 2 tiene DHT11.
constexpr int TIPO_DHT = ID_NODO == 1 ? DHT22 : DHT11;
Sensores sensores(PIN_DHT, TIPO_DHT);

constexpr uint32_t PAUSA_RADIO_MS = 30;
constexpr uint32_t ESPERA_ACK_MS = 1000;

// Cada trama empieza con un identificador. El separador final impide que
// un ID sea confundido con el comienzo de otro (por ejemplo, 1 con 10).
const String id = String(ID_NODO);
const String nombre = String("NODO") + id;
const String prefijoConsulta = String("BASE|POLL|") + id + "|";
const String prefijoAck = String("BASE|ACK|") + id + "|";

// Después de enviar DATOS se guarda la secuencia hasta recibir el ACK.
// Una cadena vacía significa que no hay una respuesta pendiente.
String secuenciaPendiente;
uint32_t inicioEspera = 0;

// Acepta una secuencia de uno a diez dígitos decimales.
bool secuenciaValida(const String &texto) {
    if (texto.length() == 0 || texto.length() > 10) return false;

    for (unsigned int i = 0; i < texto.length(); i++) {
        if (texto[i] < '0' || texto[i] > '9') return false;
    }
    return true;
}

// Envía una trama y vuelve a dejar la radio escuchando.
bool transmitir(const String &trama) {
    delay(PAUSA_RADIO_MS);
    LoRa.idle();

    if (!LoRa.beginPacket()) {
        LoRa.receive();
        return false;
    }

    LoRa.print(trama);
    bool enviado = LoRa.endPacket() == 1;
    LoRa.receive();
    return enviado;
}

// Un POLL válido pide una medición. Leemos los sensores y respondemos DATOS.
void responderPoll(const String &trama) {
    // El prefijo ya se comprobó: lo que sigue es la secuencia de este POLL.
    String secuencia = trama.substring(prefijoConsulta.length());
    if (!secuenciaValida(secuencia)) return;

    Lecturas datos = sensores.leer();
    char valores[96];
    // Los cuatro valores viajan en este orden: temperatura DHT, humedad,
    // temperatura BMP180 y presión. Una lectura faltante se escribe como nan.
    snprintf(valores, sizeof(valores), "%.1f|%.1f|%.1f|%.1f",
             datos.temperaturaDht, datos.humedad,
             datos.temperaturaBmp, datos.presionHpa);

    String respuesta = nombre + "|DATOS|" + secuencia + "|" + valores;

    // Un nuevo POLL válido sustituye la espera anterior. Solo esperamos ACK
    // si el envío de DATOS salió correctamente.
    secuenciaPendiente = "";
    if (transmitir(respuesta)) {
        secuenciaPendiente = secuencia;
        inicioEspera = millis();
        Serial.println("Respuesta enviada. Esperando ACK de la base.");
    } else {
        Serial.println("Error al enviar la respuesta.");
    }
}

// Un ACK con el ID y la secuencia esperados permite contestar OK.
void responderAck() {
    String confirmacion = nombre + "|OK|" + secuenciaPendiente;

    // Borramos la espera antes de transmitir para no aceptar dos veces el ACK.
    secuenciaPendiente = "";
    bool okEnviado = transmitir(confirmacion);
    Serial.println(okEnviado ? "ACK recibido. OK enviado a la base."
                             : "ACK recibido. Error al enviar OK.");
}

// Decide qué hacer con la trama recibida. Las demás tramas se ignoran.
void procesarTrama(const String &trama) {
    if (trama.startsWith(prefijoConsulta)) {
        responderPoll(trama);
    } else if (secuenciaPendiente.length() > 0 &&
               trama == prefijoAck + secuenciaPendiente) {
        responderAck();
    }
}

// Prepara sensores, puerto serie y radio una sola vez al arrancar.
void setup() {
    Serial.begin(115200);
    sensores.iniciar(PIN_BMP_SDA, PIN_BMP_SCL);
    SPI.begin(PIN_SCK, PIN_MISO, PIN_MOSI, PIN_CS);
    LoRa.setPins(PIN_CS, PIN_RST, PIN_DIO0);

    if (!LoRa.begin(433000000)) {
        while (true) {
            Serial.println("Error: RA-02 no detectado.");
            delay(1500);
        }
    }

    // Estos parámetros tienen que coincidir con los de la base.
    LoRa.setSpreadingFactor(7);
    LoRa.setSignalBandwidth(125000);
    LoRa.setCodingRate4(5);
    LoRa.setSyncWord(0x12);
    LoRa.setPreambleLength(8);
    LoRa.setTxPower(10);
    LoRa.enableCrc();
    LoRa.receive();

    Serial.print(nombre);
    Serial.println(" listo. Esperando consultas de la base.");
}

// Si transcurrió un segundo sin ACK, dejamos de esperar esa secuencia.
void comprobarEsperaAck() {
    if (secuenciaPendiente.length() > 0 &&
        millis() - inicioEspera >= ESPERA_ACK_MS) {
        secuenciaPendiente = "";
        Serial.println("La base no confirmo a tiempo.");
    }
}

// Lee una trama LoRa completa, si hay alguna, y la entrega al procesador.
void escucharRadio() {
    int tamano = LoRa.parsePacket();
    if (tamano <= 0) return;

    String trama;
    trama.reserve(tamano);
    while (LoRa.available()) {
        trama += static_cast<char>(LoRa.read());
    }

    LoRa.receive();
    procesarTrama(trama);
}

// En cada vuelta revisamos el plazo del ACK y luego escuchamos la radio.
void loop() {
    comprobarEsperaAck();
    escucharRadio();
}