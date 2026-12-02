// Processing permite usar clases Java dentro del sketch.

// BufferedReader permite leer el archivo línea por línea.
import java.io.BufferedReader;

// IOException representa un error al leer o escribir archivos.
import java.io.IOException;

// Define cómo se convierten caracteres a bytes y viceversa.
import java.nio.charset.StandardCharsets;

// Files contiene operaciones para crear carpetas, leer y escribir archivos.
import java.nio.file.Files;

// Path representa la ubicación de un archivo o carpeta.
import java.nio.file.Path;

// Indica opciones al escribir: crear el archivo o agregar contenido al final.
import java.nio.file.StandardOpenOption;

// Obtiene la fecha y hora de la computadora.
import java.time.LocalDateTime;

// Convierte la fecha y hora a un texto con el formato elegido.
import java.time.format.DateTimeFormatter;


// Esta clase se ocupa de los dos CSV y del historial reciente en memoria.
// final indica que no se puede crear otra clase que herede de ArchivosCsv.
final class ArchivosCsv {

    // Rutas de los dos archivos. Se asignan en el constructor.
    // final significa que después no se puede asignar otra ruta a estas variables.
    final Path mediciones;
    final Path eventos;

    // Buffer en memoria: tiene 120 lugares para filas.
    // Cada fila es un String[] con los campos de una medición.
    // Por ejemplo, recientes[0] puede contener fecha, nodo, temperatura, etc.
    // El mismo buffer sirve para la tabla y para los gráficos.
    final String[][] recientes = new String[120][];

    // Índice del lugar donde se guardará la PRÓXIMA medición.
    private int siguiente;

    // Cantidad de mediciones presentes en el buffer: entre 0 y 120.
    private int cantidad;

    // Primera línea que debe tener mediciones.csv.
    // Los nombres indican el orden de las nueve columnas.
    private static final String CABECERA_MEDICIONES =
        "fecha_hora,nodo,secuencia,temp_dht_c,humedad_pct,temp_bmp_c,presion_hpa,rssi_dbm,frio_c_min";

    // Primera línea que debe tener eventos.csv.
    private static final String CABECERA_EVENTOS =
        "fecha_hora,nodo,tipo,detalle";


    // Constructor: recibe la carpeta donde deben estar los archivos.
    // resolve agrega el nombre del archivo a esa ruta.
    // Si carpeta representa "datos", mediciones representará
    // "datos/mediciones.csv".
    ArchivosCsv(Path carpeta) {
        mediciones = carpeta.resolve("mediciones.csv");
        eventos = carpeta.resolve("eventos.csv");
    }


    // Se llama al iniciar la aplicación.
    // Prepara los CSV y recupera las últimas mediciones para la interfaz.
    //
    // throws IOException significa: si ocurre un error de archivos,
    // esta función se lo comunica al código que la llamó.
    void iniciar() throws IOException {

        // Crea la carpeta contenedora si todavía no existe.
        // getParent() obtiene la carpeta de mediciones.csv.
        Files.createDirectories(mediciones.getParent());

        // Si alguno de los CSV no existe o está vacío, escribe su encabezado.
        preparar(mediciones, CABECERA_MEDICIONES);
        preparar(eventos, CABECERA_EVENTOS);

        // Se comienza a reconstruir el buffer desde cero.
        cantidad = 0;
        siguiente = 0;

        // Abre mediciones.csv para leerlo como texto UTF-8.
        // El "try con recursos" cierra el lector automáticamente al salir.
        try (BufferedReader lector =
                 Files.newBufferedReader(mediciones, StandardCharsets.UTF_8)) {

            // Descarta la primera línea porque contiene los nombres
            // de las columnas, no una medición.
            lector.readLine();

            // Aquí se irá guardando temporalmente cada línea leída.
            String linea;

            // readLine() entrega una línea por vez.
            // Cuando llega al final del archivo devuelve null
            // y el while termina.
            while ((linea = lector.readLine()) != null) {

                // Divide la línea por las comas para obtener sus campos.
                // El -1 conserva también los campos vacíos del final.
                String[] campos = linea.split(",", -1);

                // Una medición debe tener las nueve columnas esperadas.
                // Las líneas con otra cantidad de campos se ignoran.
                if (campos.length == 9) {
                    agregarReciente(campos);
                }
            }
        }

        // Aunque se hayan leído miles de líneas, el buffer conserva
        // solamente las últimas 120. eventos.csv no se carga en memoria aquí.
    }


    // Escribe el encabezado si el archivo no existe o tiene tamaño cero.
    // Si ya contiene datos, no agrega otro encabezado.
    private static void preparar(Path ruta, String encabezado)
        throws IOException {

        // || significa "o": basta con que se cumpla una condición.
        if (!Files.exists(ruta) || Files.size(ruta) == 0) {
            anexar(ruta, encabezado);
        }
    }


    // Recibe los campos de una medición ya separados en un String[].
    // Primero actualiza la memoria; después intenta guardarla en el CSV.
    void guardarMedicion(String[] campos) throws IOException {

        // La medición queda disponible para la tabla y los gráficos.
        agregarReciente(campos);

        // Asegura que el archivo tenga encabezado.
        preparar(mediciones, CABECERA_MEDICIONES);

        // Une los campos con comas y agrega la línea al final del archivo.
        anexar(mediciones, String.join(",", campos));

        // Si falla la escritura, se informa mediante IOException.
        // Como agregarReciente ocurrió antes, la medición puede seguir
        // apareciendo en pantalla aunque no se haya guardado en disco.
    }


    // Registra un acontecimiento en eventos.csv.
    // Por ejemplo, un cambio de estado o una alarma.
    void guardarEvento(int nodo, String tipo, String detalle)
        throws IOException {

        preparar(eventos, CABECERA_EVENTOS);

        // Si nodo vale 0, deja vacía la columna "nodo".
        // En otro caso convierte el número de nodo a texto.
        String id = nodo == 0 ? "" : Integer.toString(nodo);

        // Un campo CSV puede ir entre comillas.
        // Si detalle ya contiene comillas, se duplican para que el CSV
        // siga siendo válido. Los saltos de línea se cambian por espacios
        // para mantener todo el evento en una sola línea.
        String texto = "\""
            + detalle.replace("\"", "\"\"")
                     .replace('\n', ' ')
                     .replace('\r', ' ')
            + "\"";

        // Forma la fila completa y la agrega a eventos.csv.
        anexar(eventos, fechaHora() + "," + id + "," + tipo + "," + texto);
    }


    // Añade una línea de texto al final del archivo indicado.
    // Este método se reutiliza para encabezados, mediciones y eventos.
    private static void anexar(Path ruta, String linea)
        throws IOException {

        // Se agrega "\n" para que la siguiente escritura empiece
        // en una línea nueva.
        // getBytes convierte el texto en bytes usando UTF-8.
        Files.write(
            ruta,
            (linea + "\n").getBytes(StandardCharsets.UTF_8),

            // CREATE: crea el archivo si todavía no existe.
            StandardOpenOption.CREATE,

            // APPEND: agrega el contenido al final en vez de reemplazarlo.
            StandardOpenOption.APPEND
        );
    }


    // Inserta una medición en el buffer circular de 120 posiciones.
    private void agregarReciente(String[] campos) {

        // Similar a una cola FIFO: la medición más nueva reemplaza a la más vieja cuando el buffer se llena.

        // Guarda la nueva fila en el lugar señalado por "siguiente".
        // Si el buffer ya está lleno, reemplaza la fila más vieja.
        recientes[siguiente] = campos;

        // Avanza al próximo lugar.
        // El resto (%) hace que, después del índice 119, vuelva a 0:
        // (119 + 1) % 120 == 0.
        siguiente = (siguiente + 1) % recientes.length;

        // Mientras todavía haya espacio sin usar, aumenta la cantidad.
        // Cuando llega a 120, ya no crece: solo se reemplazan filas viejas.
        if (cantidad < recientes.length) {
            cantidad++;
        }
    }


    // Indica cuántas filas puede mostrar la tabla.
    // Aunque haya 120 guardadas, la tabla muestra como máximo 20.
    int cantidadReciente() {
        return Math.min(cantidad, 20);
    }


    // Devuelve una fila para la tabla.
    // posicion 0: la medición más nueva.
    // posicion 1: la anterior, y así sucesivamente.
    String[] filaReciente(int posicion) {

        // "siguiente" señala el lugar de la próxima escritura.
        // Por eso, siguiente - 1 es el lugar de la última medición.
        // Se suma recientes.length antes de restar para evitar
        // un índice negativo cuando siguiente vale 0.
        return recientes[
            (siguiente + recientes.length - 1 - posicion)
            % recientes.length
        ];
    }


    // Indica cuántas mediciones hay disponibles para el gráfico.
    // A diferencia de la tabla, puede usar hasta 120.
    int cantidadGrafico() {
        return cantidad;
    }


    // Devuelve una fila para el gráfico en orden temporal.
    // posicion 0: la medición más antigua que queda en el buffer.
    // La última posición: la medición más nueva.
    String[] filaGrafico(int posicion) {

        // Se calcula dónde está la más antigua conservada:
        // siguiente - cantidad.
        // Luego se avanza "posicion" lugares hasta la fila deseada.
        // El módulo mantiene el índice dentro del arreglo circular.
        return recientes[
            (siguiente + recientes.length - cantidad + posicion)
            % recientes.length
        ];
    }


    // Obtiene la fecha y hora actual de la computadora y la devuelve
    // como texto, por ejemplo: "2026-12-02 11:30:00".
    // Se usa el reloj de la PC porque la base no tiene un reloj calendario.
    static String fechaHora() {
        return LocalDateTime.now().format(
            DateTimeFormatter.ofPattern("uuuu-MM-dd HH:mm:ss")
        );
    }
}