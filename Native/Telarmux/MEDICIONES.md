# Telarmux 1.0 · Pruebas locales del 24 de diciembre de 2026

Mac Apple Silicon con 16 GB y macOS 26.6.2. Paquete local de 15.900 KiB en disco, unos 15,5 MiB. El arranque de prueba tardó 428 ms desde la creación del proceso hasta que tmux confirmó el cliente conectado. El primer fotograma visible no se cronometró.

## Terminales y procesos

Se usaron un único renderizador Ghostty, un servidor y un cliente tmux, un shell zsh limpio por terminal y, en la segunda fase, un proceso MCP inicializado por terminal. Las sesiones tenían una pestaña visible. El panel de agentes estaba cerrado. Se usó una compilación optimizada con instrumentación de prueba y un directorio temporal. Las cifras son de una ejecución y varían con la carga.

| Terminales | App sola | Con tmux y shells | Con tmux, shells y MCP | RSS total con MCP | CPU en reposo sin / con MCP |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 66,86 MiB | 73,36 MiB | 74,81 MiB | 131,50 MiB | 0,241 % / 0,078 % |
| 10 | 69,39 MiB | 94,38 MiB | 108,60 MiB | 183,84 MiB | 0,036 % / 0,032 % |
| 30 | 75,05 MiB | 140,28 MiB | 183,57 MiB | 299,58 MiB | 0,021 % / 0,022 % |

Memoria física según phys_footprint por proceso y suma por grupo mediante proc_pid_rusage. La suma de RSS incluye páginas compartidas que se pueden contar varias veces. CPU de usuario y sistema durante tres segundos, donde 100 % corresponde a un núcleo. Son muestras de reposo cortas. Las diferencias pequeñas entre columnas no prueban un efecto de MCP sobre la CPU.

El renderizador inicial mantuvo el refresco activo y consumió del 1,19 % al 1,56 % en esas pruebas. Ahora se suspende al quedar estático y se reactiva con salida del terminal, foco, cambios de tamaño o interacción. El servidor tmux mantiene vivas las sesiones ocultas. El espacio de preferencias de cada usuario y los agentes que ejecuta pueden añadir consumo.

| Terminales | Búsqueda mediana / p95 | Teclado a eco mediana / máximo |
| ---: | ---: | ---: |
| 1 | 8,10 / 14,32 ms | 5,37 / 5,89 ms |
| 10 | 9,44 / 9,98 ms | 5,60 / 6,19 ms |
| 30 | 15,26 / 16,02 ms | 5,75 / 6,05 ms |

Veinte búsquedas por escenario con historiales breves, sin los 80 ms de espera del buscador mientras se escribe. Doce comandos por escenario desde eventos del teclado de AppKit hasta observar la salida con tmux. La medición de eco incluye el coste de inspeccionar el panel. Al añadir 5.200 líneas a una de las 30 terminales, la consulta tardó 50,07 ms en la última ejecución. En otras dos dio 44,52 y 51,24 ms. La selección retrocedió 4.058 filas y quedó en la línea buscada. No se garantiza un tope de 50 ms para cualquier historial.

## Agentes, fichas de memoria y tokens

Se comprobó Codex CLI 0.172.0 con un proveedor sintético en la interfaz de red local. El grupo de cuatro procesos estables de ese agente, incluido su adaptador, sumó 50,88 MiB físicos y 172,88 MiB RSS con 0,666 % de un núcleo durante 4,5 segundos de espera. Tras el intercambio ocupaba 54,35 MiB físicos. El intervalo consumió 89,51 ms de CPU. Estas cifras son independientes de la tabla anterior y excluyen al proveedor. La prueba completa tardó 2,25 s, con 1,3 s de espera deliberada por un borrador.

| Componente medido con o200k_base | Tokens |
| --- | ---: |
| Argumentos de un pedido breve / resultado de ejemplo | 31 / 15 |
| Catálogo de tres herramientas MCP, una vez serializado | 347 |
| Respuesta de memoria con un resultado puntual | 49 |
| Misma consulta amplia, límite 1 / límite 3 | 53 / 155 |
| Herramientas enviadas por Codex, antes / después | 4.056 / 985 |
| Entrada e instrucciones del turno de prueba optimizado | 4.751 |
| Último mensaje dentro de esa entrada | 94 |

El ahorro del 75,7 % corresponde a las herramientas del modo de consulta restringido de Codex. En la prueba inicial entrada e instrucciones sumaban 4.754 tokens. Incluidas las herramientas, la suma aproximada de ambos campos bajó de 8.810 a 5.736 tokens, un 34,9 %. Son conteos de campos JSON de prueba, ajenos a la facturación real. El historial, el proveedor, sus instrucciones, el caché y el razonamiento cambian el consumo. La generación automática de títulos puede añadir peticiones independientes.

Con 10.000 notas sintéticas y 500 consultas, el archivo SQLite ocupó 2.203.648 bytes. El servicio de memoria por separado usó 2,58 MiB físicos y consumió 34,91 ms de CPU acumulados durante las consultas. Mediana y p95 de MCP de 0,079 y 0,110 ms. La mediana de SQL directo fue de 0,0229 ms en FTS5 y 0,854 ms en recorrido completo.

## Cobertura y límites

- Pasaron las siete pruebas del servicio de memoria, Clippy, el protocolo MCP bidireccional, los permisos por capacidad, los duplicados, la cancelación, la pausa, la revocación, la prohibición de delegar en cadena durante el encargo y la exclusión de un tercer panel.
- Codex devolvió el resultado en el hilo original sin cambiar el foco ni consumir el borrador. Un servidor MCP ajeno de prueba quedó desactivado. El resultado provino de un proveedor determinista local. La calidad de respuesta de un modelo comercial no se evaluó.
- OpenCode 2.3.2 confirmó la conexión MCP y tres herramientas en un entorno aislado. Su inicio autónomo de turnos no se certificó. Tampoco se probó Claude Code ni se tomó el control de una sesión personal de cmux.
- Pasaron teclado, selección de resultados, grupos plegados, preparación de 30 terminales, intercambio y ajuste de paneles, persistencia y recuperación de la sesión. La prueba visual incluyó el buscador, el panel MCP, las pestañas, las divisiones y los ajustes.
- La interfaz incluye 62 textos en nueve idiomas. La validación de los catálogos del fork pasó. La verificación general aún informa diez fechas de revisión vencidas en las banderas del fork original. No se alteraron.
- La firma es local y el producto no se publicó. No se ejecutó ni sustituyó la instalación principal de cmux para comparar rendimiento.
