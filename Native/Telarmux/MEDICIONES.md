# Telarmux 1.0.12 · Coste de la colaboración

Pruebas locales del 24 de diciembre de 2026 en el mismo Mac. Comparación de los ejecutables de distribución usando directorios temporales y datos sintéticos. Cada columna muestra la mediana de cinco ejecuciones por versión. El orden se alternó entre versiones. Se conservaron las cinco muestras, incluida una de 1.0.12 con un p95 de 9,821 ms y 80,38 MiB tras la carga. La carga del Mac varió durante las pruebas.

## Treinta procesos MCP

| Métrica | 1.0.11 | 1.0.12 | Reducción |
| --- | ---: | ---: | ---: |
| Tokens de la consulta MCP | 369 | 145 | 60,7 % |
| Memoria física tras la carga (MiB) | 76,35 | 68,12 | 10,8 % |
| Tamaño de SQLite (bytes) | 528384 | 487424 | 7,8 % |
| CPU de 1.200 encargos (ms) | 1904,19 | 1661,63 | 12,7 % |
| CPU de 300 búsquedas (ms) | 121,02 | 59,6 | 50,8 % |
| CPU de 30 agentes en espera (% de un núcleo) | 10,191 | 1,386 | 86,4 % |
| CPU de los otros 28 agentes (ms) | 108,33 | 20,88 | 80,7 % |
| Tiempo por encargo, mediana (ms) | 1,925 | 1,719 | 10,7 % |
| Tiempo por encargo, p95 (ms) | 2,326 | 2,016 | 13,3 % |
| Intercambio con espera y reintento (ms) | 136,67 | 8,1 | 94,1 % |

**Qué se contó.** Cada proceso representó a una terminal registrada. Se enviaron 40 encargos por proceso a la siguiente terminal y se verificaron los mensajes y las respuestas completas. Tras los 1.200 encargos y 300 búsquedas se midieron el archivo SQLite y la suma de memoria física de los procesos con `proc_pid_rusage`. Las mediciones excluyen la interfaz gráfica, los CLI, los modelos y el proceso que dirige la prueba. Los tiempos por encargo corresponden a cuatro operaciones locales consecutivas. El intercambio con espera se midió aparte e incluye un reintento con la misma clave.

**Tokens.** Se usó `o200k_base` sobre cuatro fragmentos JSON compactos vistos por el solicitante. Se sumaron los argumentos de búsqueda, el directorio devuelto, los argumentos del encargo y la respuesta. En este escenario todos ofrecían el mismo tema y solo un agente esperaba una consulta. La versión anterior devolvía cinco fichas, la nueva devolvió una con su identidad, estado, temas e instrucciones. El catálogo de herramientas se mantuvo en 347 tokens por separado. El ahorro depende del número de candidatos. La consulta sin tema y la opción `limit` permiten pedir alternativas.

**Con dos agentes.** En una prueba de 80 encargos, la consulta usó 144 tokens en ambas versiones. La memoria de los dos procesos tras la carga pasó de 4,28 a 4,44 MiB. La base pasó de 92 a 96 KiB y la CPU en espera de 0,92 a 0,09 % de un núcleo. Un índice adicional tiene un coste fijo. En una base existente SQLite puede reutilizar las páginas libres sin reducir el tamaño del archivo. La instalación de la aplicación ocupó 16.880 KiB en ambas versiones.

**Turno de Codex.** Codex CLI 0.172.0 con proveedor local simulado, una ejecución por versión. La suma de entrada, instrucciones y herramientas pasó de 5.742 a 5.715 tokens. El último mensaje, ya incluido, pasó de 92 a 84. El entorno introduce variación, por ejemplo las rutas temporales. Los conteos no permiten inferir el ahorro de facturación. Se verificó el contenido con respuestas deterministas, sin evaluar la calidad de un modelo comercial.

**Espera.** Cada proceso llamó a `receive` con cuatro segundos de espera. Se midieron 2,5 segundos, donde 100 % representa un núcleo. La prueba mixta usó dos procesos activos con 60 encargos, mientras otros 28 esperaban. macOS avisa al receptor tras confirmar el encargo y al emisor tras confirmar la respuesta. El aviso no transporta mensajes. SQLite vuelve a comprobar permisos y estado. Un cambio sin aviso se revisa al cabo de aproximadamente un segundo. El adaptador interactivo de Codex conserva sus comprobaciones de inactividad, borrador y aislamiento.

**Reproducción.** Ejecuta los comandos de la guía con el binario de cada versión. Añade `--tokens` a `tests/collaboration.py` con `tiktoken` instalado en el entorno de prueba. Usa `--mixed` para la prueba de 28 agentes a la espera y `--agents 2 --tokens` para la prueba pequeña. La dependencia de conteo queda fuera de la aplicación.

---

# Telarmux 1.0.1 · Pruebas locales del 24 de diciembre de 2026

Mac Apple Silicon con 16 GB y macOS 26.6.2. Paquete local de 16.624 KiB en disco, unos 16,2 MiB. La versión 1.0.0 ocupaba 15.900 KiB. El incremento fue de 724 KiB. El arranque de prueba tardó 336 ms desde la creación del proceso hasta que tmux confirmó el cliente conectado. El primer fotograma visible no se cronometró.

## Terminales y procesos

Se usaron un único renderizador Ghostty, un servidor y un cliente tmux, un shell zsh limpio por terminal y, en la segunda fase, un proceso MCP inicializado por terminal. Las sesiones tenían una pestaña visible. El panel de agentes estaba cerrado. Se usó una compilación optimizada con instrumentación de prueba y un directorio temporal. Las cifras son de una ejecución y varían con la carga.

| Terminales | App sola | Con tmux y shells | Con tmux, shells y MCP | RSS total con MCP | CPU en reposo sin / con MCP |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 67,50 MiB | 74,36 MiB | 75,64 MiB | 133,05 MiB | 0,979 % / 0,108 % |
| 10 | 69,24 MiB | 93,80 MiB | 106,76 MiB | 189,20 MiB | 0,015 % / 0,031 % |
| 30 | 75,38 MiB | 140,61 MiB | 179,27 MiB | 316,55 MiB | 0,147 % / 0,083 % |

Memoria física según phys_footprint por proceso y suma por grupo mediante proc_pid_rusage. Las columnas de memoria corresponden a la segunda fase. La suma de RSS incluye páginas compartidas que se pueden contar varias veces. CPU de usuario y sistema durante tres segundos, donde 100 % corresponde a un núcleo. Son muestras de reposo cortas. Las diferencias pequeñas entre columnas no prueban un efecto de MCP sobre la CPU.

En el desarrollo de 1.0.0, el renderizador inicial mantuvo el refresco activo y consumió del 1,19 % al 1,56 % en esas pruebas. Ahora se suspende al quedar estático y se reactiva con salida del terminal, foco, cambios de tamaño o interacción. El servidor tmux mantiene vivas las sesiones ocultas. El espacio de preferencias de cada usuario y los agentes que ejecuta pueden añadir consumo.

| Terminales | Búsqueda mediana / p95 | Teclado a eco mediana / máximo |
| ---: | ---: | ---: |
| 1 | 6,34 / 12,22 ms | 4,18 / 4,60 ms |
| 10 | 8,44 / 13,26 ms | 4,31 / 4,62 ms |
| 30 | 12,81 / 13,55 ms | 4,85 / 5,27 ms |

Veinte búsquedas por escenario con historiales breves, sin los 80 ms de espera del buscador mientras se escribe. Doce comandos por escenario desde eventos del teclado de AppKit hasta observar la salida con tmux. La medición de eco incluye el coste de inspeccionar el panel. Al añadir 5.200 líneas a una de las 30 terminales, la consulta tardó 20,89 ms en la última ejecución y 43,03 ms en otra muestra. La selección retrocedió 4.058 filas y quedó en la línea buscada. No se garantiza un tope de 50 ms para cualquier historial.

## Agentes, fichas de memoria y tokens

Se comprobó Codex CLI 0.172.0 con un proveedor sintético en la interfaz de red local. El grupo de cuatro procesos estables de ese agente, incluido su adaptador, sumó 48,92 MiB físicos y 172,28 MiB RSS con 0,846 % de un núcleo durante 4,5 segundos de espera. Tras el intercambio ocupaba 52,80 MiB físicos. Una medición durante el arranque incluyó otros cuatro procesos transitorios y alcanzó 15,33 % de CPU. El intervalo del primer encargo con el grupo estable consumió 113,19 ms de CPU. Estas cifras son independientes de la tabla anterior y excluyen al proveedor. El primer turno tardó 2,13 s, con 1,3 s de espera deliberada por un borrador.

| Componente medido con o200k_base | Tokens |
| --- | ---: |
| Argumentos de un pedido breve / resultado de ejemplo | 31 / 15 |
| Catálogo de tres herramientas MCP, una vez serializado | 347 |
| Respuesta de memoria con un resultado puntual | 49 |
| Misma consulta amplia, límite 1 / límite 3 | 53 / 155 |
| Herramientas enviadas por Codex, antes / después | 4.056 / 985 |
| Entrada e instrucciones del turno de prueba optimizado | 4.758 |
| Último mensaje dentro de esa entrada | 90 |

El ahorro del 75,7 % corresponde a las herramientas del modo de consulta restringido de Codex. En la prueba inicial de 1.0.0 entrada e instrucciones sumaban 4.754 tokens. Incluidas las herramientas, la suma aproximada de ambos campos bajó de 8.810 a 5.743 tokens, un 34,8 %. Son conteos de campos JSON de prueba, ajenos a la facturación real. El historial, el proveedor, sus instrucciones, el caché y el razonamiento cambian el consumo. La generación automática de títulos puede añadir peticiones independientes.

Con 10.000 notas sintéticas y 500 consultas, el archivo SQLite ocupó 2.203.648 bytes. El servicio de memoria por separado usó 2,80 MiB físicos y consumió 40,35 ms de CPU acumulados durante las consultas. Mediana y p95 de MCP de 0,090 y 0,107 ms. La mediana de SQL directo fue de 0,0216 ms en FTS5 y 0,844 ms en recorrido completo.

## Cobertura y límites

- Pasaron las siete pruebas del servicio de memoria, Clippy, el protocolo MCP bidireccional, los permisos por capacidad, los duplicados, la cancelación, la pausa, la revocación, la prohibición de delegar en cadena durante el encargo y la exclusión de un tercer panel.
- Codex devolvió el resultado en el hilo original sin cambiar el foco ni consumir el borrador. Un servidor MCP ajeno de prueba quedó desactivado. El resultado provino de un proveedor determinista local. La calidad de respuesta de un modelo comercial no se evaluó.
- En la versión 1.0.0, OpenCode 2.3.2 confirmó la conexión MCP y tres herramientas en un entorno aislado. Su inicio autónomo de turnos no se certificó. Tampoco se probó Claude Code ni se tomó el control de una sesión personal de cmux.
- Pasaron teclado, selección de resultados, grupos plegados, preparación de 30 terminales, intercambio y ajuste de paneles, persistencia y recuperación de la sesión. La prueba visual incluyó el buscador, el panel MCP, las pestañas, las divisiones y los ajustes.
- La interfaz incluye 62 textos en nueve idiomas. La validación de los catálogos del fork pasó. La verificación general aún informa diez fechas de revisión vencidas en las banderas del fork original. No se alteraron.
- La firma es local y el producto no se publicó. No se ejecutó ni sustituyó la instalación principal de cmux para comparar rendimiento.
