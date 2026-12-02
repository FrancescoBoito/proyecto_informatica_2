// Serial.list() es de Processing: devuelve un arreglo con los puertos detectados.
// Busca los puertos disponibles y selecciona el primero de la lista nueva.
void listarPuertos() {
  puertos = Serial.list();
  puertoElegido = 0;
  // null significa que no hay conexión; ?: elige el texto según haya puertos.
  if (puerto == null) aviso = puertos.length == 0 ? "No hay puertos serie." : "Elegí el puerto USB de la base.";
}

// Abre el puerto elegido. La base debe identificarse antes de aceptar el estado en línea.
void conectar() {
  if (puertos.length == 0) return;
  // try/catch es Java: un puerto ocupado o ausente puede lanzar una excepción.
  try {
    puertoActivo = puertos[puertoElegido];
    // new crea el puerto Processing a 115200 baudios; this refiere al sketch.
    puerto = new Serial(this, puertoActivo, 115200);
    puerto.clear();
    ultimaActividadBase = relojMs();
    estado = ESPERA;
    aviso = "Esperando a la base en " + puertoActivo;
  } catch (RuntimeException error) {
    cerrarPuerto("No se pudo abrir el puerto. Revisá si lo usa el monitor serie.");
  }
}

// Libera el USB y deja fuera de línea las lecturas, conservando el historial.
void cerrarPuerto(String motivo) {
  Serial anterior = puerto;
  puerto = null;
  if (estado == MONITOREO) evento(0, "BASE_DESCONECTADA", motivo);
  estado = DESCONEXION;
  esperandoConfig = false;
  // Este for de Java recorre los dos objetos Nodo sin usar un índice.
  for (Nodo nodo : nodos) nodo.enLinea = false;
  if (anterior != null) {
    try {
      anterior.stop();
    } catch (RuntimeException error) {
      println("El puerto ya no estaba disponible.");
    }
  }
  aviso = motivo;
}

// Lee como máximo 25 líneas completas por draw() para mantener ágil la pantalla.
void leerSerie() {
  if (puerto == null) return;
  try {
    for (int i = 0; i < 25 && puerto.available() > 0; i++) {
      // readStringUntil es de Processing y espera el fin de línea enviado por la base.
      String linea = puerto.readStringUntil('\n');
      if (linea == null) break;
      // trim es de Processing; quita el salto de línea y espacios de los extremos.
      procesarLinea(trim(linea), relojMs());
      if (puerto == null) return;
    }
  } catch (RuntimeException error) {
    cerrarPuerto("Se perdió el puerto USB.");
  }
}

// Separa las mediciones y respuestas de control de los mensajes de diagnóstico.
void procesarLinea(String linea, long ahora) {
  if (linea.equals("BASE_LISTA") || linea.equals("ESTADO_BASE")) {
    verBase(ahora, linea.equals("BASE_LISTA"));
    return;
  }
  if (linea.equals("CONFIG_ERROR") && esperandoConfig) {
    esperandoConfig = false;
    aviso = "La base rechazó los límites.";
    return;
  }

  // split es de String (Java); -1 conserva campos vacíos para validar el formato.
  String[] campos = linea.split(",", -1); // Conserva los campos vacíos.
  if (campos.length == 3 && campos[0].equals("CONFIG_OK")) {
    confirmarLimites(campos);
    return;
  }
  // || significa «o» y ! niega. Ocho campos: etiqueta, nodo, secuencia,
  // cuatro mediciones y RSSI. Las líneas de diagnóstico quedan fuera.
  if (campos.length != 8 || !campos[0].equals("SERENO")) return;

  // El ID se convierte a índice comprobando el tamaño real del arreglo.
  int indice = indiceNodo(campos[1]);
  if (indice < 0) return; // Nodo no reconocido.

  // La secuencia debe tener entre 1 y 10 dígitos, sin letras ni signos.
  boolean secuenciaValida = campos[2].matches("[0-9]{1,10}");
  if (!secuenciaValida) return; // Secuencia mal formada.

  try {
    float tDht = leerNumero(campos[3]);
    float humedad = leerNumero(campos[4]);
    float tBmp = leerNumero(campos[5]);
    float presion = leerNumero(campos[6]);
    int rssi = Integer.parseInt(campos[7]);
    // La base valida estos rangos, pero la PC también debe descartar una
    // línea corrupta antes de cambiar Nodo, CSV o alarmas. NaN indica sensor ausente.
    if (!datoEnRango(tDht, -40, 80) || !datoEnRango(humedad, 0, 100) ||
        !datoEnRango(tBmp, -40, 85) || !datoEnRango(presion, 300, 1100)) return;
    // Una medición válida también prueba que la base está activa.
    verBase(ahora, false);
    if (estado != MONITOREO) return;
    // El índice ya fue validado antes de acceder al arreglo.
    Nodo nodo = nodos[indice];
    guardarPaquete(nodo, ahora, campos[2], tDht, humedad, tBmp, presion, rssi);
  } catch (NumberFormatException error) {
    println("Se omitió una línea de medición inválida.");
  }
}

// Una lectura ausente es válida; una cifra presente debe estar en el rango
// físico que admite el protocolo. || significa «o» en Java.
boolean datoEnRango(float valor, float minimo, float maximo) {
  return Float.isNaN(valor) || (valor >= minimo && valor <= maximo);
}

// Convierte un ID decimal recibido por serie o leído del CSV en índice de nodos.
// Los ID empiezan en 1; los índices Java empiezan en 0. Comprobar length
// impide salir del arreglo incluso si se agregan objetos en el futuro.
int indiceNodo(String texto) {
  if (!texto.matches("[0-9]+")) return -1;
  try {
    int id = Integer.parseInt(texto);
    return id >= 1 && id <= nodos.length ? id - 1 : -1;
  } catch (NumberFormatException error) {
    // Una cifra demasiado grande para int también es un ID inválido.
    return -1;
  }
}

// Float.NaN es el «dato faltante» de Java; no debe activar alarmas ni sumar frío.
// Convierte nan o un campo vacío en dato faltante. Rechaza el resto de errores.
float leerNumero(String texto) {
  if (texto.isEmpty() || texto.equalsIgnoreCase("nan") || texto.equalsIgnoreCase("-nan")) return Float.NaN;
  float valor = Float.parseFloat(texto);
  if (!numeroValido(valor)) throw new NumberFormatException();
  return valor;
}

// Actualiza el estado de la base y vuelve a sincronizar límites al reconectar.
void verBase(long ahora, boolean reinicio) {
  ultimaActividadBase = ahora;
  // Si ya se monitorea y no hubo BASE_LISTA, solo se renueva la marca de actividad.
  if (estado == MONITOREO && !reinicio) return;

  if (reinicio && estado == MONITOREO) {
    evento(0, "BASE_REINICIADA", puertoActivo);
    for (Nodo nodo : nodos) nodo.enLinea = false;
  } else {
    evento(0, baseVista ? "BASE_RECONEXION" : "BASE_CONECTADA", puertoActivo);
  }
  baseVista = true;
  estado = MONITOREO;
  // Tras conectar o reiniciar, se reenvían a la base los límites ya aceptados.
  enviarLimites(limiteFrio, limiteHumedad);
}

// Controla por separado los mensajes USB de la base y la llegada de mediciones.
void vigilarEnlaces(long ahora) {
  if (estado == DESCONEXION) return;
  // ESTADO_BASE llega cada 3 s; 15 s sin mensaje señalan pérdida de la base.
  if (ahora - ultimaActividadBase >= Nodo.VIGENCIA_MS) {
    if (estado == MONITOREO) {
      evento(0, "BASE_DESCONECTADA", "Sin mensajes de la base durante 15 s");
      estado = ESPERA;
      esperandoConfig = false;
      for (Nodo nodo : nodos) nodo.enLinea = false;
    }
    aviso = "Sin mensajes de la base en " + puertoActivo;
    return;
  }
  if (estado != MONITOREO) return;
  // Se abandonan los límites pendientes tras 4 s sin CONFIG_OK.
  if (esperandoConfig && ahora - momentoConfig >= PLAZO_CONFIG) {
    esperandoConfig = false;
    aviso = "La base no confirmó los límites. Podés volver a enviarlos.";
  }
  for (Nodo nodo : nodos) {
    // Cada nodo tiene 15 s desde su última medición aceptada. Processing no
    // recibe el resultado de cada turno LoRa: una falta de datos no prueba
    // que haya fallado la radio.
    if (nodo.enLinea && ahora - nodo.ultimaLectura >= Nodo.VIGENCIA_MS) {
      nodo.enLinea = false;
      evento(nodo.id, "SIN_MEDICIONES_RECIENTES",
             "Sin mediciones válidas durante 15 s");
    }
  }
}

// Envía los límites. La PC espera la confirmación antes de usarlos.
void enviarLimites(float temperatura, float humedad) {
  if (puerto == null || estado != MONITOREO) return;
  try {
    // write es de Processing. El salto de línea permite a la base cerrar el comando.
    puerto.write("CONFIG," + decimal(temperatura, 1) + "," + decimal(humedad, 1) + "\n");
    frioPendiente = temperatura;
    humedadPendiente = humedad;
    esperandoConfig = true;
    momentoConfig = relojMs();
    aviso = "Esperando confirmación de la base.";
  } catch (RuntimeException error) {
    cerrarPuerto("No se pudo comunicar con la base.");
  }
}

// Acepta la respuesta solo si corresponde a los valores solicitados.
void confirmarLimites(String[] campos) {
  if (!esperandoConfig || estado != MONITOREO) return;
  try {
    float temperatura = leerNumero(campos[1]);
    float humedad = leerNumero(campos[2]);
    // Solo se aplica una confirmación que coincide con la solicitud pendiente.
    if (temperatura != frioPendiente || humedad != humedadPendiente) return;
    esperandoConfig = false;
    if (temperatura != limiteFrio || humedad != limiteHumedad) {
      evento(0, "CAMBIO_UMBRAL", temperatura + " °C / " + humedad + " %");
    }
    if (temperatura != limiteFrio) {
      // El tramo térmico en curso cruza dos límites; cada nodo lo omitirá.
      for (Nodo nodo : nodos) nodo.cambioUmbral();
    }
    limiteFrio = temperatura;
    limiteHumedad = humedad;
    aviso = "Límites confirmados por la base.";
    for (Nodo nodo : nodos) {
      if (nodo.enLinea) actualizarAlarmas(nodo);
    }
  } catch (NumberFormatException error) {
    aviso = "La confirmación de la base no tenía valores válidos.";
  }
}

// Guarda la muestra del nodo correcto y registra solo cambios de estado.
void guardarPaquete(Nodo nodo, long ahora, String secuencia,
                   float tDht, float humedad, float tBmp, float presion, int rssi) {
  if (!nodo.enLinea) {
    evento(nodo.id, nodo.recibido ? "MEDICIONES_REANUDADAS" : "MEDICION_INICIAL",
           "Se recibió una medición válida");
  }
  // recibir integra primero el tramo anterior y luego reemplaza la lectura.
  nodo.recibir(ahora, tDht, humedad, tBmp, presion, rssi, limiteFrio);
  // La fecha viene de Java en la PC. str es de Processing. El último campo
  // guarda el frío acumulado total del nodo, no solo el aporte de este paquete.
  String[] fila = { ArchivosCsv.fechaHora(), str(nodo.id), secuencia, campoCsv(tDht),
    campoCsv(humedad), campoCsv(tBmp), campoCsv(presion), str(rssi), decimal(nodo.exposicion, 3) };
  try {
    archivos.guardarMedicion(fila);
  } catch (IOException error) {
    errorArchivos = "No se pudo guardar una medición: " + error.getMessage();
  }
  actualizarAlarmas(nodo);
}

// Compara temperatura BMP180 con el límite de frío y humedad DHT con el de
// humedad alta; registra los cambios de estado de esas alarmas en Processing.
// La temperatura DHT se muestra y se guarda, pero no entra en estas alarmas.
void actualizarAlarmas(Nodo nodo) {
  boolean sonar = false;
  if (numeroValido(nodo.temperaturaBmp)) {
    // Solo una temperatura BMP180 válida puede cambiar el estado de frío.
    // La alarma se libera con medio grado de margen para evitar oscilaciones.
    boolean frio = nodo.frio ? nodo.temperaturaBmp < limiteFrio + 0.5f
                            : nodo.temperaturaBmp <= limiteFrio;
    if (frio != nodo.frio) {
      nodo.frio = frio;
      evento(nodo.id, frio ? "HELADA_ACTIVA" : "HELADA_RECUPERADA",
             decimal(nodo.temperaturaBmp, 1) + " °C");
      // Solo una transición a alarma activa pide sonido; la recuperación no.
      sonar = frio;
    }
  }
  if (numeroValido(nodo.humedad)) {
    // Solo una humedad DHT válida puede cambiar el estado de humedad alta.
    boolean alta = nodo.humedad >= limiteHumedad;
    if (alta != nodo.humedadAlta) {
      nodo.humedadAlta = alta;
      evento(nodo.id, alta ? "HUMEDAD_ACTIVA" : "HUMEDAD_RECUPERADA",
             decimal(nodo.humedad, 1) + " %");
      // Si una de las dos alarmas acaba de activarse, se pide un único pitido.
      sonar = sonar || alta;
    }
  }
  if (sonar) iniciarPitido();
}

// Fija el punto decimal porque la coma separa campos del CSV y del puerto serie.
String decimal(double valor, int decimales) {
  // String.format y Locale son Java; ROOT fuerza punto decimal en cualquier PC.
  return String.format(Locale.ROOT, "%." + decimales + "f", valor);
}

// En los archivos, una celda vacía indica que el sensor no informó.
String campoCsv(float valor) {
  return numeroValido(valor) ? decimal(valor, 1) : "";
}

// Clip reproduce un WAV ya preparado sin construir muestras durante draw().
// El archivo vive en data/alarma.wav; Java Sound viene con Java/Processing.
Clip alarma;
boolean errorAudio;

// Abre una sola vez el sonido. try con recurso cierra el lector del WAV;
// el Clip queda abierto para que cada alarma pueda usarlo de nuevo.
void prepararAudio() {
  try (AudioInputStream sonido = AudioSystem.getAudioInputStream(new java.io.File(dataPath("alarma.wav")))) {
    alarma = AudioSystem.getClip();
    alarma.open(sonido);
  } catch (Exception error) {
    errorAudio = true;
    if (alarma != null) alarma.close();
    alarma = null;
  }
}

// start inicia la reproducción en el sistema de audio y vuelve enseguida:
// la lectura serie y el dibujo continúan sin esperar a que termine el pitido.
void iniciarPitido() {
  if (alarma == null || alarma.isRunning()) return;
  try {
    alarma.setFramePosition(0);
    alarma.start();
  } catch (RuntimeException error) {
    // Si se desconectó la salida de audio, se avisa sin detener el panel.
    errorAudio = true;
  }
}