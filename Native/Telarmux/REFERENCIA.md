# Telarmux · Referencia

[Guía visual](README.es.md) · [Mediciones](MEDICIONES.md) · [Seguridad](SEGURIDAD.md)

Telarmux combina la idea de entrelazar hilos en un telar con la de multiplexar terminales. La ventana muestra una terminal Ghostty y usa un servidor privado de tmux para conservar procesos y paneles. La edición local incluye tmux, el servicio MCP en Rust y un índice SQLite FTS5 para la memoria. El paquete requiere Apple Silicon y macOS 26 por las bibliotecas de tmux incluidas.

- [Instalar y actualizar](#instalar-y-actualizar)
- [Preparar los conectores](#preparar-los-conectores)
- [Datos y recuperación](#datos-y-recuperación)
- [Primeros pasos](#primeros-pasos)
- [Crear y renombrar](#crear-y-renombrar)
- [Títulos de pestañas](#títulos-de-pestañas)
- [Temas](#temas)
- [Ver solo las sesiones](#ver-solo-las-sesiones)
- [Recuperar una sesión](#recuperar-una-sesión)
- [Estado de las sesiones](#estado-de-las-sesiones)
- [Avisos nativos](#avisos-nativos)
- [Claude Code y OpenCode](#claude-code-y-opencode)
- [Atención y cola de tareas](#atención-y-cola-de-tareas)
- [Kanban](#kanban)
- [Colaboración](#colaboración)
- [Encargos automáticos](#encargos-automáticos)
- [Dos sesiones que colaboran](#dos-sesiones-que-colaboran)
- [Actividad](#actividad)
- [Cuándo viaja el contexto](#cuándo-viaja-el-contexto)
- [Memoria y privacidad](#memoria-y-privacidad)
- [Errores de colaboración](#cómo-resolver-errores-de-colaboración)
- [Actualizar desde 1.0.0](#actualizar-desde-100)
- [Compilación y pruebas locales](#compilación-y-pruebas-locales)

## Instalar y actualizar

Estas fuentes generan **1.3.2** (compilación 32). El instalador 1.1.6 carece de las últimas actualizaciones de dependencias.

[**Descargar Telarmux 1.1.6 para Apple Silicon**](https://github.com/aldovegavergara-lang/telarmux/releases/download/telarmux-v1.1.6/Telarmux-1.1.6-arm64.dmg) · [SHA-256](https://github.com/aldovegavergara-lang/telarmux/releases/download/telarmux-v1.1.6/Telarmux-1.1.6-arm64.dmg.sha256)

Telarmux 1.1.6 (compilación 25) requiere **Apple Silicon y macOS 26**. Incluye GhosttyKit, tmux y `telar`. Para abrir terminales, buscar y usar Kanban no necesitas Xcode, Rust, una cuenta de Telarmux ni un proveedor de IA.

**Si recibiste la imagen de disco**, comprueba su procedencia. Desde la carpeta que contiene la imagen y el archivo de suma de la misma entrega, ejecuta lo siguiente.

```sh
shasum -a 256 -c Telarmux-1.1.6-arm64.dmg.sha256
hdiutil verify Telarmux-1.1.6-arm64.dmg
```

El primer comando debe indicar `OK` y el segundo debe terminar sin errores. La suma permite detectar cambios respecto al archivo de referencia. Comprueba quién te entregó ambos archivos. La firma es local y la imagen carece de notarización de Apple. Si el origen es dudoso o falla una comprobación, detente.

1. Abre la imagen, arrastra Telarmux a **Aplicaciones** o a **Aplicaciones** de tu usuario y expulsa el volumen. Conserva una sola copia de uso diario. Mantén juntos la guía, las carpetas `guide` y `tools` si quieres consultar las capturas e instalar conectores sin conexión.
2. Abre la copia instalada desde Finder. Comprueba en **Obtener información** que es la versión esperada. Si macOS pide autorización, revisa el origen antes de aprobarla y conserva activadas las protecciones del sistema.
3. Abre una terminal nueva y ejecuta `pwd` y `command -v telar`. Prueba `telar notify question`, comprueba la burbuja en la barra y limpia la prueba con `telar notify idle`. Esto verifica la señal local aunque las notificaciones de macOS estén apagadas.

**Si solo tienes el código**, la etiqueta Git `telarmux-v1.1.6` identifica las fuentes.

**Para actualizar**, guarda el trabajo y revisa las tareas en curso. Conserva una copia de la aplicación anterior y un respaldo de los datos. Sal con **⌘Q**, sustituye la aplicación en la misma ubicación y abre la copia nueva. Comprueba las sesiones, una tarjeta y los conectores antes de retirar la copia anterior. Un servidor tmux o un receptor que ya estaba en ejecución conserva su versión. Reinicia los clientes cuando acaben su tarea. Espera a que finalice la última sesión para renovar el servidor sin interrumpir procesos.

## Preparar los conectores

El shell de una terminal nueva recibe la ruta del ejecutable integrado en `TELARMUX_BIN`. Los conectores de subagentes de esta entrega llaman a `~/.local/bin/telar`. Copiar la aplicación con Finder no crea ese enlace. Si vas a usarlos, comprueba primero el destino desde una terminal de la copia instalada.

```sh
printf '%s\n' "$TELARMUX_BIN"
ls -l "$HOME/.local/bin/telar"
```

Si el enlace ya apunta a la copia correcta, sigue con [Actividad](#actividad). Si falta, verifica que la primera línea corresponde a tu instalación permanente y ejecuta este bloque en el mismo panel. Si ya existe otro archivo o enlace, el bloque lo conserva.

```sh
dest="$HOME/.local/bin/telar"
if [ -x "$TELARMUX_BIN" ] && [ ! -e "$dest" ] && [ ! -L "$dest" ]; then
  mkdir -p "$HOME/.local/bin" && ln -s "$TELARMUX_BIN" "$dest"
fi
test -x "$dest" && cmp "$TELARMUX_BIN" "$dest" && echo "telar verificado"
```

Si no ves la confirmación, comprueba si moviste la aplicación o si el enlace pertenece a otra instalación. Revisa cualquier destino existente antes de cambiarlo. El comando de instalación de conectores modifica las preferencias de los clientes seleccionados. Para usar solo la terminal o recibir señales de estado con `telar notify`, puedes omitir los conectores.

## Datos y recuperación

Para abrir los datos locales pulsa **⇧⌘G** en Finder y escribe `~/Library/Application Support/Telarmux`.

| Elemento | Qué conserva | Qué conviene saber |
| --- | --- | --- |
| `layout.json` | Grupos, sesiones, pestañas, orden y preferencias de apariencia | Los títulos automáticos del CLI son temporales. |
| `terminal.conf` | Archivo de versiones anteriores que la rama independiente ignora | La configuración se genera en memoria. Cambia los colores en **Ajustes**. |
| `Memory/sessions.sqlite3` | Kanban, registros de agentes, consultas, actividad y memoria del proyecto interno `sessions` | Trata la base y sus archivos auxiliares como privados. |
| `Memory/<proyecto>.sqlite3` | Memoria de un proyecto creado con `telar serve` | Separa proyectos e identidades al consultar. |
| Servidor tmux | Procesos, divisiones e historial disponible | Una copia de la carpeta de datos no conserva estos procesos. |

**Respaldo.** Guarda primero los documentos de trabajo. Espera a que terminen los encargos y detén los receptores y clientes que escriben en la base. Sal con **⌘Q**. Recuerda que tmux puede mantenerlos activos. Cuando ya no haya escrituras, copia la carpeta completa a una ubicación privada, incluidos los archivos auxiliares de SQLite. Los ajustes y credenciales propios de los CLI se administran por separado.

**Recuperación.** Si solo perdiste la ventana, prueba primero a abrir Telarmux de nuevo. Para recuperar datos desde un respaldo, detén las escrituras, aparta la carpeta actual sin borrarla y restaura una copia completa compatible con la versión que vas a abrir. No mezcles archivos de dos copias. Verifica el orden de las sesiones y una tarjeta conocida. Si cambió la identidad de un panel, comprueba el registro antes de enviar otro encargo.

**Retirar la aplicación.** Espera a que terminen los trabajos, [retira los conectores](#actividad) que habilitaste y cierra las sesiones que ya no necesites. Tras salir de la app puedes moverla a la Papelera. Retira el enlace a `telar` solo si apunta a esa copia. Conserva los datos locales hasta decidir si necesitas recuperar tu tablero o tu memoria.

## Primeros pasos

- Crea un grupo con la carpeta al pie de la barra izquierda. Usa el **+** de esa barra para añadir sesiones. Arrastra sesiones para cambiar su posición o grupo. Al volver a una sesión se abre la última pestaña utilizada. El menú contextual permite renombrar y ordenar. Los grupos vacíos se pueden retirar.
- **⌘N** crea una sesión. **⌘T** crea una pestaña y **⌘1** a **⌘9** cambian de pestaña. Para mover una pestaña arrástrala sobre otra.
- **Clic derecho → Abrir en Finder** abre la carpeta local actual del panel pulsado. En una pestaña se usa su panel activo. En una sesión de la barra lateral se usa la última pestaña seleccionada. En una conexión SSH, Finder solo puede abrir la carpeta local desde la que se inició el cliente.
- **⌘D** divide a la derecha y **⇧⌘D** divide hacia abajo. Pulsa un panel para enfocarlo. **⌘]** cambia de panel, **⇧⌘S** intercambia paneles y **⌥⌘flechas** mueve el borde. También puedes arrastrarlo.
- **⌘K** busca nombres e historial. Flechas para elegir, Enter para ir a la línea y **q** para salir de la selección de tmux. Esc cierra el buscador y respeta la vista anterior, incluso si estabas editando una tarjeta. El buscador distingue las sesiones de las líneas de terminal y admite búsquedas sin tildes. La búsqueda lee la pantalla y hasta 5.000 filas conservadas por panel, incluso en grupos plegados. Los programas con pantalla alternativa controlan qué historial dejan disponible.
- **⌘B** alterna la barra lateral completa y la compacta. **⌘,** permite cambiar tema, tamaño del texto y cursor. **⇧⌘M** abre los agentes.
- El pegado de varias líneas o caracteres de control pide confirmación. Puedes cancelar con Esc.
- **⌘W** cierra el panel con confirmación. **⌘Q** deja las sesiones de tmux vivas. Los procesos siguen consumiendo sus propios recursos. Tras reiniciar el Mac se conserva la organización y se abren shells nuevos según se necesiten.

## Crear y renombrar

Pulsa **⌘N** o el **+** inferior para crear una sesión en el grupo activo. Para elegir otro grupo, incluso uno vacío, haz clic derecho en ese mismo **+** y elige su nombre. El nombre sugerido aparece seleccionado al principio del grupo. Cada sesión nueva queda arriba. Cambiar de terminal o renombrarla conserva el orden. Si arrastras sesiones, se guarda la posición que elijas. Escribe otro o acepta la sugerencia con **Enter** o **✓**. La terminal nueva se abre al confirmar. **Esc** o **×** cancelan sin iniciar un proceso. Puedes crear grupos y renombrar grupos, sesiones y pestañas en el mismo lugar.

## Títulos de pestañas

La pestaña sigue el título que publica el CLI del panel activo mediante OSC 0 o 2. Si el programa no publica un título, se muestra el nombre predeterminado. **⌘K** busca también por el título visible. Telarmux conserva los títulos automáticos en memoria y no los añade al archivo de configuración ni a los avisos de macOS.

Los títulos largos se desplazan en la pestaña activa y al pasar el puntero sobre otra. Mantén el puntero sobre el nombre para verlo completo en letra grande. Con **Reducir movimiento** de macOS, los nombres quedan quietos y la vista ampliada sigue disponible.

**Clic derecho → Renombrar** fija un nombre. Para volver al nombre automático, elige **Usar título del CLI** en ese mismo menú.

Al iniciar una sesión con `telar codex`, usa `/rename` para darle un nombre al hilo. Si ejecutas Codex directamente, puedes iniciar esa sesión con `codex -c 'tui.terminal_title=["thread-name"]'`. Esto no cambia las preferencias globales.

## Temas

En **Ajustes → Tema** (⌘,) elige Grafito, Fiordo, Moca o Claro. La vista previa de cada botón muestra su fondo, acento y colores de terminal. Se aplica al instante a la ventana y a todas sus terminales. La elección queda guardada. Quien ya usaba el modo claro lo conserva.

Se actualizan el texto, el cursor, la selección, los bordes de tmux y los 16 colores ANSI. Los programas que fijan sus propios colores RGB o usan los índices 16 a 255 de xterm conservan esos colores. Fiordo toma como referencia [Nord](https://www.nordtheme.com/docs/colors-and-palettes/) y Moca se inspira en [Catppuccin](https://catppuccin.com/palette/). Ambas paletas se ajustaron para Telarmux.

## Ver solo las sesiones

- **⌘B** reduce la barra izquierda a iniciales. Los engranajes indican trabajo, la mano pide permiso, la burbuja indica una pregunta, el triángulo señala otro aviso y el visto indica que terminó. Deja el puntero sobre un círculo para identificar el grupo, la sesión y su estado.
- **Ventana → Mostrar solo sesiones** o el segundo botón superior izquierdo oculta la ventana y mantiene una tira flotante de 54 puntos. Puedes moverla desde el asa superior. Si no caben todas las sesiones, desplázate por la lista. Si hay respuestas por revisar, aparece un punto en las flechas de restauración. Haz clic derecho en ellas para elegir una tarjeta.
- Pulsa un círculo para ir a su terminal o las flechas superiores para restaurar la ventana. Un aviso se valida de nuevo antes de abrir su panel. El clic nunca responde al agente. Minimizar con ⌘M conserva el comportamiento normal de macOS.
- La tira usa los mismos eventos locales que la barra. No consulta modelos ni analiza los mensajes de la terminal para adivinar si un proceso está trabajando. Para un cliente sin señales de estado, consulta los comandos de la tabla de iconos.

## Recuperar una sesión

Con tmux activo, volver a abrir Telarmux permite retomar la consola y sus procesos. Si se pierde todo el servidor, Telarmux conserva nombres y pestañas e intenta abrir una consola nueva. Los programas anteriores, las divisiones y el contenido de la consola perdida no se reconstruyen. Tras reiniciar el Mac, las consolas se crean al seleccionarlas. La aplicación no reenvía borradores ni vuelve a ejecutar tareas para reconstruir el estado.

En ventanas estrechas, abrir Colaboración o Kanban compacta la barra lateral. Pulsa ⌘B o el icono de barra lateral para recuperar la lista completa y el foco de la terminal. Al volver a la terminal recuperas la vista anterior. Un aviso de macOS solo abre su panel si el evento todavía coincide. Un aviso antiguo no marca como leído otro más reciente.

## Estado de las sesiones

La barra lateral muestra el estado junto al nombre de cada sesión. Al pasar el puntero aparece su significado. Pulsa el icono para ir al panel exacto, incluso si está en otra pestaña o en un grupo plegado. El clic solo cambia el foco.

| Icono | Estado | Señal para otros CLI |
| --- | --- | --- |
| Engranajes azules | Trabajando | `telar notify working` |
| Visto verde | Tarea terminada | `telar notify done` |
| Burbuja violeta con interrogación | Pregunta pendiente | `telar notify question` |
| Mano ámbar | Permiso solicitado | `telar notify permission` |
| Sin icono de estado | En reposo | `telar notify idle` |

Si coinciden varios estados, se muestra el más urgente. Primero van los permisos, luego las preguntas, otros avisos de atención (triángulo), el trabajo en curso y las tareas terminadas. A igual prioridad aparece el más reciente. Los iconos también funcionan con los avisos de macOS desactivados.

Codex CLI 0.172.0 publica los cambios de estado mediante OSC 7501. Otros clientes pueden enviar las mismas señales o usar los comandos anteriores al comenzar, al solicitar intervención, al reanudar y al terminar. Si el CLI no emite señales, Telarmux no intenta deducir el estado leyendo la conversación.

**Al actualizar**, sal con ⌘Q y vuelve a abrir Telarmux. La detección automática de OSC 7501 empieza cuando se inicia el servidor tmux incluido en esta versión. Si aún quedan sesiones en el servidor anterior, los comandos de la tabla siguen funcionando. Puedes terminar esas sesiones cuando hayas guardado tu trabajo o esperar al próximo reinicio del Mac.

## Avisos nativos

Abre Telarmux y elige **Permitir** cuando macOS lo solicite. Usa **Ajustes → Avisos de macOS** para activar o desactivar todos los avisos. Si denegaste el permiso, revisa **Ajustes del Sistema → Notificaciones → Telarmux**. Las opciones de concentración y presentación de macOS siguen vigentes.

La aplicación abierta recibe avisos desde sus terminales, incluidas las de segundo plano. Al pulsar el aviso se activa la sesión, pestaña y división que lo originó. Si ese panel ya no existe, se descarta el salto. El clic solo cambia el foco. Toda decisión o respuesta se da en la terminal.

| Evento | Acción equivalente para CLI con hooks |
| --- | --- |
| Permiso solicitado | `telar notify permission` |
| Pregunta pendiente | `telar notify question` |
| Tarea terminada | `telar notify done` |

Puedes comprobar la conexión ejecutando `telar notify question` en una terminal de Telarmux. Los comandos no necesitan registrar el agente en MCP. El hook debe heredar el entorno del panel que lo invoca. No hace falta instalar un servicio ni modificar la configuración global del CLI.

**Al actualizar desde 1.0.3 o anterior**, ⌘Q y volver a abrir actualiza la interfaz. Si el servidor tmux anterior sigue en uso, los comandos de la tabla funcionan, pero el reconocimiento automático de OSC necesita el servidor incluido en 1.0.4. Cuando hayas guardado el trabajo, un reinicio normal del Mac permite iniciarlo. Salir de la aplicación deja vivo el servidor anterior mientras conserve sesiones.

### Qué se detecta

- Se usan los avisos de escritorio OSC 9 y OSC 777, incluso encapsulados por tmux. La integración se probó con Codex CLI 0.172.0. El CLI decide qué eventos emite. Para pedirle que avise también en primer plano se puede abrir una sesión con `codex -c 'tui.notifications=true' -c 'tui.notification_condition="always"' -c 'tui.notification_method="osc9"'`. Es una opción de esa ejecución.
- Se reconocen los prefijos de aprobación y pregunta de esa versión de Codex. El fin de un turno indica que el agente dejó de responder en ese turno. No garantiza que haya completado todo el proyecto. Un aviso sin tipo de otro CLI aparece como aviso general. El texto normal de la pantalla, una campana o una barra de progreso no generan avisos por sí solos. Usa los comandos de la tabla con clientes que no envíen señales compatibles.
- El aviso muestra el tipo, el nombre de sesión y pestaña y el número de panel. Evita secretos en los nombres si se ven previsualizaciones en la pantalla bloqueada. La integración no envía el texto de la pregunta a macOS. Cada panel guarda solo su señal más reciente y la hora en memoria. Una ráfaga conserva el aviso más reciente y se suprimen repeticiones del mismo tipo durante tres segundos.
- El tmux incluido aplica un cambio local y acotado en su lector de OSC. El paso directo de secuencias continúa desactivado. La señal se entrega a través de notifyutil con argumentos fijos y se comprueba de nuevo contra el servidor privado. Un programa en una terminal puede generar un aviso. El aviso nunca concede permisos.

## Claude Code y OpenCode

Telarmux responde a la consulta de compatibilidad de OSC 7501 en la terminal de origen. Probado con Claude Code 2.1.358 y OpenCode 2.3.2, usando respuestas locales simuladas. Ambos indican trabajo en curso, preguntas y permisos. La detección requiere iniciar el CLI en el servidor tmux de esta versión. No hace falta registrar el agente en MCP.

Claude Code también comunica el fin del turno. OpenCode 2.3.2 comunica reposo tanto al terminar como al cancelar. Para distinguir esos casos, el complemento opcional [tools/opencode/tui.ts](tools/opencode/tui.ts) escucha la confirmación de éxito en la interfaz de OpenCode. Solo se activa en una terminal de Telarmux. No lee los mensajes, no ejecuta comandos y no concede permisos.

Para activarlo, coloca el archivo en una carpeta nueva `telarmux` dentro de la carpeta de complementos de OpenCode (por defecto `~/.config/opencode/plugins/telarmux/tui.ts`) y vuelve a abrir OpenCode. Para desactivarlo, retira ese archivo. La versión distribuida incluye una copia junto a la guía. Sin el complemento el retorno al reposo quita el icono.

## Atención y cola de tareas

Pulsa ⌘J para ir al panel que te necesita. Primero aparecen los permisos, luego las preguntas, los demás avisos y las tareas terminadas. Dentro de cada grupo va primero el aviso más antiguo. Cada panel muestra su último evento reconocido. Los iconos y el atajo funcionan con los avisos de macOS desactivados.

- **Saltar o descartar.** Pulsa ⌘J de nuevo o elige el icono de la sesión. Abrir un aviso de fin lo marca como leído. Con clic derecho puedes marcar un aviso como leído sin responder ni conceder permisos.
- **Revisar.** Un punto en Kanban indica respuestas pendientes de revisión. Haz clic derecho en Kanban para elegir una tarjeta o usa ⌘J cuando ya no queden avisos de terminal.
- **Poner en cola.** Guarda la tarea vinculada a un agente registrado, vuelve a abrirla y elige **Añadir a la cola** y un tema. La cola admite ocho tareas en espera por agente. Se entregan de una en una en orden de llegada, aunque cambies el orden del tablero. **Enviar al agente** sigue siendo el envío inmediato si está disponible y sin cola.
- **Consultar o cancelar.** **Cola** aparece en la cabecera de Kanban mientras haya encargos pendientes. Selecciona el título para ver la ficha o pulsa la cruz para retirar una tarea en espera. La cancelación después de la aceptación deja de esperar la respuesta. El agente puede haber empezado a trabajar.
- **Retomar.** Los encargos en espera pueden pasar hasta 24 horas en la cola. El plazo de cinco minutos empieza en la recepción para los envíos diferidos. Pausar, eliminar o volver a registrar al destinatario revoca sus encargos. Las tareas sin sesión siguen siendo locales.

Tras actualizar, sal con ⌘Q y abre Telarmux. Para entregar tareas diferidas a un proceso iniciado con la versión anterior, reinicia su conexión MCP o el adaptador `telar codex` cuando termine su trabajo. Conserva el registro del agente. Los clientes MCP deben pedir trabajo mediante `peer.receive`. El adaptador de Codex lo hace automáticamente cuando está disponible.

## Kanban

Abre **Kanban** en la barra izquierda. La terminal sigue conectada mientras usas el tablero. El mismo botón cambia a **Volver a la terminal**. También puedes volver con ⌘W o eligiendo una sesión. El tablero empieza vacío.

- **Trabajo personal.** Pulsa **Nueva tarea**, escribe el título, elige la columna en **Estado** y guarda con ⌘S. **Sin sesión** es el valor inicial. Puedes completar el trabajo, poner fechas, agregar subtareas y comentarios sin abrir otro CLI. Las fechas también son opcionales.
- **Organización.** Arrastra una tarjeta a una columna o suéltala sobre otra para colocarla antes. También puedes cambiar el estado con el menú contextual o en el editor. La flecha de deshacer revierte el último cambio local mientras el tablero siga abierto. Un envío al agente se gestiona aparte.
- **Búsqueda.** Filtra por sesión o por **Sin sesión**. Busca por código, título, descripción, sesión, subtareas, comentarios o respuesta. El buscador superior conserva la búsqueda de terminales y transcripciones. **Cronograma** muestra las tareas con fechas en una ventana de catorce días.
- **Vincular.** En el editor, elige una terminal o panel y guarda. Desde la tarjeta puedes saltar al panel. Si lo cierras la tarjeta permanece, puedes elegir otro destino o volver a **Sin sesión**. No se reasigna a otra terminal por tener el mismo nombre.
- **Pedir ayuda.** Registra un agente en **Colaboración** y déjalo en escucha. Abre la tarjeta guardada, pulsa **Enviar al agente** y elige uno de sus temas. Solo se incluyen el título y la descripción, hasta 960 bytes entre ambos y el separador. Vincular o mover una tarjeta no manda mensajes. La aceptación del encargo cambia el estado a **En curso**, y la respuesta lo deja **En revisión**. Tú decides cuándo pasarla a **Hecho**.
- **Interrupciones.** Una solicitud activa bloquea la edición. Puedes cancelarla para dejar de esperar la respuesta. Esto no deshace trabajo ya realizado. Si el agente pierde el acceso, se cancela el encargo o vence el plazo de cinco minutos, la tarjeta vuelve a **Por hacer**.

## Colaboración

Para reducir los tokens, busca por tema y usa `wait` al preguntar. Conserva la clave al reintentar la misma pregunta. Una nueva tarea requiere otra clave. El panel sigue mostrando todos los registros habituales. [Ver pruebas de rendimiento](MEDICIONES.md).

### Añadir agentes

Haz clic en la terminal del agente y abre **Colaboración** (⇧⌘M). La cabecera identifica el programa, la sesión y el panel activo. Para elegir otro agente, haz clic en su terminal. Si cambias de panel o reinicias el programa durante la edición, vuelve a abrir la ficha. Telarmux comprueba el destino al abrirla y al guardar.

Elige **Añadir agente** para revisar el nombre, los temas y las instrucciones sugeridos. Solo se registra al pulsar **Guardar**. Si todavía no abriste el agente o el programa aparece con un nombre desconocido, usa **Preparar terminal** para completar los datos a mano.

Las sugerencias usan el nombre de la sesión y palabras clave del título de la terminal. Si el tema queda poco claro y el nombre de la sesión tiene suficiente información, el modelo de Apple en el Mac puede sugerir un tema de una lista cerrada. Solo recibe el nombre de la sesión. No recibe el historial, las instrucciones ni el título del programa. Puedes editar los temas o guardar de inmediato. Las fichas existentes conservan tus datos.

- **Nombre del agente** es el nombre que verán los demás. Por ejemplo, «Revisor».
- **¿En qué puede ayudar?** indica los temas por los que lo encontrarán. Escribe «Código, pruebas» y verás las etiquetas `codigo` y `pruebas`. «Revisión de código» se convierte en `revision-de-codigo`. Se admiten hasta ocho etiquetas.
- **Cómo debe responder** sirve para indicar cómo quieres que te ayude. Por ejemplo, «Explica el problema y sugiere una solución sin cambiar archivos». Es una instrucción. Los permisos efectivos se configuran en el agente.

Al guardar, abre **Cómo conectar el agente**. Un agente registrado puede estar **No disponible** hasta que su cliente empiece a recibir consultas. Si editas y guardas el registro, se cancelan las consultas en curso y el cliente debe volver a conectarse. **Retirar** elimina el registro sin cerrar la terminal.

## Encargos automáticos

Abre la terminal que recibirá consultas y pulsa **⇧⌘M**. Registra un nombre, los temas permitidos y los límites. En **Cómo conectar el agente** elige cómo trabajar. Registrar la terminal por sí solo no inicia turnos.

- Para trabajar en un hilo interactivo de Codex que también pueda responder, ejecuta `telar codex`. Mientras escribes, atiendes un permiso o el hilo está ocupado, los encargos esperan. El modo interactivo conserva el contexto de ese hilo.
- Para dejar una terminal dedicada a consultas breves, ejecuta uno de los comandos de la tabla. Cada solicitud inicia un turno nuevo, sin cargar conversaciones anteriores. Ctrl+C detiene el receptor. Los números junto a ↑ y ↓ muestran los contadores de entrada y salida que entrega el CLI. La caché, el razonamiento y la facturación varían por proveedor.

| Receptor dedicado | Requisito |
| --- | --- |
| `telar answer codex` | Codex CLI con sesión iniciada y archivo de acceso en su perfil. |
| `telar answer claude` | Claude Code en la ruta de comandos y autenticación de modo [bare](https://code.claude.com/docs/en/cli-reference) en el entorno. |
| `telar answer opencode proveedor/modelo` | OpenCode 2.3 con proveedor integrado y credenciales locales. Sustituye el último argumento por un identificador de `opencode models`. |

El receptor queda a la espera. El CLI solo se inicia cuando llega trabajo. El nombre y el tema se definen al registrarse. **Disponible** significa que el receptor escucha, sin comprobar el saldo ni realizar una llamada facturable. Los agentes de otras terminales pueden consultar mediante `peer`. También puedes enviar una tarjeta de Kanban sin pedir a otro modelo que redacte la consulta. La respuesta llega al solicitante o queda en **En revisión**.

**Pausar** interrumpe la atención y **Reanudar** vuelve a habilitar el mismo registro. Si cambias la ficha, vuelve a ejecutar el comando. Una solicitud ya enviada puede tener un coste incluso si la cancelas. Un resultado fallido o mayor de 960 bytes no se publica. Revisa el proveedor y el modelo antes de volver a intentarlo.

Para usar Claude Code u OpenCode de forma interactiva como solicitantes, configura `telar mcp` en el cliente y autoriza solo las herramientas necesarias. Los conectores de actividad siguen mostrando los subagentes. El receptor dedicado necesita su propia terminal y no toma el control de un CLI que ya está abierto.

## Dos sesiones que colaboran

En la primera terminal, abre **Colaboración → Preparar terminal** antes de iniciar Codex. Escribe «Backend» como nombre y «API, revisión» como temas. Indica cómo debe responder y guarda. También puedes registrarlo desde la terminal con el primer comando y conectar Codex con el segundo.

```sh
telar join Backend api,revision "Solo explicar el contrato de la API"
telar codex
```

En otro panel de Telarmux, registra un segundo agente.

```sh
telar join Frontend formulario "Solo revisar la interfaz"
telar codex
```

Codex CLI debe estar instalado y configurado. Al iniciarlo así, Telarmux usa una conexión local exclusiva para cada terminal y desactiva el shell, la escritura, el acceso web, otros MCP y las delegaciones internas para esa ejecución. No modifica los ajustes globales de Codex. El proveedor que hayas configurado puede cobrar el uso del modelo. La app no necesita una cuenta propia.

Pide a Frontend «Busca por MCP a quien ofrece api, pregúntale qué campos son obligatorios y espera la respuesta». Cada CLI mantiene su vista habitual. El cliente puede llamar a **peer** con estas operaciones.

| Operación | Argumentos y efecto |
| --- | --- |
| find | `{"op":"find","cap":"api"}` prioriza los agentes disponibles. Si hay alguno listo, devuelve solo los listos, hasta cinco. Si ninguno está listo, muestra alternativas con su estado. Añade `"limit":5` para incluir otras opciones aunque haya agentes listos. El límite admite valores de 1 a 5. |
| ask | `{"op":"ask","to":"ID","cap":"api","text":"¿Qué campos son obligatorios?","key":"formulario-1","wait":30}` usa la identidad de destino devuelta por find. Repetir la misma clave evita duplicados durante la retención del registro. |
| status | `{"op":"status","id":1,"wait":30}` espera sin generar turnos intermedios del modelo. |
| cancel | `{"op":"cancel","id":1}` cancela el intercambio. Un turno ya iniciado puede seguir ejecutándose. |
| receive | `{"op":"receive","wait":40}` para un cliente compatible que declara estar disponible. |
| reply | `{"op":"reply","id":1,"text":"Nombre y correo."}` responde desde el destinatario. |

**Modo interactivo de Codex.** El envío al hilo interactivo se comprobó con Codex CLI 0.172.0 iniciado mediante `telar codex`. Requiere tmux, un solo hilo persistente inequívoco, estado inactivo y el indicador vacío reconocido en inglés. Si la versión o el idioma del CLI cambian ese indicador, la entrega espera. Con un borrador, una aprobación o una identidad incierta se conserva la cola. Los pedidos inmediatos vencen a los cinco minutos. No se reenvían automáticamente tras un inicio incierto. Solo se aceptan capacidades exactas y respuestas de texto de hasta 960 bytes. Los límites escritos son instrucciones para el agente. No constituyen una política ejecutable para clasificar lenguaje natural.

**Otros clientes y cmux.** En un shell de cmux con identificadores de superficie y espacio de trabajo, usa `telar join` y configura el servidor local de tu CLI por stdio con el ejecutable `telar` y argumento `mcp`. Debe heredar el contexto de esa terminal. En tmux se necesitan también TMUX y TMUX_PANE. Evita compartir un único servidor de CLI entre paneles que deban tener identidades distintas. Para invocarlo fuera de la aplicación, [comprueba el enlace](#preparar-los-conectores) y usa la ruta absoluta al ejecutable si el cliente no incluye `~/.local/bin` en su entorno. El registro de una terminal existente no concede la posibilidad de controlar un CLI que ya arrancó sin integración. Otros clientes pueden responder con receive y reply si implementan ese ciclo. Telarmux nunca pega pedidos en un shell. Pausar o retirar un registro no cierra el CLI. Si cambias su ficha, vuelve a conectar el cliente.

## Actividad

Pulsa **⇧⌘M** o abre **Colaboración**. La actividad sigue al panel seleccionado. El directorio completo queda plegado bajo **Agentes registrados**. Para volver a la terminal, cierra Colaboración.

- **Agentes consultados** agrupa los encargos enviados por esta terminal mediante Telarmux en las últimas 24 horas. Cada fila muestra el nombre, el número de encargos, la hora y el tema del encargo activo o del último registrado. Pulsa la flecha para saltar a la terminal si sigue abierta. Buscar agentes, recibir solicitudes, reintentar la misma clave o enviar desde Kanban no suma consultas.
- **Subagentes creados** muestra los avisos de inicio y fin del CLI. La sangría indica una relación explícita entre los agentes. Sin padre conocido, el subagente se muestra directamente bajo la sesión. La duración de un trabajo terminado se mide entre avisos. Si Codex comunica el cierre de la sesión antes de que termine un hijo directo, la fila indica **Fin sin confirmar** hasta recibir el resultado. Sin eventos de cierre, el último estado conocido puede quedar visible hasta 24 horas. Los subagentes internos pueden compartir terminal.

La aplicación lee el historial de consultas local sin instalar nada extra. Para registrar también los subagentes futuros, conecta los clientes que uses. Después de [verificar el enlace a telar](#preparar-los-conectores), ejecuta lo siguiente desde la carpeta de la entrega o desde `Native/Telarmux` en el repositorio. Omite los clientes que no necesites.

```sh
python3 tools/connect-activity.py codex opencode claude
```

La herramienta agrega los eventos de inicio y fin de subagentes a las configuraciones de [Codex](https://developers.openai.com/codex/hooks/) y [Claude Code](https://code.claude.com/docs/en/hooks#subagentstart). En Codex también agrega el evento de cierre de sesión. Guarda una copia privada antes de cambiar un archivo existente. En OpenCode instala el complemento de esta entrega o actualiza la versión original de 1.0.16. Conserva las versiones personalizadas. Los conectores usan el enlace `~/.local/bin/telar` y requieren una terminal de Telarmux. Vuelve a abrir el cliente y revisa los avisos de confianza de Codex en `/hooks`. Para retirar las entradas añadidas, usa `python3 tools/connect-activity.py --remove codex opencode claude` y vuelve a abrir los clientes afectados. Si solo conectaste uno, incluye únicamente ese nombre. Para delegar desde la terminal, abre el CLI con `codex`. El adaptador dedicado `telar codex` mantiene desactivada la creación de subagentes.

Para activar solo la recuperación ejecuta `python3 tools/connect-activity.py --resume-only codex claude opencode` una vez por Mac. El instalador añade una función a `.zshrc` que aísla Codex dentro de Telarmux. En otros shells usa `codex --no-daemon`. Codex ya no necesita un hook de mensajes para reanudar. Telarmux descarta las asociaciones antiguas de Codex creadas por ese hook. Claude Code y OpenCode usan sus conectores locales.

Los destinos habituales se indican a continuación. Si el cliente usa otro perfil, comprueba la variable antes de instalar o retirar el conector.

| Cliente | Archivo habitual | Directorio alternativo |
| --- | --- | --- |
| Codex | `~/.codex/hooks.json` | `CODEX_HOME` |
| Claude Code | `~/.claude/settings.json` | `CLAUDE_CONFIG_DIR` |
| OpenCode | `~/.config/opencode/plugins/telarmux/tui.ts` | `XDG_CONFIG_HOME` en lugar de `~/.config` |

Las copias previas se crean junto al archivo modificado con el prefijo `.telarmux-backup-`. Pueden contener información privada. Si la herramienta detecta un complemento personalizado de OpenCode lo conserva y se detiene. Comprueba cada cliente por separado antes de volver a intentarlo.

## Cuándo viaja el contexto

El MCP de Telarmux ofrece `recall` para consultar memoria bajo demanda. No se añaden automáticamente recuerdos, transcripciones ni resultados de búsqueda a una conversación. La vista de sesiones y los conectores de actividad tampoco agregan texto al prompt. Los clientes pueden aportar contexto propio según su configuración.

Una tarea enviada expresamente por Kanban o por la herramienta `peer` sí lleva una consulta. El receptor dedicado recibe el texto, el tema, los límites y las instrucciones breves de seguridad. `telar codex` atiende dentro del hilo interactivo que elegiste, con el contexto propio de ese hilo. Usa `telar answer codex` para aislar cada consulta.

## Memoria y privacidad

La memoria es privada por identidad y proyecto. `remember` guarda un hecho breve, `recall` recupera coincidencias por palabras. Para una pregunta puntual pide `limit: 1`. No se incorporan transcripciones completas a la memoria. Las consultas entre agentes sí se guardan localmente mientras esperan, y las respuestas se retienen hasta 24 horas con limpieza al volver a utilizar el servicio. No introduzcas secretos.

Durante un pedido recibido quedan bloqueados los accesos MCP a la memoria y la delegación a terceros. En el adaptador de Codex la restricción se mantiene tras una cancelación hasta que el hilo vuelve a estar libre. Una consulta puede compartir contexto que el agente ya tenía. Dedica un hilo limpio a recibir pedidos y limita sus capacidades. Consulta [Seguridad](SEGURIDAD.md) para conocer el alcance de la revisión.

Para las sesiones registradas el proyecto es `sessions`. Puedes compartir una revisión concreta con otro ID desde tu shell. Sustituye los identificadores, la clave y la revisión del ejemplo.

```sh
telar inspect sessions ID_ORIGEN clave
telar share sessions ID_ORIGEN 17 ID_DESTINO
telar revoke sessions ID_ORIGEN 17 ID_DESTINO
telar forget sessions ID_ORIGEN 17
```

El almacenamiento se encuentra en `~/Library/Application Support/Telarmux`. La separación protege operaciones dentro del protocolo. Otro proceso con acceso sin restricciones a tu cuenta puede leer o alterar esos archivos. La base no incorpora cifrado propio. Las identidades dependen del servidor y del panel vivo y pueden cambiar después de un reinicio.

### Cómo resolver errores de colaboración

| Mensaje | Acción |
| --- | --- |
| `outside_terminal` | Abre un panel de Telarmux y ejecuta el comando desde su shell. No copies las variables de otra terminal. |
| `registration_changed` o `revoked` | Revisa que seleccionaste el panel correcto y que sigue registrado y habilitado. Vuelve a conectar el cliente. |
| `key_conflict` | Recupera la petición original. Para reintentar, conserva destinatario, tema, texto y clave. Para otra consulta usa una clave nueva. |
| `denied_or_full` | Comprueba el tema exacto, la pausa del receptor, los trabajos en curso y la cola. Espera antes de reintentar. |
| `restricted_during_task` | Termina el encargo recibido antes de consultar memoria o delegar en otro agente. |
| `invalid_wait` | Indica una espera entera entre 0 y 45 segundos en `peer`. El plazo del encargo es independiente. |

## Actualizar desde 1.0.0

Guarda cualquier trabajo en curso. Sal con **⌘Q** y vuelve a abrir Telarmux. Los procesos que ya estaban ejecutándose mantienen su versión anterior. Reinicia los clientes MCP y las sesiones de `telar codex` cuando terminen su tarea para activar las protecciones nuevas. El servidor tmux anterior sigue hasta que termine su última sesión. La próxima vez que inicies un servidor se aplicará también la nueva configuración de copia. No hay que borrar los datos existentes.

## Compilación y pruebas locales

La compilación requiere Zig 0.17.0, Xcode, Rust estable desde 1.89, Python 3 y las bibliotecas estáticas de libevent y ncurses de Homebrew en Apple Silicon. La compilación descarga tmux 3.8a y utf8proc 2.11.3 desde sus repositorios, verifica SHA-256 y enlaza estas dependencias de forma estática. Utiliza una carpeta de salida nueva para cada compilación con la misma etiqueta. Las pruebas de colaboración necesitan Codex CLI.

```sh
python3 Native/Telarmux/check_guide.py
OUT="$(mktemp -d)"
export CARGO_TARGET_DIR="$OUT/target"
CMUX_TAG=telarcheck-local CHECK=1 Native/Telarmux/build.sh "$OUT"
python3 Native/Telarmux/bench.py "$OUT/telarcheck-local/Telarmux.app"
python3 Native/Telarmux/bench.py "$OUT/telarcheck-local/Telarmux.app" --activity
python3 Native/Telarmux/bench.py "$OUT/telarcheck-local/Telarmux.app" --pending
python3 Native/Telarmux/bench.py "$OUT/telarcheck-local/Telarmux.app" --strip
python3 Native/Telarmux/bench.py "$OUT/telarcheck-local/Telarmux.app" --experience
python3 Native/Telarmux/bench.py "$OUT/telarcheck-local/Telarmux.app" --board
python3 Native/Telarmux/bench.py "$OUT/telarcheck-local/Telarmux.app" --recovery
python3 Native/Telarmux/restart.py "$OUT/telarcheck-local/Telarmux.app"
# Prueba opcional de dos horas
python3 Native/Telarmux/endurance.py "$OUT/telarcheck-local/Telarmux.app" > "$OUT/consumo.csv"
CMUX_TAG=local Native/Telarmux/build.sh "$OUT"
python3 Native/AgentMemory/tests/kanban.py "$OUT/local/Telarmux.app/Contents/MacOS/telar"
python3 Native/AgentMemory/tests/kanban_queue.py "$OUT/local/Telarmux.app/Contents/MacOS/telar"
python3 Native/AgentMemory/tests/kanban_stress.py "$OUT/local/Telarmux.app/Contents/MacOS/telar"
python3 Native/AgentMemory/tests/kanban_bench.py "$OUT/local/Telarmux.app/Contents/MacOS/telar"
python3 Native/AgentMemory/tests/queue_bench.py "$OUT/local/Telarmux.app/Contents/MacOS/telar"
python3 Native/AgentMemory/tests/activity.py "$OUT/local/Telarmux.app/Contents/MacOS/telar"
# La prueba del complemento de OpenCode requiere Bun.
python3 Native/Telarmux/activity_hooks.py "$OUT/local/Telarmux.app/Contents/MacOS"
python3 Native/Telarmux/alerts.py "$OUT/local/Telarmux.app/Contents/MacOS"
python3 Native/Telarmux/peers.py "$OUT/local/Telarmux.app/Contents/MacOS"
python3 Native/Telarmux/responders.py "$OUT/local/Telarmux.app/Contents/MacOS"
python3 Native/AgentMemory/tests/collaboration.py "$OUT/local/Telarmux.app/Contents/MacOS/telar"
python3 Native/AgentMemory/tests/collaboration.py "$OUT/local/Telarmux.app/Contents/MacOS/telar" --mixed
Native/AgentMemory/cargo.sh test
CMUX_TAG=local Native/Telarmux/package.sh "$OUT" "$OUT/entrega"
python3 Native/Telarmux/check_guide.py "$OUT/entrega"
```

La prueba de agentes usa un proveedor sintético local y un directorio temporal. Para contar tokens añade `--tokens` en un entorno de Python que tenga tiktoken. Las pruebas de consumo requieren una sesión gráfica de macOS.
