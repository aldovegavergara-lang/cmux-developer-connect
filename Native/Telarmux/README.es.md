# Telarmux para Mac

Estas fuentes generan **1.3.1** (compilación 31). El instalador 1.1.6 carece de las últimas actualizaciones de dependencias.

[**Descargar Telarmux 1.1.6 para Apple Silicon**](https://github.com/aldovegavergara-lang/telarmux/releases/download/telarmux-v1.1.6/Telarmux-1.1.6-arm64.dmg) · [SHA-256](https://github.com/aldovegavergara-lang/telarmux/releases/download/telarmux-v1.1.6/Telarmux-1.1.6-arm64.dmg.sha256)

[English](README.md) · La galería muestra la interfaz en inglés. Para elegir el idioma de Telarmux usa **Ajustes del Sistema → General → Idioma y región → Aplicaciones**.

Trabaja en varias terminales, deja a tus agentes en segundo plano y vuelve al panel que pide tu atención. Telarmux usa Ghostty para mostrar la terminal y tmux para conservar las sesiones. Funciona en Mac con Apple Silicon y macOS 26.

[Instalar o actualizar](REFERENCIA.md#instalar-y-actualizar) · [Atajos](#atajos-de-uso-diario) · [Buscar](#buscar-sin-perder-el-hilo) · [Atención](#trabajar-con-la-ventana-oculta) · [Kanban](#organizar-tareas) · [Agentes](#conectar-un-agente) · [Problemas frecuentes](#si-algo-no-funciona) · [Referencia técnica](REFERENCIA.md)

![Telarmux con dos grupos de sesiones, dos pestañas y una terminal activa](guide/terminal.png)

Las capturas usan una tienda ficticia en un perfil aislado. El ejemplo ejecuta seis comprobaciones locales sobre un catálogo de productos. Los mensajes y estados de prueba sirven para mostrar los controles. Para recorrer las 11 capturas sin conexión, abre [guide/index.html](guide/index.html) desde la carpeta de la entrega o del repositorio. Usa las flechas para avanzar y haz clic para ampliar.

## Por dónde empezar

| Quiero… | Primer paso | Cómo sé que funciona |
| --- | --- | --- |
| Trabajar sin agentes | [Abre dos terminales](#empezar-con-dos-terminales) y ejecuta `pwd` en cada una. | Al cambiar de sesión vuelves a la última pestaña que seleccionaste. |
| Vigilar el trabajo desde otra app | [Muestra solo las sesiones](#trabajar-con-la-ventana-oculta). | La tira conserva las iniciales y los avisos. Un clic recupera la terminal. |
| Hacer una lista personal | [Crea una tarjeta](#organizar-tareas) y deja **Sin sesión**. | Puedes moverla hasta **Hecho** sin enviar nada a un modelo. |
| Pedir una revisión puntual | [Registra el panel](#conectar-un-agente) y activa un receptor. | Aparece **Disponible**. La respuesta a la tarjeta queda **En revisión**. |
| Conectar dos CLI | [Prueba Backend y Frontend](REFERENCIA.md#dos-sesiones-que-colaboran). | En **Colaboración** del solicitante aparece el agente consultado. |

Un **proyecto** agrupa sesiones en la barra izquierda. Una **sesión** reúne pestañas. Cada **pestaña** puede mostrar varios **paneles** a la vez. El agente se registra en un panel concreto. El nombre del proyecto en pantalla no define quién puede leer la memoria de un agente.

## Una sola barra

Las pestañas, la lupa y Colaboración comparten una fila. Deja el puntero sobre un icono para ver el nombre y su atajo. Puedes hacer clic de inmediato. La cruz cierra la pestaña activa. Para cerrar otra, haz clic derecho sobre su nombre.

El **+** de abajo a la izquierda crea una sesión en el proyecto actual. Haz clic derecho en el mismo botón para elegir otro proyecto. La carpeta crea grupos y el engranaje abre **Ajustes**. En la barra compacta el engranaje queda debajo del **+**.

## Empezar con dos terminales

1. Abre **Telarmux**. Si es tu primera vez, sigue la [instalación desde la imagen de disco](REFERENCIA.md#instalar-y-actualizar) o [compila desde el código](REFERENCIA.md#compilación-y-pruebas-locales).
2. Escribe en la primera terminal. Con **⌘N**, crea una sesión llamada **Inventario**. La sesión nueva aparece al principio de su proyecto. Puedes cambiar el orden arrastrando las sesiones. Confirma con **Enter** o cancela con **Esc**.
3. Pulsa **⌘T** para añadir una pestaña a esa sesión, o **⌘D** si prefieres ver dos paneles al mismo tiempo. El menú contextual de un panel abre su carpeta en Finder.
4. Usa **⌘,** para cambiar juntos los colores de la ventana y de la terminal. En la [vista clara](guide/light.png) el azul identifica la selección.

<details>
<summary>Ver la creación de una sesión en la barra lateral</summary>

![Editor de nombre integrado en el proyecto Storefront](guide/session.png)

</details>

## Atajos de uso diario

| Acción | Teclas |
| --- | --- |
| Crear sesión o pestaña | **⌘N** o **⌘T** |
| Ir a una pestaña | **⌘1** a **⌘9** |
| Dividir a la derecha o abajo | **⌘D** o **⇧⌘D** |
| Pasar al siguiente panel | **⌘]** |
| Buscar sesiones, títulos o salida | **⌘K** |
| Ir al siguiente aviso o revisión | **⌘J** |
| Alternar la barra compacta y la completa | **⌘B** |
| Abrir Colaboración o Ajustes | **⇧⌘M** o **⌘,** |
| Guardar la tarjeta que estás editando | **⌘S** |
| Volver desde Kanban o cerrar un panel desde la terminal | **⌘W** |
| Salir de la aplicación y dejar los procesos en tmux | **⌘Q** |

En una ventana estrecha, Kanban y Colaboración pueden reducir la barra automáticamente. Pulsa **⌘B** o el botón de barra lateral para volver a la lista completa con el foco en la terminal. Para dejar solo la tira flotante usa **Ventana → Mostrar solo sesiones**.

## Buscar sin perder el hilo

Pulsa **⌘K** y escribe una parte del nombre o de la salida de un comando. Puedes omitir las tildes. En el ejemplo, «inventory» encuentra una sesión y una línea de terminal.

![El buscador separa la sesión Inventory de una coincidencia en el historial](guide/search.png)

- **↑ ↓** recorren los resultados. **Enter** abre la sesión o selecciona la línea del historial. Pulsa **q** para volver a escribir en la terminal.
- **Esc** cierra el buscador. Si estabas en Kanban, conservas la vista y el borrador de la tarjeta.
- La búsqueda se hace en el Mac y cubre la pantalla y hasta 5.000 filas conservadas por panel. Los programas interactivos pueden usar una pantalla alternativa sin historial recuperable.

## Trabajar con la ventana oculta

**⌘B** reduce la barra a iniciales y mantiene la terminal a la vista. [Ver la barra compacta](guide/compact.png).

Para trabajar en otra aplicación, selecciona **Ventana → Mostrar solo sesiones** o pulsa el segundo botón de la parte superior izquierda. Arrastra la tira por el asa superior. Las flechas restauran la ventana. Las iniciales muestran los avisos de cada sesión.

| Tira flotante | Estados por sesión |
| --- | --- |
| <img src="guide/strip.png" width="54" alt="Siete sesiones en una tira de 54 puntos"> | <img src="guide/compact.png" width="352" alt="Avisos de permisos y preguntas"> |

En el ejemplo, pulsa **Pa** para volver al panel de Payments. La mano indica que el agente espera permiso. Al abrir la sesión sigues teniendo que decidir si lo concedes.

| Señal | Significado |
| --- | --- |
| Engranajes | El cliente está trabajando. |
| Mano | Necesita permiso para continuar. |
| Burbuja con interrogación | Espera una respuesta. |
| Triángulo | Hay otro aviso que revisar. |
| Visto verde | El cliente comunicó el fin de la tarea. |
| Sin símbolo | La sesión está en reposo o el cliente no informó de su estado. |

**⌘J** recorre primero los permisos, luego las preguntas, los demás avisos y las tareas terminadas. Haz clic derecho en la sesión y elige **Marcar como leído** para descartar solo ese aviso. [Configurar las notificaciones de macOS](REFERENCIA.md#avisos-nativos).

## Reanudar una conversación

Configura los conectores una vez por usuario y Mac. Abre una terminal nueva de Telarmux. En zsh escribe `codex` como siempre. En otros shells usa `codex --no-daemon`. Cada pestaña recuerda su última conversación principal compatible. Codex ya no requiere un hook de mensajes para reanudar.

Al abrir la app, una sesión de tmux que siga viva conserva sus procesos. Tras reiniciar el Mac, la flecha naranja indica que hay una conversación recuperable. Elige su pestaña y acerca el puntero a **Reanudar** para comprobar la identidad y la última actividad. Solo ese botón abre el CLI. Se usa un panel ampliado para conservar el texto sin enviar de la terminal original.

## Consultar automatizaciones

Abre **Ventana → Automatizaciones**. Elige **Activas** o **En pausa** y despliega una fila para ver horario, última ejecución y registros disponibles. Las instrucciones y los resúmenes se leen al desplegarlos. La flecha circular actualiza la lista.

![Detalle de una automatización junto a la terminal](guide/automations.png)

Codex muestra el número de registros conservados y hasta diez recientes. Los seguimientos pueden carecer de historial. «Archivada» y «Pendiente de revisión» describen la revisión. Para editar el horario usa Codex.

OpenCode muestra el contador y el último resultado disponible. **Pausar** y **Reanudar** modifican la programación mediante la CLI de OpenCode. Las próximas ejecuciones pueden consumir tokens. Comprueba el estado en OpenCode si un cambio queda sin confirmar.

En **Otras fuentes** puedes abrir las tareas de ChatGPT o localizar archivos de Claude. Confirma el estado en Claude porque los archivos pueden persistir tras borrar la tarea.

## Organizar tareas

Abre **Kanban → Nueva tarea**, escribe un título, elige la columna en **Estado** y guarda con **⌘S**. El mismo botón lateral de Kanban te lleva de vuelta a la terminal. La opción inicial es **Sin sesión**. Puedes agregar fechas, subtareas y notas sin usar agentes.

![Kanban con tareas personales y tareas vinculadas a las sesiones de la tienda](guide/kanban.png)

- **Trabajo personal.** Arrastra una tarjeta entre columnas. La flecha de deshacer revierte el último cambio local mientras el tablero esté abierto.
- **Trabajo delegado.** Vincula la tarea a un panel con un agente registrado, guarda y vuelve a abrir la tarjeta. Elige **Enviar al agente** o **Añadir a la cola**. Vincular o arrastrar una tarea por sí solo no la envía.
- **Revisión.** La respuesta deja la tarjeta en **En revisión**. Comprueba el resultado y muévela a **Hecho** cuando corresponda.

[Crear una tarea sin sesión](guide/task.png) · [Ver las cuatro columnas a 840 × 465](guide/small.png) · [Límites y cancelación de la cola](REFERENCIA.md#atención-y-cola-de-tareas)

## Conectar un agente

1. Haz clic en el panel que quieres registrar y abre **Colaboración** con **⇧⌘M**. Verifica la sesión bajo **Terminal actual**.
2. Elige **Añadir agente** o **Preparar terminal**. Revisa el nombre, los temas y cómo debe responder. Pulsa **Guardar**.
3. Abre **Cómo conectar el agente**. Para recibir consultas breves en una terminal dedicada, ejecuta uno de estos comandos con el cliente instalado y autenticado.

| Cliente | Comando |
| --- | --- |
| Codex | `telar answer codex` |
| Claude Code | `telar answer claude` |
| OpenCode | `telar answer opencode proveedor/modelo`. Sustituye `proveedor/modelo` por uno de `opencode models`. |

El registro identifica al agente. El comando deja al receptor a la escucha y **Ctrl+C** lo detiene. Cada consulta inicia un turno independiente. Para que Codex atienda desde un hilo interactivo, usa `telar codex`. Ese hilo conserva su propio contexto. [Comparar requisitos y modos](REFERENCIA.md#encargos-automáticos).

![Colaboración muestra el panel 1, sus consultas a API %1 y dos subagentes](guide/agents.png)

**Agentes consultados** muestra a quién pidió ayuda la sesión. **Subagentes creados** muestra las tareas internas que el cliente comunica mediante sus conectores. En este ejemplo, el panel 1 consultó dos veces a API %1 y aparecen dos subagentes simulados. [Activar o retirar conectores](REFERENCIA.md#actividad).

### Qué se comparte y qué consume tokens

El MCP de Telarmux es el canal local de herramientas para los agentes. Las herramientas `remember` y `recall` guardan y recuperan datos concretos. Telarmux no añade automáticamente recuerdos ni transcripciones a cada conversación. Para pedir un solo resultado usa `limit: 1` al consultar la memoria.

Al delegar desde Kanban se envían el título y la descripción, hasta 960 bytes entre ambos y el separador. Los comentarios y subtareas quedan fuera. El receptor también recibe el tema y sus límites. Cada cliente puede aportar instrucciones o historial propios. Un proveedor externo puede cobrar la consulta. Evita incluir secretos. [Memoria y privacidad](REFERENCIA.md#memoria-y-privacidad) · [Seguridad](SEGURIDAD.md).

## De una tarea personal a una revisión

Supón que guardaste «Revisar el texto del formulario» sin sesión. Cuando necesites una segunda opinión, registra un receptor con el tema `revision`. Edita la tarjeta y escribe «El formulario dice “Teléfono obligatorio”, pero el teléfono es opcional. Propón una frase de hasta diez palabras». Vincula el panel del receptor, guarda y vuelve a abrir la tarjeta.

1. Elige **Enviar al agente** si está disponible o **Añadir a la cola** si ya está ocupado. Elige el tema `revision`. El turno puede consumir cuota del proveedor.
2. Al aceptar el encargo, la tarjeta pasa a **En curso**. Puedes seguir escribiendo en otra terminal. Un receptor dedicado recibe el texto de la tarea, sin acceso al formulario de tu proyecto.
3. Cuando llegue la respuesta, abre **Atención** y selecciona la tarjeta **En revisión**. Si la propuesta te sirve, aplícala y marca la tarjeta como **Hecho**.

Si cancelas tras la aceptación, el modelo podría seguir trabajando. [Consulta los plazos, la cola y las cancelaciones](REFERENCIA.md#atención-y-cola-de-tareas).

## Si algo no funciona

| Síntoma | Qué comprobar |
| --- | --- |
| El shell no encuentra `telar` | Abre un panel nuevo y comprueba `command -v telar`. Revisa el [enlace para conectores](REFERENCIA.md#preparar-los-conectores) si falla desde otro cliente. |
| El agente aparece como «No disponible» | Verifica que estás en el panel registrado. Inicia su receptor y revisa la autenticación. Si editaste la ficha, vuelve a conectar el cliente. |
| No aparece un estado | En una terminal de prueba ejecuta `telar notify question`. Si aparece la burbuja, el panel recibe eventos. Ejecuta `telar notify idle` y comprueba si el CLI emite señales compatibles. |
| Veo el icono pero no llega el aviso de macOS | Comprueba **Ajustes → Avisos de macOS**, el permiso de notificaciones del sistema y el modo de concentración. |
| El icono funciona pero faltan subagentes | Comprueba los [conectores de actividad](REFERENCIA.md#actividad) y reinicia el cliente cuando termine su trabajo. |
| Al volver aparece una consola nueva | Si tmux sigue activo, ⌘Q conserva sus procesos. Si termina el servidor o se reinicia el Mac, se recupera la organización y se abre una consola nueva. [Recuperar una sesión](REFERENCIA.md#recuperar-una-sesión). |

[Referencia y atajos](REFERENCIA.md) · [Resultados de las pruebas](MEDICIONES.md) · [Reproducir las verificaciones](REFERENCIA.md#compilación-y-pruebas-locales)
