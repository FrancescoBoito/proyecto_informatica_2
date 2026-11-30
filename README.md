# El Sereno V4.2

**Sistema de monitoreo ambiental inalámbrico** para vigilar **frío (heladas) y humedad alta** en dos puntos distintos, con alarmas, registro histórico y gráficos en vivo en la computadora.

> En una frase: dos estaciones con sensores miden temperatura, humedad y presión; mandan los datos por radio a una base; la base muestra las mediciones en un LCD navegable con un botón y se conecta por USB a una PC que las guarda y avisa cuando hay riesgo de helada o humedad excesiva.

---

## Índice

1. [¿Qué problema resuelve?](#1-qué-problema-resuelve)
2. [Vista general](#2-vista-general)
3. [Hardware](#3-hardware)
4. [Esquema físico (layout)](#4-esquema-físico-layout)
5. [Cómo funciona paso a paso](#5-cómo-funciona-paso-a-paso)
6. [Protocolo de comunicación](#6-protocolo-de-comunicación)
7. [Alarmas](#7-alarmas)
8. [El panel de la PC](#8-el-panel-de-la-pc)
9. [Archivos que genera](#9-archivos-que-genera)
10. [Estructura del repositorio](#10-estructura-del-repositorio)
11. [Cómo compilar y poner en marcha](#11-cómo-compilar-y-poner-en-marcha)
12. [Parámetros técnicos](#12-parámetros-técnicos)
13. [Limitaciones y posibles mejoras](#13-limitaciones-y-posibles-mejoras)
14. [Cambios de la V4.1](#14-cambios-de-la-v41)
15. [Cambios de la V4.2](#15-cambios-de-la-v42)

---

## 1. ¿Qué problema resuelve?

Medir el clima en lugares alejados de la computadora (un campo, un invernadero, un patio) sin tender cables. El sistema:

- **Mide** temperatura, humedad relativa y presión atmosférica en **2 puntos**.
- **Transmite** los datos por radio LoRa, sin Wi-Fi ni internet.
- **Avisa** cuando la temperatura baja de un umbral (riesgo de helada) o la humedad supera un límite.
- **Acumula** cuánto «frío» sufrió cada punto a lo largo del tiempo (°C·min).
- **Guarda** las mediciones y eventos en archivos CSV.
- **Muestra** un resumen, cada nodo y el diagnóstico LoRa en el LCD de la base, sin necesitar una computadora para consultarlos.

---

## 2. Vista general

El sistema tiene **tres partes**:

| Parte | Qué es | Qué hace |
|---|---|---|
| **Nodo 1 y Nodo 2** | Placas con sensores a pie de campo | Miden y responden cuando la base les pregunta |
| **Base** | Placa central con pantalla LCD, botón y dos LEDs | Pregunta a los nodos por turnos, permite navegar entre pantallas y reenvía los datos a la PC |
| **Panel en la PC** | Programa hecho en Processing | Muestra datos y gráficos, configura límites, suena la alarma y guarda el historial |

### Diagrama funcional

```mermaid
flowchart LR
    subgraph CAMPO["Zona de medición"]
        N1["NODO 1<br/>ESP32-C3 + RA-02<br/>DHT22 + BMP180"]
        N2["NODO 2<br/>ESP32-C3 + RA-02<br/>DHT11 + BMP180"]
    end
    subgraph CENTRAL["Puesto central"]
        B["BASE<br/>ESP32 + RA-02<br/>LCD 16x2 + botón + LEDs"]
        PC["PC con Processing<br/>Panel El Sereno"]
    end
    N1 <-->|"Radio LoRa 433 MHz"| B
    N2 <-->|"Radio LoRa 433 MHz"| B
    B <-->|"USB serie 115200"| PC
    PC --> CSV1[("mediciones.csv")]
    PC --> CSV2[("eventos.csv")]
    PC --> SND["Alarma sonora"]
```

### Flujo de los datos

```mermaid
flowchart TD
    A["Sensores del nodo"] --> B["El nodo arma el mensaje DATOS"]
    B --> C["Radio LoRa"]
    C --> D["La base recibe DATOS, mide RSSI y valida las cifras"]
    D --> E["La base envía ACK"]
    E --> G["Si acepta la medición: SERENO por USB"]
    E --> F["Si llega OK, cierra el turno; los LEDs reflejan su resultado"]
    G --> H["Processing actualiza el nodo"]
    H --> I["CSV, gráficos y alarmas"]
```

---

## 3. Hardware

### Nodos (x2)

| Componente | Función |
|---|---|
| ESP32-C3 SuperMini | Microcontrolador |
| Módulo LoRa RA-02 (SX1278) | Radio de 433 MHz |
| DHT22 de 3 pines (nodo 1) / DHT11 de 3 pines (nodo 2) | Temperatura y humedad |
| BMP180 | Temperatura y presión (I²C, dirección 0x77) |

### Base (x1)

| Componente | Función |
|---|---|
| ESP32 (placa `esp32dev`) | Microcontrolador |
| Módulo LoRa RA-02 (SX1278) | Radio de 433 MHz |
| LCD 1602 con adaptador I²C (0x27) | Cuatro pantallas de mediciones y diagnóstico |
| Pulsador | Pulsación corta: cambiar pantalla; larga: volver a inicio |
| LED verde | Ambos nodos comunican correctamente |
| LED rojo | Falló la comunicación con uno o ambos nodos |
| Cable USB | Alimentación y conexión a la PC |

### PC

- Computadora con **Processing 4** (incluye `processing.serial`).
- Una salida de audio para la alarma sonora.

> El RA-02 se alimenta con **3,3 V**. Conectar una antena adecuada antes de transmitir. Los LEDs externos necesitan resistencia en serie (220–330 Ω).

En cada módulo DHT de tres pines, conectar el pin marcado `DATA` a GPIO4, `VCC` a 3,3 V y `GND` a GND. Revisar las etiquetas del módulo porque el orden físico de los pines puede variar.

---

## 4. Esquema físico (layout)

```
   ZONA DE MEDICIÓN                         PUESTO CENTRAL
  ┌────────────────────┐               ┌─────────────────────┐
  │ NODO 1             │    LoRa       │ BASE ESP32          │
  │ ESP32-C3           │◄─────────────►│ RA-02 433 MHz       │
  │ DHT22 + BMP180     │               │ LCD 1602            │
  └────────────────────┘               │ Botón + LED V/R     │
  ┌────────────────────┐    LoRa       │                     │
  │ NODO 2             │◄─────────────►│                     │──USB──►PC
  │ ESP32-C3           │               │                     │       Processing
  │ DHT11 + BMP180     │               └─────────────────────┘       CSV + audio
  └────────────────────┘
```

### Conexiones de pines

**Nodo (ESP32-C3 SuperMini), igual en los dos nodos:**

| Señal | Pin |
|---|---|
| RA-02 SCK | 6 |
| RA-02 MISO | 5 |
| RA-02 MOSI | 7 |
| RA-02 CS (NSS) | 10 |
| RA-02 RST | 0 |
| RA-02 DIO0 | 1 |
| DHT (datos) | 4 |
| BMP180 SDA | 3 |
| BMP180 SCL | 20 |

**Base (ESP32):**

| Señal | Pin |
|---|---|
| RA-02 SCK | 18 |
| RA-02 MISO | 19 |
| RA-02 MOSI | 23 |
| RA-02 CS (NSS) | 5 |
| RA-02 RST | 27 |
| RA-02 DIO0 | 33 |
| LCD SDA | 21 |
| LCD SCL | 22 |
| LED verde | 26 |
| LED rojo | 25 |
| Pulsador | 14 (entre GPIO14 y GND) |

El pulsador usa `INPUT_PULLUP`: normalmente lee `HIGH` y al presionarlo lee `LOW`. No necesita resistencia externa.

### Pantalla del panel de la PC (distribución)

```
┌────────────────────────────────────────────────────────────────────────────────────┐
│ [Logo: plantas y El Sereno]  MONITOREO AMBIENTAL / DOS ESTACIONES                  │
│                            [Puerto USB] [Actualizar] [Conectar] [CSV] [Sonido]    │
│                            Frío [0.0] Humedad [90.0] [Enviar límites] [Estado]    │
│ ┌──────────────────────────────────┐  ┌──────────────────────────────────┐         │
│ │ Nodo 1 · DHT22 + BMP180          │  │ Nodo 2 · DHT11 + BMP180          │         │
│ │ En línea · RSSI -72 dBm          │  │ En línea · RSSI -80 dBm          │         │
│ │ DHT 3.1 °C   Humedad 82.0 %      │  │ DHT 2.8 °C   Humedad 85.0 %      │         │
│ │ BMP 3.0 °C   Presión 912.4 hPa   │  │ BMP 2.9 °C   Presión 912.1 hPa   │         │
│ └──────────────────────────────────┘  └──────────────────────────────────┘         │
│ [Temperatura BMP]       [Humedad DHT]        [Presión BMP]                         │
│ Últimas 20 mediciones                                                              │
└────────────────────────────────────────────────────────────────────────────────────┘
```

*(Los valores son ilustrativos.)*

---

## 5. Cómo funciona paso a paso

### 5.1 La base manda: sistema de turnos

Los nodos no transmiten espontáneamente. La base intenta iniciar **un turno cada 2,5 segundos**, alternando nodo 1 y nodo 2; en condiciones normales, cada nodo tiene un turno cada 5 segundos. Si el turno sigue abierto o la radio tarda en transmitir, el inicio siguiente puede retrasarse.

La base guarda `nodoActual` y `proximoNodo` por separado. Al iniciar cada `POLL`, asigna el próximo con `(nodoActual % CANTIDAD_NODOS) + 1`: `%` calcula el resto y hace que después del ID 2 vuelva el ID 1. Los ID del protocolo son 1 y 2, mientras que los índices de los arreglos (`mediciones`, lecturas y resultados) son 0 y 1; se usa `ID - 1` para acceder a ellos. El siguiente ID se prepara aunque el turno actual falle, y cada nuevo `POLL` incrementa la secuencia.

### 5.2 Un turno completo (ida y vuelta)

```mermaid
sequenceDiagram
    participant B as BASE
    participant N as NODO
    participant PC as Processing
    B->>N: POLL (ID y secuencia)
    N->>B: DATOS (4 valores)
    B->>N: ACK (confirmación)
    B->>PC: SERENO por USB
    N->>B: OK (cierre)
```

Un turno se considera correcto a efectos del LED verde solo cuando llega el `OK` final con el ID y la secuencia esperados. Cada consulta lleva un número de secuencia para evitar confundir paquetes anteriores. Una medición aceptada se envía por USB al recibir `DATOS`, antes del `OK`; si después vence la espera de `OK`, el turno falla aunque esa medición ya llegó a Processing. Un fallo al transmitir `POLL` o `ACK`, o un vencimiento esperando `DATOS` u `OK`, también cierra el turno como fallido.

### 5.3 Estados de la base

```mermaid
stateDiagram-v2
    [*] --> ENTRE_TURNOS
    ENTRE_TURNOS --> ESPERANDO_DATOS: Envía POLL
    ESPERANDO_DATOS --> ESPERANDO_OK: Llegan DATOS, envía ACK
    ESPERANDO_DATOS --> ENTRE_TURNOS: Sin respuesta (1.2 s)
    ESPERANDO_OK --> ENTRE_TURNOS: Llega OK
    ESPERANDO_OK --> ENTRE_TURNOS: Sin OK (0.8 s)
```

Si falla un nodo, la base registra el error y sigue consultando al otro. La navegación LCD no detiene estas consultas.

`ENTRE_TURNOS`, `ESPERANDO_DATOS` y `ESPERANDO_OK` son valores del `enum Etapa`; `switch(etapa)` ejecuta el `case` activo y `break` sale de esa selección. La base compara `millis() - inicio` con el plazo de cada estado. La resta entre enteros sin signo sigue dando el intervalo correcto cuando el contador vuelve a cero, siempre que el plazo sea menor que una vuelta completa. El bucle sigue atendiendo radio, USB, botón, LED y LCD durante las esperas. Antes de enviar `ACK` hay una pausa de 30 ms para que el nodo cambie su radio de transmisión a recepción.

### 5.4 Navegación del LCD de la base (nuevo en V4.1)

**Pulsación corta:** avanza `Resumen → Nodo 1 → Nodo 2 → Diagnóstico → Resumen`.

**Pulsación larga (1,2 s):** vuelve al resumen. Se aplica antirrebote de 40 ms y se usa `millis()` para no bloquear el programa.

| Pantalla | Qué muestra |
|---|---|
| **0. Resumen** | Temperaturas BMP180 de ambos nodos y estado LoRa. Si al menos un BMP180 tiene una lectura válida y reciente ≤ 2 °C, muestra `ALERTA HELADA` |
| **1. Nodo 1** | Alterna cada 4 s entre temperatura DHT/humedad y temperatura BMP180/presión |
| **2. Nodo 2** | Igual que la anterior, pero para el segundo nodo |
| **3. Diagnóstico** | Resultado de los turnos, errores, RSSI y temperaturas mínimas y máximas desde el encendido |

`mostrarPantalla()` usa `switch(pantallaActual)` para elegir la vista; los `case 1` y `case 2` comparten el detalle y `pantallaActual - 1` selecciona el nodo. Cada `break` sale de la selección y luego `filaLCD()` escribe ambas filas. Un valor inesperado restablece el resumen.

Ejemplos del LCD 16x2:

```
N1:3.1 N2:2.8
LoRa OK 2/2

N1 D:3.1C
H:82%

N1 B:3.0C
P:912.4 hPa

N1:OK N2:ERR
Errores:0/2
```

Desde los 15 segundos sin una lectura nueva, el LCD la marca como desactualizada o muestra `--`. En el resumen, `ALERTA HELADA` aparece mientras al menos una temperatura BMP180 válida y reciente sea ≤ 2 °C; tiene prioridad sobre los mensajes de enlace. Si ninguna cumple esa condición, la segunda fila muestra `Esperando nodos`, `LoRa OK 2/2` o `FALLA COMUNIC.` según los turnos de radio. La temperatura DHT no participa en este aviso. `LoRa OK 2/2` indica el resultado de radio aunque alguna cifra aparezca como `--` por falta de una medición reciente.

### 5.5 LEDs de comunicaciones (nuevo en V4.1)

| LED | Cuándo se enciende |
|---|---|
| **Verde (GPIO26)** | Ya terminó al menos un turno de cada nodo y el último turno de radio de ambos terminó con el `OK` de su ID y secuencia |
| **Rojo (GPIO25)** | Ya terminó al menos un turno de cada nodo y el último turno de radio de alguno falló |
| **Ambos apagados** | Todavía no terminó un turno de cada nodo desde el arranque |

Los LEDs nunca se encienden juntos. **LED = resultado del último turno de radio; dato reciente y válido = estado de la medición.** Una trama dirigida al nodo y secuencia correctos con cifras inválidas recibe `ACK`, pero no actualiza ni publica la medición: si llega el `OK` final, el turno de radio cuenta como correcto. Un campo `nan`, la falta de una medición válida o su antigüedad no cambian por sí solos los LEDs. Las comprobaciones de vigencia siguen en el LCD y en Processing; las alarmas meteorológicas se indican allí.

### 5.6 Temperaturas mínima y máxima (nuevo en V4.1)

Para cada nodo se guardan dos números: mínima y máxima de temperatura **BMP180** desde el encendido. Cuando llega una nueva lectura válida, se compara con esos valores. No hace falta guardar todas las lecturas en memoria.

### 5.7 Recorrido de una medición concreta

Ejemplo: la base consulta al nodo 1 con secuencia `42`. En `Arduino/base/src/main.cpp`, `iniciarTurno()` transmite `BASE|POLL|1|42`. En `Arduino/nodo/src/main.cpp`, `procesarTrama()` llama a `Sensores::leer()` (`Arduino/nodo/lib/Sensores/Sensores.cpp`), forma las cuatro cifras y transmite `NODO1|DATOS|42|3.1|82.0|3.0|912.4` mediante `transmitir()`.

En la base, `recibirRadio()` entrega la trama y su RSSI a `procesarRespuesta()` (`Arduino/base/src/main.cpp`). Allí se comprueban ID y secuencia; `Medicion::cargar()` y `esValida()` (`Arduino/base/lib/Medicion/Medicion.cpp`) verifican formato y cifras antes de reemplazar la muestra previa. La base envía `ACK` aunque las cifras sean inválidas. Solo si `cargar()` las acepta, `procesarRespuesta()` marca la hora de la lectura y llama a `publicarMedicion()`: esta usa `Medicion::prepararLinea()` y escribe `SERENO,1,42,...` por USB **antes del `OK` final**.

En la PC, `draw()` (`Processing/ElSereno/ElSereno.pde`) llama a `leerSerie()` y `vigilarEnlaces()`. `procesarLinea()` (`Processing/ElSereno/Comunicacion.pde`) reconoce `SERENO`, comprueba ID, cantidad de campos, secuencia y rangos, y llama a `guardarPaquete()`. Esta llama a `Nodo.recibir()` (`Processing/ElSereno/Nodo.java`), luego a `ArchivosCsv.guardarMedicion()` (`Processing/ElSereno/ArchivosCsv.java`) para sumar una fila a `mediciones.csv` y al historial en memoria, y finalmente a `actualizarAlarmas()` (`Comunicacion.pde`). `dibujarPanel()` y `dibujarGrafico()` (`Processing/ElSereno/Panel.pde`) muestran la lectura y el historial.

Mientras tanto, el nodo responde al `ACK` con `OK` en `procesarTrama()`. `procesarRespuesta()` de la base cierra el turno al recibir ese `OK`; `actualizarLeds()` muestra el resultado del último turno **de cada nodo**, después de que ambos hayan tenido al menos uno. Recibir `DATOS` no garantiza que todas las cifras sean utilizables, y recibir `OK` confirma el intercambio de radio, no la calidad de los sensores.

### 5.8 Casos para explicar en la defensa

| Caso | Turno de radio y LEDs de la base | Medición previa | Qué puede mostrar Processing |
|---|---|---|---|
| No llega `DATOS` | Tras 1,2 s el turno falla. Los LEDs reflejan este resultado junto con el último turno del otro nodo. | Se conserva y envejece. | La lectura anterior hasta cumplir 15 s; después, `Sin mediciones válidas recientes`. Si nunca llegó una, espera la primera lectura. |
| Llega `DATOS`, pero no llega `OK` | Tras 0,8 s desde `ACK` el turno falla, aunque se haya publicado `SERENO`. | Si las cifras fueron aceptadas, la reemplaza la nueva medición; si no, se conserva. | Puede mostrar la nueva lectura y guardarla en CSV: Processing no recibe el resultado del turno. |
| Llega `DATOS` con cifras inválidas | La base envía `ACK`; si llega `OK`, el turno de radio es correcto. Si falta `OK`, falla. | Se conserva y envejece; no se publica `SERENO`. | La lectura anterior hasta 15 s; después, el aviso de falta de mediciones válidas recientes. |
| Un sensor envía `nan` | La base lo admite como campo ausente; si llega `OK`, el turno de radio es correcto. | La nueva medición reemplaza la anterior; ese campo queda ausente. | Recibe `SERENO`, guarda una celda vacía en CSV y muestra `--` o un hueco para ese campo. |
| Pasan 15 s sin medición válida | El tiempo por sí solo no cambia los LEDs: siguen los últimos turnos de ambos nodos. | Permanece en memoria e historial, pero vence para la vista actual. | `Sin mediciones válidas recientes` y evento `SIN_MEDICIONES_RECIENTES`, si la base sigue conectada y ya hubo una lectura. |

**Regla común:** ambos LEDs quedan apagados hasta evaluar al menos un turno de cada nodo. Después, el verde indica que los últimos turnos de ambos terminaron con `OK`; el rojo, que al menos uno falló. El color nunca se deduce de un solo paquete ni de la antigüedad de una medición.

---

## 6. Protocolo de comunicación

### 6.1 Por radio (base ↔ nodos)

Son mensajes de texto separados por `|`:

| Mensaje | Quién lo envía | Ejemplo |
|---|---|---|
| Consulta | Base | `BASE\|POLL\|1\|42` |
| Datos | Nodo | `NODO1\|DATOS\|42\|3.1\|82.0\|3.0\|912.4` |
| Confirmación | Base | `BASE\|ACK\|1\|42` |
| Cierre | Nodo | `NODO1\|OK\|42` |

Los cuatro valores son temperatura DHT (°C), humedad (%), temperatura BMP180 (°C), presión (hPa). Si falla un sensor, su valor viaja como `nan`.

`Medicion::cargar()` exige exactamente cuatro campos y valida una copia temporal antes de reemplazar la última lectura. `esValida() const` admite `nan` como lectura ausente de un campo, pero rechaza infinitos y cifras finitas fuera de los rangos inclusivos: DHT de −40 a 80 °C (rango amplio del DHT22 que también cubre el DHT11 instalado), humedad de 0 a 100 %, BMP180 de −40 a 85 °C y presión de 300 a 1100 hPa. `isfinite` distingue números utilizables de `NaN` e infinitos. Una trama bien dirigida con cifras inválidas recibe `ACK` por recepción, pero no actualiza ni publica la medición; si llega `OK`, la ida y vuelta de radio cuenta como correcta. La muestra anterior conserva su antigüedad y puede vencer. Un `nan` se muestra como `--` o celda vacía y no activa la alarma de ese campo; las otras lecturas de la misma trama siguen disponibles.

### 6.2 Por USB (base ↔ PC), a 115200 baudios

| Dirección | Mensaje | Significado |
|---|---|---|
| Base → PC | `SERENO,nodo,sec,tDht,hum,tBmp,presión,rssi` | Una medición |
| Base → PC | `BASE_LISTA` | Terminó de arrancar |
| Base → PC | `ESTADO_BASE` | Estado periódico cada 3 s |
| PC → Base | `CONFIG,frío,humedad` | Nuevos límites |
| Base → PC | `CONFIG_OK,frío,humedad` | Límites aceptados |
| Base → PC | `CONFIG_ERROR` | Límites rechazados |

**El formato de los mensajes serie se mantiene:** los gráficos leen las mismas mediciones `SERENO` que el panel ya guardaba en CSV.

La base arma la línea serie con `snprintf` dentro de `Medicion::prepararLinea()`: indica la capacidad del búfer y comprueba el número de caracteres que habría escrito. Si la línea completa, incluido el terminador nulo, no cabe, no la envía; `snprintf` por sí solo podría truncarla.

---

## 7. Alarmas

| Alarma | Se activa cuando | Se desactiva cuando | Sensor |
|---|---|---|---|
| **Frío / helada de Processing** | Temperatura ≤ límite configurado | Temperatura ≥ límite + 0,5 °C | BMP180 |
| **Humedad alta de Processing** | Humedad ≥ límite configurado | Humedad por debajo del límite | DHT |
| **Aviso local del LCD** | Algún BMP180 válido y reciente ≤ 2,0 °C | Ningún BMP180 válido y reciente ≤ 2,0 °C | BMP180 |

- Valores iniciales de Processing: frío **0,0 °C** y humedad **90 %**.
- Límites aceptados por USB: frío entre −40 y 85 °C; humedad entre 0 y 100 %.
- El margen de 0,5 °C de la alarma original evita oscilaciones.
- Las alarmas meteorológicas siguen apareciendo en Processing, con eventos CSV y pitido de 880 Hz.
- La temperatura DHT se muestra en el panel y el LCD, y se registra en `mediciones.csv`; no se usa para la alerta de frío de Processing ni para el frío acumulado de TP9. La humedad DHT sí se usa para la alerta de humedad alta.
- **El aviso local de 2 °C es independiente del límite configurable por Processing**: es un texto en el resumen del LCD, no un pitido ni un evento de alarma de Processing. Permite advertir un posible riesgo antes de llegar a 0 °C.

### Frío acumulado (°C·min)

Processing usa la **integración numérica de Euler** con la muestra anterior
para calcular, por separado para cada nodo, cuánto tiempo y cuánto estuvo la
temperatura BMP180 por debajo del límite configurado:

```
aporte = max(0, límite de frío − temperatura anterior) × minutos transcurridos
frío acumulado = frío acumulado anterior + aporte
```

Por ejemplo, con un límite de 0 °C, una muestra anterior de −2 °C y un
intervalo de 6 segundos (0,1 minutos), el aporte es 0,2 °C·min. El valor aparece en la
tarjeta de cada nodo y en la columna `frio_c_min` del CSV. No activa una alarma
nueva: las alarmas existentes siguen usando las lecturas instantáneas.

El método aproxima el intervalo con la temperatura BMP180 del comienzo.
`integrarFrio()` comprueba que ambas temperaturas BMP180 sean números
utilizables y que el tiempo transcurrido sea mayor que cero y menor que 15
segundos. Si falta alguna temperatura, el tiempo no es válido o la pausa llega
a 15 segundos, ese tramo aporta cero. También aporta cero si la temperatura
anterior no estaba por debajo del límite. `Nodo.recibir()` omite el tramo
después de una desconexión y el que cruza un cambio del límite de frío. El
acumulado se reinicia al cerrar Processing. Ver
`TP9_Calculo_Numerico.md` para la elección del método, las pruebas y sus límites.

---

## 8. El panel de la PC

Hecho en **Processing 4** (Java). La interfaz incluye:

- Elegir el puerto USB y conectar la base.
- Ver el estado de la base y los dos nodos, con RSSI.
- Configurar límites de frío y humedad y esperar confirmación.
- Consultar las últimas 20 mediciones y desplazarse por la tabla con la rueda del mouse.
- Ver tendencias en vivo de temperatura BMP180, humedad DHT y presión BMP180 de ambos nodos. Al iniciar, los gráficos recuperan hasta 120 lecturas recientes del CSV; las nuevas lecturas se agregan automáticamente.
- Comparar temperatura y humedad con los umbrales confirmados por la base.
- Abrir los CSV y probar la alarma sonora.
- Registrar cambios de conexión, lecturas y alarmas.

El logo original aparece completo en la cabecera. La paleta usa marrón y crema; el **nodo 1** aparece en verde oliva y el **nodo 2** en terracota. Las líneas rojas de los gráficos de temperatura y humedad indican el límite confirmado. Si una lectura falta, el gráfico deja un hueco en esa serie; las mediciones anteriores siguen disponibles.

---

## 9. Archivos que genera

Se guardan en `Processing/ElSereno/datos/`, carpeta que no se sube al repositorio.

**`mediciones.csv`**

```
fecha_hora,nodo,secuencia,temp_dht_c,humedad_pct,temp_bmp_c,presion_hpa,rssi_dbm,frio_c_min
```

**`eventos.csv`**

```
fecha_hora,nodo,tipo,detalle
```

| Tipo | Cuándo |
|---|---|
| `INICIO` / `CIERRE` | Se abre o cierra el programa |
| `BASE_CONECTADA` / `BASE_RECONEXION` / `BASE_REINICIADA` / `BASE_DESCONECTADA` | Cambios en la base |
| `MEDICION_INICIAL` / `MEDICIONES_REANUDADAS` / `SIN_MEDICIONES_RECIENTES` | Primera medición, reanudación y 15 s sin una medición válida de un nodo mientras la base sigue conectada |
| `HELADA_ACTIVA` / `HELADA_RECUPERADA` | Alarma de frío |
| `HUMEDAD_ACTIVA` / `HUMEDAD_RECUPERADA` | Alarma de humedad |
| `CAMBIO_UMBRAL` | Cambio de límites confirmado |

La fecha y hora provienen de la PC, porque la base no tiene reloj propio.

`eventos.csv` se anexa sin reescribir sus filas anteriores: archivos históricos pueden conservar `NODO_EN_LINEA`, `NODO_RECUPERADO` y `NODO_SIN_SENAL`. Esos nombres antiguos tampoco prueban por sí mismos una falla LoRa; el panel solo conoce las mediciones `SERENO` recibidas.

---

## 10. Estructura del repositorio

```
El_Sereno_V4/
├── README.md
├── download.webp            Logo original de referencia
├── TP9_Calculo_Numerico.md    Método de Euler, pruebas y conclusiones
├── .gitignore
├── Arduino/
│   ├── nodo/
│   │   ├── platformio.ini         Entornos nodo1 y nodo2
│   │   ├── src/main.cpp           LoRa: responde consultas
│   │   └── lib/Sensores/          DHT y BMP180
│   └── base/
│       ├── platformio.ini
│       ├── src/main.cpp           Radio, USB, LCD, botón y LEDs
│       └── lib/Medicion/
│           ├── Medicion.h         Clase y métodos de consulta (getters)
│           └── Medicion.cpp       Validación de mediciones
└── Processing/
    └── ElSereno/
        ├── ElSereno.pde           Programa principal
        ├── Comunicacion.pde       Serie, protocolo, límites, alarmas y sonido
        ├── Panel.pde              Interfaz, controles, tabla y gráficos
        ├── Nodo.java              Estado y frío acumulado
        ├── ArchivosCsv.java       Lectura y escritura CSV
        └── data/
            ├── logo.png           Copia PNG para loadImage()
            └── alarma.wav         Pitido corto para Java Sound
```

Processing busca `logo.png` y `alarma.wav` en `Processing/ElSereno/data/`. El PNG conserva el diseño de `download.webp` y evita depender de la compatibilidad WebP del equipo. El WAV se reproduce con `Clip.start()`, que vuelve enseguida al programa. No se agregaron bibliotecas externas. `Nodo.java` y `ArchivosCsv.java` conservan sus interfaces y formatos.

---

## 11. Cómo compilar y poner en marcha

### Requisitos

- [PlatformIO](https://platformio.org/) (VS Code o línea de comandos).
- [Processing 4](https://processing.org/download).

### Paso 1: cargar los nodos

Desde `Arduino/nodo`:

```bash
pio run -e nodo1 -t upload     # placa con DHT22
pio run -e nodo2 -t upload     # placa con DHT11
```

El firmware selecciona DHT22 para `nodo1` y DHT11 para `nodo2`. Si se cambió esa selección en `Arduino/nodo/src/main.cpp`, hay que volver a cargar ambos nodos.

### Paso 2: cargar la base

Desde `Arduino/base`:

```bash
pio run
pio run -t upload
```

Al iniciar, la base muestra el resumen en el LCD. El primer par de turnos determina el color del LED de comunicaciones.

### Paso 3: probar el botón y los LEDs

1. Conectar el pulsador entre GPIO14 y GND.
2. Conectar LED verde a GPIO26 y LED rojo a GPIO25, **cada uno con su resistencia en serie**, con el cátodo a GND.
3. Presionar brevemente el botón: avanzar por las cuatro pantallas.
4. Mantenerlo 1,2 s: volver al resumen.
5. Verificar LED verde cuando ambos nodos respondan con `OK` y rojo cuando falle uno.

### Paso 4: abrir el panel

1. Abrir `Processing/ElSereno/ElSereno.pde` en Processing 4. Deben estar juntas las tres pestañas `.pde`, las dos clases `.java` y la carpeta `data/`. Si se descargó un ZIP, descomprimirlo completo antes de abrir el sketch.
2. Pulsar **Ejecutar** en Processing.
3. Seleccionar el puerto USB de la base y conectar.
4. Cerrar antes el monitor serie de PlatformIO, si estaba abierto.
5. Ajustar los límites y pulsar **Enviar límites**.
6. Verificar que lleguen lecturas de los dos nodos: los gráficos y la tabla se actualizarán automáticamente.

### Si algo no anda

| Síntoma | Qué revisar |
|---|---|
| LCD dice `ERROR LoRa` | SPI y alimentación de 3,3 V del RA-02 |
| Nodo muestra error de LoRa | Conexiones y antena del nodo |
| LED rojo fijo | Revisar `POLL`, `DATOS`, `ACK` y `OK` de cada nodo en el monitor serie |
| Pulsador no cambia pantalla | GPIO14 a GND, sin conexión a 3,3 V |
| Pantalla dice `Dato desactual.` | No hay medición reciente (menos de 15 s) |
| Processing dice `Esperando base` | Puerto USB, monitor serie cerrado |
| Processing dice `Cannot find a class or type named "Nodo"` | Comprobar que `Nodo.java` esté junto a `ElSereno.pde` dentro de `Processing/ElSereno/`; abrir el proyecto descomprimido completo |
| Un valor aparece como `--` | El sensor o el nodo no informó ese dato |
| Aparece `No se pudo reproducir el sonido` | Comprobar salida de audio y `Processing/ElSereno/data/alarma.wav` |

---

## 12. Parámetros técnicos

| Parámetro | Valor |
|---|---|
| Frecuencia LoRa | 433 MHz |
| Spreading factor | 7 |
| Ancho de banda | 125 kHz |
| Coding rate | 4/5 |
| Palabra de sincronía | 0x12 |
| Preámbulo | 8 símbolos |
| Potencia de transmisión | 10 dBm |
| CRC | Activado |
| Intervalo entre turnos | 2,5 s (cada nodo cada 5 s) |
| Espera de datos | 1,2 s |
| Espera de OK | 0,8 s |
| Vigencia de los datos | 15 s |
| Velocidad USB | 115200 baudios |
| Pulsación larga | 1,2 s |
| Antirrebote | 40 ms |
| Actualización del LCD | 500 ms |
| Alternancia de detalles | 4 s |
| Aviso local de helada | BMP180 ≤ 2,0 °C |
| Librerías nodo | LoRa 0.8.0, DHT 1.4.6, Unified Sensor 1.1.15, BMP085 1.2.4 |
| Librerías base | LoRa ^0.8.0, LiquidCrystal_I2C ^1.1.4 |
| Plataforma | espressif32 6.9.0 |

---

## 13. Limitaciones y posibles mejoras

- **Solo dos nodos operativos:** los datos y turnos de la base usan arreglos y Processing conserva un objeto `Nodo` por estación desde el arranque. Aun así, `CANTIDAD_NODOS` permanece en 2: un tercer nodo requiere firmware y entorno de compilación propios, validación del protocolo completo, más vistas en el LCD 16×2 y rediseñar tarjetas, posiciones, leyenda y colores de los gráficos. Cambiar solo esa constante no alcanza.
- **Sin reloj propio:** la PC registra la fecha y hora de los CSV.
- **Sin cifrado:** los mensajes LoRa viajan en texto plano.
- **Sin aviso remoto:** la alarma sonora depende de la PC.
- **LCD pequeño:** las pantallas de cada nodo alternan valores cada 4 segundos.
- **Extremos volátiles:** las temperaturas mínima y máxima se reinician al apagar la base.
- **Mejoras posibles:** gráficos de períodos más largos, más nodos y alimentación solar de bajo consumo.

---

## 14. Cambios de la V4.1

La V4.1 mantuvo el protocolo `POLL/DATOS/ACK/OK`, las frecuencias y los parámetros LoRa. Originalmente el panel de Processing no cambió.

En esa versión se modificó el programa de la base:

- Un botón para recorrer cuatro vistas; pulsación larga para regresar al resumen.
- LED verde y rojo dedicados al estado de comunicación con los dos nodos.
- Resumen con temperaturas BMP180 y aviso de riesgo de helada a 2 °C.
- Pantallas individuales que alternan las cuatro mediciones de cada nodo.
- Diagnóstico con RSSI, errores y temperaturas mínima y máxima.
- Datos con antigüedad mayor a 15 s identificados como vencidos.
- Código comentado, sin nuevas dependencias, con `millis()` para la navegación.

---

## 15. Cambios de la V4.2

- Se renovó el panel de Processing con tarjetas para cada nodo y gráficos en vivo de temperatura BMP180, humedad DHT y presión BMP180.
- El nodo 1 usa DHT22; el nodo 2 usa DHT11. El panel actual los distingue en verde oliva y terracota.
- Se muestran los umbrales de temperatura y humedad en los gráficos. La tabla conserva las últimas 20 filas con desplazamiento.
- El panel recupera hasta 120 mediciones recientes de `mediciones.csv` al abrirse y agrega las nuevas lecturas sin alterar el formato del archivo.
- Se mantienen la comunicación `POLL/DATOS/ACK/OK`, los mensajes USB, las alarmas y los archivos CSV.
- Se ajustó el firmware a los sensores instalados: nodo 1 con DHT22 y nodo 2 con DHT11.
- Se corrigieron las conexiones de la base según el firmware actual: pulsador en GPIO14, LED verde en GPIO26 y LED rojo en GPIO25.

El panel conserva el protocolo y los formatos CSV de V4.2; la distribución actual y las pruebas de este refactor se describen arriba y en el diff.
