# Telarmux 1.1.4 · Barra unificada y colaboración

[Guía de uso](README.es.md) · [Comandos para repetir las pruebas](REFERENCIA.md#compilación-y-pruebas-locales) · [Seguridad](SEGURIDAD.md)

Resultados locales del 25 de diciembre de 2026 en Apple Silicon. La etiqueta `telarmux-v1.1.4` corresponde a la compilación 23. Los apartados inferiores conservan el historial de otras versiones. Cada cifra describe la prueba indicada.

## Interfaz con 30 terminales

La compilación de prueba usó la interfaz Swift de 1.1.4 con instrumentación `CHECK`, sin optimización de Swift, en un entorno temporal. Para el recorrido de interfaz se reutilizaron los auxiliares de 1.1.3. La aplicación de entrega se compiló aparte con optimización de tamaño y ocupó aproximadamente 17 MiB en disco. Las huellas siguientes son muestras de la prueba de interfaz.

| Medición | Resultado | Alcance |
| --- | ---: | --- |
| Búsqueda local, mediana / p95 | 14,26 / 15,11 ms | 20 consultas. Excluye la espera al escribir y el dibujo de la lista. |
| Entrada a eco, mediana | 4,73 ms | 12 comandos de prueba hasta encontrar la salida en tmux. |
| Huella de la aplicación | 62,41 MiB | Un proceso en reposo. El tamaño residente (RSS) fue 138,66 MiB. |
| Huella con tmux y 30 shells | 128,34 MiB | 33 procesos en la primera muestra. |
| Huella al añadir 30 transportes MCP | 168,36 MiB | 63 procesos en la segunda muestra, sin modelos en ejecución. |
| CPU de la aplicación en reposo | 0,149 % | Primera ventana de tres segundos, respecto a un núcleo. |

La navegación se probó con la lista completa y compacta, creación de sesiones, búsqueda, tira flotante, atención, Kanban y actividad. En la ventana de 840 puntos se verificaron cuatro formas de regresar a la lista completa, desde Kanban y Colaboración, con el botón y con ⌘B. En las cuatro se recuperó el foco de la terminal. También se probaron el reinicio y la recuperación de sesión.

## Intercambio entre 30 agentes

Se ejecutó `collaboration.py` con el binario de entrega y se repitió con el binario instalado, añadiendo `--tokens`. Cada agente consultó al siguiente durante 40 rondas. Cada intercambio incluye `ask`, `receive`, `reply` y `status`. Las 1.200 operaciones completas se ejecutaron en secuencia, con mensajes sintéticos y una base temporal. Se excluye la inferencia de un modelo.

| Muestra | Tiempo total | Mediana | p95 |
| --- | ---: | ---: | ---: |
| Entrega | 2,15 s | 1,699 ms | 2,092 ms |
| Repetición con la copia instalada | 2,66 s | 1,759 ms | 5,618 ms |

El segundo ensayo registró 499.712 bytes para el archivo de base de datos en el punto de medición. La diferencia de latencia entre pasadas ilustra la variación de una prueba local. El ensayo mixto de la entrega también verificó que las consultas entre dos participantes no entregaran trabajo a los demás.

### Qué cuentan los 145 tokens

Se usó `tiktoken` 0.14.0 con `o200k_base` sobre el JSON compacto de un intercambio de ejemplo. El coste estimado es la suma de cuatro elementos.

| Elemento | Tokens estimados |
| --- | ---: |
| Argumentos de búsqueda por tema | 9 |
| Directorio devuelto | 58 |
| Argumentos de la consulta | 52 |
| Resultado | 26 |
| **Total de la muestra** | **145** |

El catálogo de herramientas suma otros 347 tokens si el cliente lo incorpora. El total de la tabla excluye ese catálogo, envoltorios del protocolo, historial, instrucciones del cliente y generación del modelo receptor. Tampoco mide el precio del proveedor. Para comparar dos versiones usa el mismo texto, identificadores de longitud similar y la misma codificación.

Para repetir la medición desde la raíz, define `BIN` con la ruta absoluta de `telar`. En un panel nuevo de la instalación puedes usar `BIN="$TELARMUX_BIN"`. La opción `--tokens` requiere `tiktoken` en el entorno de Python de pruebas.

```sh
python3 Native/AgentMemory/tests/collaboration.py "$BIN" --agents 30 --rounds 40 --tokens
python3 Native/AgentMemory/tests/collaboration.py "$BIN" --mixed
```

### Cobertura de entrega

Pasaron las nueve pruebas de integración de Rust y los escenarios de tablero, cola, estrés, actividad, conectores, avisos, receptores e intercambio MCP. La prueba de integración de Codex utilizó el CLI con un proveedor simulado local. Los receptores dedicados se probaron con clientes simulados. La firma, la suma de la imagen de disco y los enlaces de la guía se verificaron por separado. El control general del fork pasó 16 de 17 verificaciones. La política de fechas de revisión de cmux ya fallaba por diez fechas vencidas antes de integrar la interfaz.

---

# Telarmux 1.1.2 · Interfaz y navegación

El 25 de diciembre de 2026 se ejecutaron dos pasadas con compilaciones optimizadas de prueba, un directorio personal temporal y un servidor privado de tmux. La segunda utilizó el ejecutable de memoria recién compilado para la entrega. Las capturas de la [guía](README.es.md) contienen datos de ejemplo.

## Casos reproducidos

- Antes del cambio, cerrar la búsqueda con Esc dejaba Kanban y regresaba a la terminal. Después, Esc conserva tanto el tablero como la ficha sin guardar. Al buscar desde la terminal vuelve el foco al teclado y se conserva el cliente de tmux.
- Se verificaron búsquedas sin acentos en nombres y líneas de terminal. Al pulsar Enter se abrió la sesión solicitada o se seleccionó la línea en tmux. La escritura de una búsqueda quedó fuera de la consola.
- Antes, Terminal 1 y Terminal 12 mostraban T1. Ahora se distinguen como T1 y T12. Se comprobó el clic en la tira desde otra aplicación, el descarte de eventos vencidos y la vuelta al panel dividido correcto.
- Se hicieron 125 movimientos consecutivos de tarjetas y se comprobó el orden después de reabrir Kanban. Se probaron tareas sin sesión, cancelaciones, cola, respuestas tardías, reinicio del proceso y pérdida del servidor.
- Pasaron nueve pruebas de integración de Rust y los escenarios de avisos, actividad y receptores. Se utilizó el CLI real de Codex con un proveedor local de prueba. Los casos de receptores dedicados usaron clientes simulados. Estas pruebas de interfaz no estiman la facturación de modelos.
- Se revisaron 11 capturas de ventanas nativas. La galería se probó a 500, 820 y 1.440 píxeles de ancho, con navegación, ampliación y cierre. Para revisar los enlaces e imágenes ejecuta `python3 Native/Telarmux/check_guide.py` desde la raíz del repositorio.

## Rendimiento con 30 terminales

| Medición | Primera pasada | Segunda pasada |
| --- | ---: | ---: |
| Búsqueda, mediana | 12,86 ms | 12,71 ms |
| Búsqueda, percentil 95 | 17,58 ms | 19,06 ms |
| Pulsación a eco, mediana | 3,90 ms | 3,85 ms |
| Huella de la aplicación | 60,11 MiB | 60,14 MiB |
| Huella de los 63 procesos | 165,97 MiB | 165,55 MiB |
| CPU conjunta en reposo | 0,412 % | 0,038 % |

La latencia de búsqueda mide la consulta local. La interfaz espera 80 ms al escribir para evitar búsquedas intermedias. Las muestras de CPU duran tres segundos y se expresan como porcentaje de un núcleo. El grupo suma la aplicación, 30 shells, 30 transportes MCP, el cliente y el servidor tmux. La aplicación ocupa 17.472 KiB en disco. Las capturas se guardan en la documentación, fuera del ejecutable. Los ensayos de una y dos horas que siguen corresponden a versiones anteriores.

# Telarmux 1.1.1 · Solo sesiones

El 25 de diciembre de 2026 se probó la tira de 54 puntos con la terminal oculta. Un clic de prueba de AppKit en una aplicación inactiva abrió el panel dividido correcto. Un aviso vencido no cambió la selección. Las pruebas de restauración conservaron el cliente de tmux, la geometría y la preferencia de barra reducida. Se verificaron los temas claro y oscuro. Las dos muestras breves en reposo con dos sesiones dieron 0,075 % y 0,092 % de un núcleo.

En otra ejecución optimizada de una hora se mantuvieron 30 terminales y 30 transportes MCP en un perfil independiente. Se mantuvo la tira detrás de las ventanas personales para evitar interrupciones. La prueba inyectó una señal de estado y validó un intercambio de texto cada 30 segundos. Incluido el inicial, se completaron 121 intercambios sin usar modelos. El registro de actividad de la barra reflejó los 30 destinos. Se conservó el cliente conectado a la misma sesión durante toda la prueba. Esta ejecución se solapó con la segunda hora del ensayo de 1.1.0. Se midieron los procesos de cada perfil por separado.

| Proceso | Mediana inicial | Mediana final | CPU media de un núcleo |
| --- | --- | --- | --- |
| Aplicación | 70,10 MiB | 73,34 MiB | 0,102 % |
| 63 procesos | 178,39 MiB | 186,65 MiB | 0,142 % |

Se usaron las diez primeras muestras después del arranque y las diez últimas. El perfil de prueba pasó de 128 a 192 KiB. La aplicación instalada ocupa 17.436 KiB. Los binarios del servicio de memoria y tmux son idénticos a los de 1.1.0. En la prueba separada de búsqueda con 30 terminales se midieron 14,59 ms de mediana y 15,46 ms en el percentil 95. La mediana de respuesta al teclado fue de 4,02 ms.

Se guardó una frase de control en la memoria de dos agentes mediante el MCP. La frase apareció al pedirla con `recall`. No apareció en el catálogo de herramientas, en la búsqueda de agentes ni en la entrada, argumentos o entorno de las tres simulaciones de receptor dedicado. La prueba comprueba los datos entregados por Telarmux. Cada CLI controla su propio historial y sus instrucciones.

# Telarmux 1.1.0 · Pruebas de cierre

## Intercambio y coste

- Se registraron tres paneles de tmux en un perfil privado. Un programa de prueba llamó a MCP en los seis sentidos posibles. Los tres receptores ejecutaron sus CLI reales. Se recibieron seis respuestas. Las tres consultas numéricas devolvieron el valor correcto. Al pedir una palabra literal, dos respuestas respetaron las mayúsculas y una cambió «AZUL» por «Azul».
- Codex CLI 0.172.0 utilizó su proveedor en línea. Claude Code 2.1.358 y OpenCode 2.3.2 usaron el mismo modelo Qwen2.5-0.5B-Instruct Q4_K_M en un servidor temporal de llama.cpp limitado a la máquina local. Estas pruebas no califican el servicio comercial de Anthropic o el de OpenCode Go. El servidor y los pesos se eliminaron al terminar.
- En otra prueba, Codex inició por sí mismo la llamada a la herramienta MCP hacia Claude Code y hacia OpenCode. Ambas consultas recibieron el resultado esperado. También se verificó el envío desde la interfaz interactiva de `telar codex`. El primer intento falló por falta de aprobación de la herramienta. Se reprodujo y corrigió únicamente en el adaptador privado.
- Una pregunta sintética de aritmética con Codex consumió 10.240 tokens de entrada y 5 de salida en la configuración de referencia. La variante con instrucciones breves y menos herramientas usó 5.468 de entrada y 5 de salida. Es una reducción del 46,6 % para ese caso. No es una estimación de facturación ni una garantía para otras tareas. El receptor dedicado de la matriz usó 5.428 y 5.426 tokens de entrada en sus dos consultas. Enviar mediante un agente solicitante también consume su contexto y sus turnos. Para una tarea ya escrita, el envío directo desde Kanban evita ese paso.
- Con 30 procesos MCP y 1.200 encargos sintéticos de texto se midieron 1,72 ms de mediana y 2,11 ms en el percentil 95. La consulta del historial de actividad con 10.000 encargos y 500 relevantes tuvo mediana de 4,95 ms y percentil 95 de 5,30 ms. Estas cifras son locales, sin inferencia.

## Recuperación y avisos

Terminar a la fuerza la aplicación aislada y volver a abrirla mantuvo el proceso de shell, su borrador y el orden de las sesiones. También se suspendió y reanudó el proceso de prueba y se ejecutó el manejador de reactivación. Tras terminar el servidor de tmux, el panel activo recuperó una consola nueva. En arranque en frío se conservó la organización y se descartó el borrador de la consola anterior. En la prueba prolongada el Mac hibernó realmente por batería baja durante 29 minutos y 13 segundos. Al volver la alimentación continuaron los mismos 63 procesos y se verificaron nuevas respuestas. No se reinició el Mac.

La prueba de nueve combinaciones reprodujo las señales de permiso, pregunta y término de los tres clientes en terminales reales. Se verificaron las solicitudes de UserNotifications, el retorno al panel correcto y el rechazo de avisos ya superados. El perfil aislado evita enviar banners reales al usuario. El clic en el Centro de Notificaciones del perfil personal sigue pendiente de comprobación.

A 840 × 465 se verificó que hubiera espacio para las cuatro columnas del tablero y para trabajar en la terminal con Colaboración abierto. Se revisaron el texto largo, los temas, el foco y la navegación. Las pruebas de tareas incluyeron tarjetas sin sesión, concurrencia, respuestas tardías, revocación y límites de tamaño.

## Latencia y revisión local

Con 30 terminales la búsqueda tuvo mediana de 12,66 ms y percentil 95 de 18,96 ms. La mediana desde la pulsación de tecla hasta su aparición en la terminal fue de 3,81 ms. Se midió en la compilación optimizada de pruebas, con un perfil aislado.

La revisión de dependencias de Rust y el análisis de secretos de los cambios de Telarmux terminaron sin hallazgos. Los nueve catálogos pasaron la comprobación de paridad. La revisión general del repositorio dejó pendiente la caducidad de diez opciones experimentales de cmux. La misma comprobación fallaba antes de los cambios de Telarmux. Esta edición lleva firma local y las pruebas no equivalen a una certificación de cumplimiento.

## Estabilidad en Apple Silicon

Se midieron 2,00 h de actividad en un perfil de prueba independiente. El Mac hibernó por batería baja entre las 23:34:42 y las 00:03:55. El reloj de la prueba excluyó los 29 min y 13 s de hibernación. Después de la reactivación continuaron los mismos 63 procesos. Cada 20 segundos se cambió de terminal y cada 30 segundos se envió una consulta MCP de prueba. Se completaron 241 intercambios con respuesta validada. La muestra incluye 30 shells, 30 procesos MCP, el cliente y el servidor tmux y la aplicación. No se ejecutaron 30 modelos. El proceso de medición se cuenta aparte.

| Proceso | Mediana inicial | Mediana final | CPU media de un núcleo |
| --- | --- | --- | --- |
| Aplicación | 66,16 MiB | 97,05 MiB | 0,476 % |
| 63 procesos | 173,68 MiB | 212,17 MiB | 0,525 % |

Se midió la huella física por proceso con proc_pid_rusage cada 30 segundos. Se comparan las diez primeras muestras posteriores al arranque con las diez últimas. El espacio asignado al perfil pasó de 128 a 192 KiB. El paquete instalado ocupa 17420 KiB. El seguimiento no cubre todos los posibles patrones de uso ni garantiza ausencia de fugas.

En una ventana oculta con Colaboración abierto, el control de reposo midió 1,59 % de un núcleo antes de corregir el temporizador de refresco inicial y 0,036 % después. Otras tres pasadas tras ajustar el temporizador dieron 0,021 %, 0,005 % y 0,020 %. Son muestras de 3,2 segundos en este equipo.

Después de la reactivación, la mediana de la aplicación entre los minutos 20 y 30 fue 96,81 MiB. Entre los minutos 110 y 120 fue 97,05 MiB. Dos inspecciones de memoria a los 32 y 113 minutos registraron 29,1 MiB en IOSurface. El salto inicial coincidió con la reactivación. Estas cifras por sí solas no explican su causa.

# Telarmux 1.0.17 · Conectores de subagentes

El 24 de diciembre de 2026 se probaron tres terminales aisladas en Apple Silicon. Se usaron los CLI reales con respuestas de modelo programadas en un servidor de pruebas local. Las delegaciones, los eventos y la vista nativa se ejecutaron en el Mac. La prueba excluye latencia y coste de proveedores externos.

| Cliente | Delegación | Vista observada |
| --- | --- | --- |
| Codex 0.172.0 | `spawn_agent` | Subagente · Trabajando → Hecho |
| Claude Code 2.1.358 | `Agent` | Explore · Trabajando → Hecho |
| OpenCode 2.3.2 | sesión hija | explore · Trabajando → Hecho |

Cada panel mostró su propio hijo y la duración al terminar. También se reprodujo un cierre de Codex antes de recibir el resultado del hijo y se comprobó **Fin sin confirmar**. En OpenCode se reprodujo el inicio previo a la llegada de los datos de sesión y se verificó la recuperación del nombre.

El paquete local firmado ocupó 17.368 KiB. Con 10.000 encargos, 500 relevantes, la consulta local de actividad tardó 5,6 ms de mediana y 6,0 ms en el percentil 95 en una pasada. La respuesta ocupó 165 bytes. La vista no llama a un modelo.

# Telarmux 1.0.16 · Actividad de la terminal

Pruebas del 24 de diciembre de 2026 en Apple Silicon con perfiles privados y datos sintéticos. El paquete local firmado ocupa 17.368 KiB, 68 KiB más que 1.0.15.

## Coste de la vista

- En tres ejecuciones optimizadas se midió el proceso de la aplicación en segundo plano, con el mismo panel de Colaboración abierto y dos agentes registrados. Pasar de una lista vacía a dos consultas agrupadas y dos subagentes agregó 1,45, 1,56 y 1,72 MiB físicos. La mediana fue 1,56 MiB. Al incluir también el alta de los dos agentes en la comparación, la mediana fue 3,02 MiB. Son muestras de estos casos y dependen del estado de las cachés.
- La CPU de la aplicación con la lista visible y sin cambios varió entre 0,004 % y 0,006 % de un núcleo en ventanas de 3,2 segundos. La prueba verificó que no se releyera el historial a los tres segundos. Al cerrar la vista se descartaron sus filas y no hubo nuevas lecturas al emitir otro evento. La lista de agentes registrados mantiene su propia actualización de disponibilidad solo cuando se despliega.
- Con 10.000 encargos locales y 500 dirigidos al mismo agente por el panel consultado, la mediana de 100 consultas fue 5,2 ms y el percentil 95 fue 6,05 ms. Incluye lanzar el ejecutable, abrir SQLite y decodificar la respuesta. El resumen de ese caso ocupó 165 bytes al volver a codificarlo en Python.
- Con 30 terminales, la interfaz ocupó 77,49 MiB físicos. El eco del teclado tardó 3,97 ms de mediana. Otra prueba con 1.200 encargos MCP entre 30 agentes dio una mediana de 1,73 ms y un percentil 95 de 2,14 ms.

## Cobertura

La vista no solicita inferencia. El catálogo mantuvo 347 tokens estimados y el intercambio de búsqueda, directorio, consulta y respuesta conservó los 145 de 1.0.15, medidos con `o200k_base`. Los turnos de los propios agentes tienen un coste aparte.

Se probaron cambios de panel, recuento de reintentos, caducidad, sustitución del destinatario, límite de 64 subagentes, descarte de campos privados, eventos sin terminal y uso del enlace simbólico de instalación. La prueba nativa combinó dos conexiones MCP reales y eventos sintéticos de subagentes en un servidor tmux privado.

Las pruebas de conectores usaron el formato de inicio y fin de Codex y Claude Code y ejecutaron el complemento de OpenCode con Bun y un emisor simulado. Se verificaron jerarquía, cancelación, error, finalización y conservación de integraciones previas al instalar y retirar los conectores en un perfil temporal. La prueba aparte de Codex CLI con proveedor local cubre la colaboración restringida. No prueba la creación real de subagentes internos.

# Telarmux 1.0.15 · Atención y cola

Pruebas del 24 de diciembre de 2026 en Apple Silicon con perfiles temporales, terminales y conexiones MCP reales y datos sintéticos. El paquete firmado ocupa 17.300 KiB, 64 KiB más que 1.0.14.

## Qué cuesta esperar

En la última ejecución aislada con 30 terminales, la interfaz en segundo plano usó 77,5 MiB físicos y 0,155 % de un núcleo en reposo. Al incluir tmux y 30 shells, el conjunto ocupó 143,93 MiB. Con 30 procesos MCP adicionales inicializados, los 63 procesos sumaron 183,36 MiB y 0,043 % de un núcleo. Son muestras independientes de tres segundos en una compilación optimizada con instrumentación. La mediana del eco de teclado fue de 3,83 ms y la de búsqueda de 12,82 ms. La ventana activa y los CLI ejecutando modelos pueden consumir más.

Con el tablero cerrado se conservan enlaces a las respuestas por revisar. En la prueba con 101 respuestas, la lista de enlaces ocupó 3.238 bytes de JSON compacto y el tablero completo 28.883 bytes. Si solo hay encargos esperando, el tablero abierto duerme hasta el siguiente vencimiento y recibe los cambios mediante avisos locales. La prueba nativa confirmó que la siguiente comprobación se programó a más de 86.000 segundos. No se simuló un día entero de reposo.

| Medición local | Mediana | Percentil 95 |
| --- | ---: | ---: |
| Poner en cola, 100 operaciones con inicio del ejecutable | 4,59 ms | 4,94 ms |
| Consultar un buzón vacío con 10.000 encargos cerrados, 250 operaciones MCP | 0,096 ms | 0,104 ms |
| Mover una tarjeta con 500 en el tablero | 4,31 ms | 4,87 ms |
| Leer 500 tarjetas completas | 5,69 ms | 5,92 ms |
| Intercambio de colaboración local, 1.200 encargos entre 30 agentes | 1,76 ms | 2,03 ms |

Antes de limitar la búsqueda a los trabajos activos, la misma prueba de 10.000 encargos cerrados dio 0,806 ms de mediana. El crecimiento del archivo SQLite con 500 tarjetas de prueba fue de 136 KiB. En una carga aparte, los 30 procesos MCP con solicitudes de recepción abiertas sumaron 71,1 MiB físicos y 1,57 % de un núcleo durante 2,5 segundos.

## Tokens y casos de uso

- La navegación y el alta en cola se resuelven localmente. En 100 entregas, el contenido recibido coincidió con el envío inmediato salvo el identificador. El catálogo MCP mantuvo 347 tokens estimados y la secuencia de búsqueda, directorio, consulta y respuesta mantuvo 145 en ambas versiones, según `o200k_base`. Estas cifras excluyen el historial y las instrucciones propias de cada CLI.
- Codex CLI 0.172.0 usó un servidor de respuestas simulado en el propio Mac. Dos tarjetas generaron dos turnos, en orden y sin enviar el comentario privado. Se respetaron el borrador y el foco de otra terminal. En el ejemplo de envío inmediato el último mensaje ocupó 88 tokens estimados y la entrada con instrucciones sumó 4.856, sin el catálogo de herramientas. El coste de un turno real depende del proveedor y del contexto del hilo.
- Con cuatro paneles y avisos del sistema desactivados, ⌘J priorizó permisos y preguntas. Se probaron avisos reemplazados, paneles cerrados, fin de tarea leído, reapertura con otro evento y lectura sin responder. Una respuesta MCP llegó con el tablero cerrado, abrió su tarjeta y salió de Atención al completarla.
- Diez rondas comprobaron orden, escrituras simultáneas, cancelación, límite de ocho esperas, caducidad, aislamiento, sustitución y pausa del registro. Se probaron también 125 movimientos en el mismo punto, notas extensas y tareas sin sesión. En una prueba con 50 tarjetas de 1.0.14, el cliente anterior pudo leerlas y revocar trabajo pendiente al pausar el registro.

# Telarmux 1.0.14 · Pruebas de resistencia

Pruebas locales con datos sintéticos y directorios temporales en Apple Silicon, 24 de diciembre de 2026. El paquete firmado ocupó 17.236 KiB, igual que 1.0.13.

- **Orden.** La prueba nativa reprodujo un fallo al soltar entre dos tarjetas con la misma posición. Ahora se separan las posiciones dentro de una transacción cuando falta espacio. Se verificaron deshacer, 125 movimientos seguidos entre dos posiciones, reapertura y recorrido de las cuatro columnas sin sesión. Soltar en el mismo lugar no escribe.
- **Contenido.** La versión anterior aceptaba una tarjeta próxima al límite y luego podía rechazar su movimiento y restauración. Se limita a 64 KiB el contenido editable serializado de título, descripción, comentarios y subtareas. El número, la revisión, el vínculo y la respuesta del agente quedan fuera de esa cuenta. Se conservan los límites por campo. Se probó una nota con 65.490 barras en la aplicación.
- **Concurrencia.** Pasaron diez rondas en bases nuevas. Cada ronda probó 96 altas en paralelo, 20 ediciones de la misma versión con una sola escritura aceptada, solicitudes simultáneas para un agente, cancelación, respuesta tardía, permisos, pausas y caducidad. SQLite pasó las comprobaciones de integridad.
- **Actualización.** En una prueba aparte se abrieron 50 tarjetas de 1.0.13, se realizaron 1.000 cambios reproducibles con 1.0.14 y se volvió a leer el contenido con ambas versiones. Se comprobaron los valores en cada escritura, la integridad del archivo y que ninguna de esas acciones creara encargos.

## Coste medido

Con 500 tareas, el ejecutable local tardó 4,08 ms de mediana y 4,34 ms en el percentil 95 al mover una tarjeta. Leer la lista completa tomó 5,69 ms de mediana. Se incluyeron arranque, SQLite y JSON. Estas mediciones excluyen el dibujo de la interfaz. La base creció 136 KiB.

Con una nota de 32.000 caracteres, la petición del banco de pruebas pasó de 32.319 bytes al guardar todo a 70 bytes al mover por referencia. La mediana sobre 60 operaciones de cada tipo fue de 4,58 y 4,28 ms respectivamente. La respuesta sigue devolviendo la tarjeta guardada. Estos bytes corresponden a comunicación local y no se cobran como tokens.

La interfaz aislada en segundo plano con 30 terminales usó 76,61 MiB físicos y un 0,089 % de un núcleo en reposo. El eco de teclado tardó 3,90 ms de mediana. En la etapa con 30 procesos MCP inicializados el grupo completo sumó 181,15 MiB. Con el tablero abierto al final de las pruebas de terminales, la app sola usó 91,41 MiB y un 0,033 % de CPU. Se midieron intervalos de tres segundos, con otras pruebas en ejecución. La carga varía con el uso del Mac.

La carga independiente de 1.200 encargos entre 30 agentes conservó 145 tokens estimados por intercambio de búsqueda, directorio, consulta y respuesta. La mediana fue 1,89 ms por encargo. En el caso de Codex CLI con proveedor de prueba local se verificó un solo turno por envío, sin el comentario privado. Se estimaron 90 tokens en el último mensaje, incluidos en los 4.858 de entrada e instrucciones. Herramientas aparte. No se midió facturación de proveedores.

# Telarmux 1.0.13 · Kanban

Pruebas del 24 de diciembre de 2026 en Apple Silicon. Se usaron datos sintéticos en directorios temporales. La instrumentación nativa se ejecutó en una compilación optimizada aislada y en segundo plano. Las cifras de CPU son porcentajes de un núcleo en intervalos de tres segundos. No miden el coste de un modelo remoto ni la CPU al generar salida continua.

## Tareas sin agente

Crear, buscar, ordenar y completar tarjetas localmente requiere **cero llamadas a un modelo y cero tokens**. El tablero cerrado libera su lista y no consulta tareas por temporizador. En pantalla, las respuestas se reciben por aviso local. Solo con solicitudes pendientes se vuelve a comprobar la base cada 30 segundos por si se perdió un aviso.

| Operación del ejecutable local | Mediana | p95 | CPU media del proceso |
| --- | ---: | ---: | ---: |
| Crear 500 tarjetas, por tarjeta | 5,49 ms | 6,12 ms | 3,84 ms |
| Consultar las 500, 50 repeticiones | 7,14 ms | 7,94 ms | 4,09 ms |
| Cambiar de columna 100 veces, por cambio | 5,50 ms | 6,66 ms | 3,83 ms |

Se incluye el arranque del ejecutable y el intercambio de JSON. La base vacía ocupó 88 KiB y creció 136 KiB al guardar 500 títulos, descripciones, comentarios y subtareas cortos. El paquete local pasó de 16.880 a 17.236 KiB en disco. Para repetir la prueba usa `python3 Native/AgentMemory/tests/kanban_bench.py RUTA_AL_EJECUTABLE_TELAR`.

En diez aperturas de la vista nativa con una terminal y 500 tareas, desde la orden de apertura hasta que Swift recibió las 500 filas, la mediana fue 104,9 ms y el máximo 135,8 ms. No mide el último fotograma. La memoria física del proceso antes de abrir fue 59,97 MiB. Tras la décima apertura llegó a 79,49 MiB con 0,016 % de CPU en reposo. Después de cerrar, el proceso conservó 74,56 MiB aunque la colección ya estaba vacía.

## Terminales y colaboración

En otra ejecución de la batería completa, la app sola con 1, 10 y 30 terminales usó 66,86, 70,20 y 75,67 MiB respectivamente, con 0,052 %, 0,047 % y 0,052 % de CPU en reposo. La pulsación hasta el eco con 30 terminales tardó 4,06 ms de mediana. El conjunto de 30 terminales, sus shells, tmux, interfaz y 30 procesos MCP inicializados sumó 179,74 MiB. El tablero con dos tarjetas tras la batería de pruebas y divisiones ocupó 90,16 MiB en la app y 0,043 % de CPU. Estas series tienen distintas cargas previas.

Se repitió dos veces la carga de 1.200 encargos entre 30 procesos MCP, sin la interfaz. El intercambio de búsqueda, directorio, pregunta y respuesta mantuvo los 145 tokens de la versión anterior, con 347 tokens de catálogo aparte. La mediana de tiempo por encargo fue de 2,26 y 1,72 ms. En espera activa de mensajes, los 30 procesos sumaron 0,35 % y 3,14 % de CPU respectivamente. No se debe extrapolar una única muestra al uso sostenido.

En el ensayo de una tarjeta dirigida a Codex CLI, con proveedor simulado local, se generó un único turno. El último mensaje ocupó 91 tokens, incluidos en los 4.862 tokens de entrada e instrucciones. Las herramientas se cuentan aparte. El contexto del CLI varía. Son estimaciones con o200k_base, no facturación. Se comprobó que el comentario privado quedó fuera de la petición.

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
