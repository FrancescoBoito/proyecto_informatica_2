// El panel usa crema y marrón del logo. Verde oliva y terracota distinguen nodos.
int filaInicial = 0;
final int FONDO = 0xffF2E8D3, SUPERFICIE = 0xffFFF9ED;
final int TINTA = 0xff382A15, SUAVE = 0xff75664C, MARRON = 0xff493400;
final int COLOR_NODO_1 = 0xff526B40, COLOR_NODO_2 = 0xffA65332;
final int ALERTA = 0xffB53229;

// background, fill, rect, text y las variables width/height son de Processing;
// se llaman en cada draw() para pintar controles, nodos, gráficos y tabla.
void dibujarPanel() {
  background(FONDO);
  noStroke();
  fill(MARRON);
  rect(0, 0, width, 176);
  // El logo ya contiene plantas y nombre; 150 px dejan ambos legibles.
  if (logo != null) image(logo, 16, 11, 150, 150);
  fill(245, 232, 201);
  textSize(15);
  text("MONITOREO AMBIENTAL  /  DOS ESTACIONES", 190, 33);

  // ?: selecciona un rótulo sin acceder al arreglo cuando está vacío.
  String nombre = puertos.length == 0 ? "Sin puertos" : puertos[puertoElegido] + "  ›";
  boton(190, 49, 200, puerto == null ? nombre : puertoActivo);
  boton(398, 49, 104, "Actualizar");
  boton(510, 49, 116, puerto == null ? "Conectar" : "Desconectar");
  boton(648, 49, 158, "Abrir mediciones");
  boton(814, 49, 143, "Abrir eventos");
  boton(965, 49, 123, "Probar sonido");

  fill(245, 232, 201);
  textSize(14);
  text("Frío (°C)", 190, 122);
  boton(263, 101, 75, entradas[0] + (campoActivo == 0 ? "|" : ""));
  text("Humedad alta (%)", 360, 122);
  boton(500, 101, 75, entradas[1] + (campoActivo == 1 ? "|" : ""));
  boton(590, 101, 144, esperandoConfig ? "Confirmando…" : "Enviar límites");

  // El ?: anidado elige el estado de USB que verá el usuario.
  String enlace = estado == MONITOREO ? "Base conectada"
                      : estado == ESPERA ? "Esperando base" : "Base desconectada";
  fill(245, 232, 201);
  textSize(13);
  text("Aplicados: " + decimal(limiteFrio, 1) + " °C / " + decimal(limiteHumedad, 1) + " %", 760, 122);
  text(enlace + "  ·  " + aviso, 190, 156);

  // El diseño de dos tarjetas tiene posiciones y sensores fijos. Ampliar
  // nodos.length exige diseñar otra distribución antes de dibujar más nodos.
  dibujarNodo(nodos[0], 20, 190, "DHT22 + BMP180");
  dibujarNodo(nodos[1], 630, 190, "DHT11 + BMP180");
  // Las columnas 5, 4 y 6 del CSV son BMP °C, humedad DHT y presión BMP.
  dibujarGrafico(20, 385, 386, 290, "TEMPERATURA BMP", "°C", 5, limiteFrio, true);
  dibujarGrafico(427, 385, 386, 290, "HUMEDAD DHT", "%", 4, limiteHumedad, true);
  dibujarGrafico(834, 385, 386, 290, "PRESIÓN BMP", "hPa", 6, 0, false);
  dibujarHistorial();
  fill(ALERTA);
  textSize(13);
  text(errorArchivos.isEmpty() && errorAudio ? "No se pudo reproducir el sonido." : errorArchivos, 20, height - 7);
}

// Presenta el estado y los valores recientes de una estación.
void dibujarNodo(Nodo nodo, int x, int y, String sensores) {
  noStroke();
  fill(SUPERFICIE);
  rect(x, y, 590, 172, 10);
  fill(nodo.id == 1 ? COLOR_NODO_1 : COLOR_NODO_2);
  rect(x, y, 5, 172, 4);
  fill(TINTA);
  textSize(20);
  text("Nodo " + nodo.id + " · " + sensores, x + 18, y + 29);
  textSize(14);
  fill(SUAVE);
  String estadoNodo = "Esperando primera lectura";
  if (estado != MONITOREO) estadoNodo = "Sin conexión con la base";
  else if (nodo.enLinea) estadoNodo = "Medición reciente · RSSI " + nodo.rssi + " dBm";
  else if (nodo.recibido) estadoNodo = "Sin mediciones válidas recientes";
  text(estadoNodo, x + 18, y + 51);

  // Las cifras instantáneas solo se ven mientras llegan datos recientes.
  if (nodo.enLinea) {
    fill(nodo.id == 1 ? COLOR_NODO_1 : COLOR_NODO_2);
    textSize(26);
    text(valor(nodo.temperaturaBmp, "°C"), x + 18, y + 96);
    text(valor(nodo.humedad, "%"), x + 211, y + 96);
    text(valor(nodo.presion, "hPa"), x + 388, y + 96);
    fill(SUAVE);
    textSize(13);
    text("BMP °C", x + 18, y + 115);
    text("Humedad DHT", x + 211, y + 115);
    text("Presión BMP", x + 388, y + 115);
    text("DHT " + valor(nodo.temperaturaDht, "°C"), x + 18, y + 145);
  }
  fill(SUAVE);
  textSize(13);
  // Este total persiste en el objeto durante la sesión aunque se pierda el enlace.
  text("Frío acumulado: " + decimal(nodo.exposicion, 2) + " °C·min", x + 211, y + 145);
  boolean frio = nodo.enLinea && numeroValido(nodo.temperaturaBmp) && nodo.frio;
  boolean humedad = nodo.enLinea && numeroValido(nodo.humedad) && nodo.humedadAlta;
  if (frio || humedad) {
    // El ?: anidado elige un texto para ambas alarmas o solo la activa.
    String alarmas = frio && humedad ? "HELADA Y HUMEDAD" : frio ? "HELADA" : "HUMEDAD ALTA";
    noStroke();
    fill(251, 230, 222);
    rect(x + 386, y + 10, 188, 29, 5);
    fill(ALERTA);
    textSize(12);
    textAlign(RIGHT);
    text(alarmas, x + 565, y + 29);
    textAlign(LEFT);
  }
}

// Muestra la tabla de mediciones recientes, empezando por la más nueva.
void dibujarHistorial() {
  // Dos arreglos paralelos: la posición x[i] corresponde al título y campo i.
  int[] x = {30, 255, 350, 448, 570, 700, 821, 945, 1068};
  String[] titulos = {"Fecha y hora", "Nodo", "Sec.", "DHT °C", "Hum. %", "BMP °C", "hPa", "dBm", "°C·min"};
  fill(TINTA);
  textSize(19);
  text("ÚLTIMAS 20 MEDICIONES", 20, 697);
  fill(SUAVE);
  textSize(12);
  text("Desplazá con la rueda para ver más filas", 290, 697);
  textSize(13);
  fill(MARRON);
  for (int i = 0; i < titulos.length; i++) text(titulos[i], x[i], 726);
  int cantidad = archivos.cantidadReciente();
  // Math.min/max son de Java y acotan el desplazamiento a filas existentes.
  filaInicial = Math.min(filaInicial, Math.max(0, cantidad - 9));
  for (int fila = 0; fila < 9 && fila + filaInicial < cantidad; fila++) {
    int y = 732 + fila * 21;
    noStroke();
    fill(fila % 2 == 0 ? SUPERFICIE : color(231, 216, 189));
    rect(20, y, 1200, 21, 3);
    fill(TINTA);
    String[] datos = archivos.filaReciente(fila + filaInicial);
    for (int i = 0; i < datos.length; i++) text(datos[i].isEmpty() ? "—" : datos[i], x[i], y + 14);
  }
}

// Processing llama mouseWheel al mover la rueda; mouseY es la posición actual.
public void mouseWheel(processing.event.MouseEvent rueda) {
  if (mouseY >= 690 && mouseY < 930) {
    // constrain es de Processing y mantiene el índice dentro de la tabla.
    filaInicial = constrain(filaInicial + rueda.getCount(), 0,
                           Math.max(0, archivos.cantidadReciente() - 9));
  }
}

// Envía el valor de ambos campos cuando tienen un número dentro del rango.
void aplicarLimites() {
  if (estado != MONITOREO) {
    aviso = "Conectá la base para enviar los límites.";
    return;
  }
  if (esperandoConfig) return;
  try {
    // Float.parseFloat y replace son Java; aceptan coma o punto decimal.
    float frio = Float.parseFloat(entradas[0].replace(',', '.'));
    float humedad = Float.parseFloat(entradas[1].replace(',', '.'));
    if (!numeroValido(frio) || frio < -40 || frio > 85 ||
        !numeroValido(humedad) || humedad < 0 || humedad > 100) {
      throw new NumberFormatException();
    }
    // round es de Processing; se envía una cifra decimal como espera CONFIG_OK.
    frio = round(frio * 10) / 10.0f;
    humedad = round(humedad * 10) / 10.0f;
    entradas[0] = decimal(frio, 1);
    entradas[1] = decimal(humedad, 1);
    campoActivo = -1;
    enviarLimites(frio, humedad);
  } catch (NumberFormatException error) {
    aviso = "Ingresá frío entre −40 y 85 °C y humedad entre 0 y 100 %.";
  }
}

// Abre un CSV con la aplicación asociada en la PC.
void abrirCsv(Path ruta) {
  try {
    // Desktop es Java y pide al sistema operativo abrir el CSV.
    Desktop.getDesktop().open(ruta.toFile());
  } catch (IOException | RuntimeException error) {
    aviso = "Archivo: " + ruta.toAbsolutePath();
  }
}

// Processing llama mousePressed en cada clic; las coordenadas eligen la acción.
public void mousePressed() {
  if (sobre(190, 49, 200) && puerto == null && puertos.length > 0) {
    puertoElegido = (puertoElegido + 1) % puertos.length;
  } else if (sobre(398, 49, 104)) {
    listarPuertos();
  } else if (sobre(510, 49, 116)) {
    if (puerto == null) conectar();
    else cerrarPuerto("Puerto cerrado");
  } else if (sobre(648, 49, 158)) {
    abrirCsv(archivos.mediciones);
  } else if (sobre(814, 49, 143)) {
    abrirCsv(archivos.eventos);
  } else if (sobre(965, 49, 123)) {
    iniciarPitido();
  } else if (sobre(263, 101, 75)) {
    campoActivo = 0;
    entradas[0] = "";
  } else if (sobre(500, 101, 75)) {
    campoActivo = 1;
    entradas[1] = "";
  } else if (sobre(590, 101, 144)) {
    aplicarLimites();
  }
}

// Processing llama keyPressed al teclear; key, ENTER y ESC son datos del sketch.
// Los campos aceptan enteros o decimales con punto o coma.
public void keyPressed() {
  if (campoActivo < 0) return;
  String texto = entradas[campoActivo];
  if (key == ENTER || key == RETURN) {
    aplicarLimites();
  } else if (key == ESC) {
    // Poner key a 0 impide que Processing cierre la ventana con ESC.
    key = 0;
    entradas[campoActivo] = decimal(campoActivo == 0 ? limiteFrio : limiteHumedad, 1);
    campoActivo = -1;
  } else if (key == BACKSPACE && texto.length() > 0) {
    entradas[campoActivo] = texto.substring(0, texto.length() - 1);
  // La condición limita longitud y caracteres; la validación numérica viene al enviar.
  } else if (texto.length() < 7 && (key >= '0' && key <= '9' || key == '.' || key == ',' || key == '-')) {
    entradas[campoActivo] += key;
  }
}

// Comprueba si el mouse está dentro de un botón de 32 píxeles de alto.
boolean sobre(int x, int y, int ancho) {
  return mouseX >= x && mouseX < x + ancho && mouseY >= y && mouseY < y + 32;
}

// Dibuja un botón y cambia su color al pasar por encima.
void boton(int x, int y, int ancho, String titulo) {
  stroke(159, 132, 78);
  strokeWeight(1);
  fill(sobre(x, y, ancho) ? color(120, 86, 24) : color(101, 72, 16));
  rect(x, y, ancho, 32, 6);
  noStroke();
  fill(255, 249, 237);
  textSize(14);
  text(titulo, x + 8, y + 21);
}

// Muestra la cifra con unidad o un guion si falta la lectura.
String valor(float dato, String unidad) {
  return numeroValido(dato) ? decimal(dato, 1) + " " + unidad : "—";
}

// Gráficos: usan el historial que ArchivosCsv ya mantiene para la tabla.
// Gráficos hechos con funciones de dibujo de Processing; leen el buffer que
// ArchivosCsv cargó del CSV y que actualiza con cada medición nueva.
void dibujarGrafico(int x, int y, int ancho, int alto, String titulo,
                    String unidad, int columna, float umbral, boolean mostrarUmbral) {
  noStroke();
  fill(SUPERFICIE);
  rect(x, y, ancho, alto, 12);
  fill(TINTA);
  textSize(16);
  text(titulo, x + 16, y + 26);
  fill(SUAVE);
  textSize(11);
  textAlign(RIGHT);
  text(unidad, x + ancho - 16, y + 25);
  textAlign(LEFT);

  fill(COLOR_NODO_1);
  ellipse(x + 20, y + 49, 8, 8);
  fill(SUAVE);
  textSize(11);
  text("Nodo 1", x + 30, y + 53);
  fill(COLOR_NODO_2);
  ellipse(x + 104, y + 49, 8, 8);
  fill(SUAVE);
  text("Nodo 2", x + 114, y + 53);
  if (mostrarUmbral) {
    stroke(ALERTA);
    strokeWeight(2);
    line(x + 207, y + 49, x + 222, y + 49);
    noStroke();
    fill(SUAVE);
    text("Umbral", x + 228, y + 53);
  }

  int cantidad = archivos.cantidadGrafico();
  // Arreglos temporales: una posición por fila del historial recuperado.
  int[] ids = new int[cantidad];
  float[] valores = new float[cantidad];
  // Los infinitos iniciales permiten hallar los extremos reales en el bucle.
  float minimo = Float.POSITIVE_INFINITY, maximo = Float.NEGATIVE_INFINITY;
  for (int i = 0; i < cantidad; i++) {
    String[] fila = archivos.filaGrafico(i);
    // El CSV usa ID 1..N; indiceNodo valida y devuelve -1 si no corresponde.
    // Sumamos 1 para conservar 0 como marca de fila ajena al gráfico.
    ids[i] = indiceNodo(fila[1]) + 1;
    valores[i] = leerDatoGrafico(fila[columna]);
    if (ids[i] != 0 && Float.isFinite(valores[i])) {
      minimo = min(minimo, valores[i]);
      maximo = max(maximo, valores[i]);
    }
  }

  // Humedad siempre usa escala 0–100; temperatura y presión se ajustan a datos.
  if (columna == 4) {
    minimo = 0;
    maximo = 100;
  } else if (!Float.isFinite(minimo)) {
    minimo = columna == 5 ? -5 : 900;
    maximo = columna == 5 ? 35 : 1050;
  } else {
    if (mostrarUmbral) {
      minimo = min(minimo, umbral);
      maximo = max(maximo, umbral);
    }
    // max y min son de Processing: el margen evita que la curva toque los bordes.
    float margen = max(columna == 5 ? 2 : 1.5f, (maximo - minimo) * 0.18f);
    minimo -= margen;
    maximo += margen;
  }

  float izq = x + 54, der = x + ancho - 17;
  float arriba = y + 76, abajo = y + alto - 36;
  for (int k = 0; k <= 3; k++) {
    // lerp interpola entre dos posiciones; map transforma un dato a píxeles.
    float py = lerp(abajo, arriba, k / 3.0f);
    stroke(124, 101, 65, 70);
    strokeWeight(1);
    line(izq, py, der, py);
    noStroke();
    fill(SUAVE);
    textSize(10);
    text(decimal(lerp(minimo, maximo, k / 3.0f), columna == 6 ? 0 : 1),
         x + 7, py + 3);
  }
  if (mostrarUmbral && umbral >= minimo && umbral <= maximo) {
    float py = map(umbral, minimo, maximo, abajo, arriba);
    stroke(ALERTA);
    strokeWeight(1.5f);
    for (float px = izq; px < der; px += 10) {
      line(px, py, min(px + 5, der), py);
    }
  }

  // Se dibuja una serie por nodo usando todas las posiciones del historial.
  // La leyenda y los dos tonos son parte de la presentación fija de dos nodos;
  // sumar otro exige asignarle color y espacio propios en este gráfico.
  for (int id = 1; id <= 2; id++) {
    int tono = id == 1 ? COLOR_NODO_1 : COLOR_NODO_2;
    boolean anterior = false;
    float pxAnterior = 0, pyAnterior = 0;
    for (int i = 0; i < cantidad; i++) {
      if (ids[i] != id) continue;
      // Un campo vacío del CSV se convirtió en NaN y corta la línea de ese nodo.
      if (!Float.isFinite(valores[i])) {
        anterior = false;
        continue;
      }
      // El eje horizontal representa orden de muestras, no tiempo exacto.
      float px = cantidad == 1 ? der : lerp(izq, der, i / (float)(cantidad - 1));
      float py = map(valores[i], minimo, maximo, abajo, arriba);
      if (anterior) {
        noStroke();
        fill(tono, 12);
        quad(pxAnterior, pyAnterior, px, py, px, abajo, pxAnterior, abajo);
        stroke(tono, 37);
        strokeWeight(10);
        line(pxAnterior, pyAnterior, px, py);
        stroke(tono);
        strokeWeight(2.4f);
        line(pxAnterior, pyAnterior, px, py);
      }
      pxAnterior = px;
      pyAnterior = py;
      anterior = true;
    }
    if (anterior) {
      noStroke();
      fill(tono, 48);
      ellipse(pxAnterior, pyAnterior, 17, 17);
      fill(tono);
      ellipse(pxAnterior, pyAnterior, 7, 7);
    }
  }

  noStroke();
  fill(SUAVE);
  textSize(10);
  if (cantidad == 0) {
    textSize(13);
    text("Esperando mediciones…", izq + 48, y + 166);
  } else {
    String primera = archivos.filaGrafico(0)[0];
    String ultima = archivos.filaGrafico(cantidad - 1)[0];
    text(primera.length() >= 16 ? primera.substring(11, 16) : "Inicio", izq, y + alto - 12);
    textAlign(RIGHT);
    text(ultima.length() >= 16 ? ultima.substring(11, 16) : "Ahora", der, y + alto - 12);
    textAlign(LEFT);
  }
}

// Convierte una celda CSV a float; un vacío o texto inválido deja un hueco.
float leerDatoGrafico(String texto) {
  try {
    return texto.isEmpty() ? Float.NaN : Float.parseFloat(texto);
  } catch (NumberFormatException error) {
    return Float.NaN;
  }
}
