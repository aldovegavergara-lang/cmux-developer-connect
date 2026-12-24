# Telarmux · Terminales y colaboración entre sesiones

Requisitos originales del 24 de diciembre de 2026. La [guía de la implementación](../Native/Telarmux/README.md) y las [pruebas realizadas](../Native/Telarmux/MEDICIONES.md) describen el alcance comprobado.

**Objetivo.** Encontrar una terminal en la barra izquierda, trabajar en ella y permitir que un agente pida ayuda a otra sesión de cmux sin copiar mensajes a mano.

## Lo que debe quedar

| ID | Requisito confirmado | Cómo se comprueba |
| --- | --- | --- |
| R1 | Conservar la barra izquierda con sus grupos de espacios de trabajo. | Puedo crear, renombrar, plegar y ordenar grupos, mover espacios entre ellos y recuperar la organización al volver a abrir. |
| R2 | Conservar la gestión de terminales. | Puedo abrir, cambiar, renombrar, dividir, redimensionar, mover y cerrar pestañas y paneles. Siguen funcionando los atajos, el foco, la búsqueda, el historial y el pegado. |
| R3 | Poder elegir cuáles de mis sesiones de cmux participan, incluidas las ya abiertas. | Puedo registrar, pausar o retirar una sesión concreta sin perder su conversación ni cerrar su terminal. Una sesión de otra aplicación queda fuera. |
| R4 | Cada sesión publica qué puede hacer y cuáles son sus límites. | Otra sesión registrada encuentra ayuda por capacidad, ve los límites y distingue dos sesiones del mismo proveedor. |
| R5 | Las sesiones pueden pedirse trabajo entre sí y recibir resultados. | A le pide algo a B y recibe la respuesta en el mismo hilo. En otra solicitud B puede pedirle ayuda a A. |
| R6 | La destinataria atiende automáticamente si está disponible y la tarea cabe en sus permisos. | La solicitud inicia un turno en la sesión correcta y devuelve un resultado sin que el usuario tenga que escribir, cambiar de pestaña ni aprobar de nuevo una acción ya autorizada. |
| R7 | Cada sesión se usa en su terminal real. Se conservan las ventanas, los menús y los grupos de cmux. | El agente mantiene su interfaz de línea de comandos (CLI), su contexto, sus atajos y su historial. La petición entra en la terminal destinataria y el resultado vuelve al agente de origen sin abrir un chat, cambiar el foco ni exigir un paso visual. |
| R8 | Reconocer que en un panel corre un agente, independientemente del CLI. | Un CLI nuevo puede identificarse y publicar capacidades sin modificar la aplicación ni pertenecer a una lista cerrada. Cuando se use tmux, dos paneles de una misma ventana pueden anunciar agentes distintos. |
| R9 | Buscar por nombre de sesión o contenido de la transcripción desde arriba. | Con ⌘K puedo filtrar por sesiones o transcripciones, moverme con flechas y abrir la coincidencia exacta con Enter. Funciona aunque el grupo esté plegado. |
| R10 | Consultar los agentes registrados en un panel opcional. | Puedo ver CLI, terminal, disponibilidad, capacidades, límites y actividad reciente. Puedo pausar, reanudar o retirar un agente sin cerrar su terminal. |
| R11 | Mantener los ajustes al mínimo. | La maqueta propone solo tema, tamaño de texto y tipo de cursor. La gestión de agentes queda en su panel. |

## Maqueta de la primera versión

[Abrir Telarmux](developer-connect.html). El archivo HTML funciona sin servidor. Usa sesiones ficticias y respuestas predefinidas. Solo las preferencias de apariencia se conservan al recargar.

- Pulsa **⌘K**, busca «correo» y elige una línea del historial de Backend.
- Abre **Agentes MCP**. Desde Frontend escribe `@Backend ¿Qué campos son obligatorios?` para ver la consulta en curso y su respuesta. Puedes dividir la vista para seguir ambas terminales.
- Registra otra sesión desde el panel. Para probar el caso de un proveedor distinto, crea una sesión con **Otro CLI**. La maqueta permite declararlo y simular la entrega. La compatibilidad real queda por validar.

## La sesión es la terminal

El usuario abre y organiza sus terminales como en cmux. Puede usar menús, ventanas y atajos normales. Cada agente conserva su propia presentación en la terminal. Quedan fuera una vista de chat alternativa, un compositor compartido, los mensajes superpuestos y cualquier selector obligatorio para colaborar.

**Ejemplo de uso.** En la terminal de Desarrollo, el usuario le dice a su agente «Pídele a quien lleva la API que confirme qué campos son obligatorios y ajusta el formulario». El agente consulta por MCP qué sesión registrada ofrece esa capacidad. La solicitud llega directamente al CLI que ya corre en la terminal de API, aunque el usuario esté mirando otro panel. API responde por el mismo encargo. Desarrollo usa la respuesta y continúa en su propia terminal. El usuario puede ir a cualquiera de las dos para ver la actividad original de cada CLI.

### Identidad y entrega directa

- **Detección.** Separar «aquí corre un agente», «está registrado» y «puede recibir una solicitud ahora». Usar señales del proceso y de la integración del CLI cuando existan. Admitir declaración explícita desde la propia sesión para un CLI desconocido. Detectar un agente nunca lo registra por sí solo.
- **Destino.** Identificar el panel de cmux, la sesión del agente y el proceso vivo. Si hay tmux, identificar además el servidor y el panel interno exacto. No depender del título, del proveedor, de la posición ni de cuál tiene el foco. Un cambio de panel activo durante el envío no cambia el destinatario.
- **Entrada.** Entregar al agente ya en ejecución en esa terminal. Usar el canal de entrada de esa misma sesión o el pegado dirigido al panel exacto con envío del mensaje, según admita el CLI. Nunca abrir otra instancia, simular pulsaciones globales ni pegar una petición en el intérprete de comandos. Proteger el borrador, el portapapeles y las solicitudes de permiso del usuario.
- **Disponibilidad.** Revalidar justo antes de entregar. Si no se reconoce al destinatario, no se conoce el estado de entrada o se perdió el vínculo con el panel, mantener el encargo pendiente o indicar el motivo. La inactividad de pantalla por sí sola no acredita disponibilidad.
- **Respuesta.** El MCP mantiene el identificador del encargo. La sesión destinataria devuelve el resultado al agente de origen. Distinguir entrada aceptada, turno iniciado y respuesta recibida. Si el turno tarda en arrancar, verificar su estado antes de repetir. No concluir el trabajo por la mera aceptación del texto.

La idea aprovechable de Orca es el envío dirigido a una terminal viva y el seguimiento de su recepción. La ayuda instalada de `orca terminal send` diferencia recepción de la entrada e inicio efectivo del turno. El equivalente local a evaluar es [el pegado dirigido de cmux](../CLI/CMUXCLI+Paste.swift). La protección actual puede continuar si falla la consulta del estado. La entrega automática tendrá que detenerse en ese caso. Para [tmux local](../docs/local-tmux.md) hay que demostrar además que se alcanza el panel interior correcto.

**Fuera de la vista principal y de los menús de la versión mínima.** Navegador integrado, explorador lateral, monitor de recursos, panel de cambios de Git, cuentas, Cloud/Pro, túneles administrados, acceso móvil, equipos remotos, chat independiente, tablero de tareas y métricas de agentes. Se conservan el uso de Git y SSH desde la terminal, los enlaces externos y los ajustes básicos de apariencia, teclado y terminal. Esta simplificación propuesta no implica borrar datos ni configuraciones de la instalación actual.

## Cómo se piden ayuda

Ejemplo con dos agentes ya abiertos en grupos diferentes. La sesión **Revisión** ofrece revisar cambios de Swift, acepta un fragmento de código y devuelve observaciones. Tiene acceso de lectura y excluye editar, publicar o ejecutar comandos. La sesión **Desarrollo** busca esa capacidad, elige Revisión y le envía el fragmento y una pregunta. Revisión responde automáticamente. Desarrollo puede consultar el resultado aunque haya cambiado de pestaña. Si pide publicar, recibe el motivo del rechazo.

### Registro y permisos

- El usuario puede habilitar, pausar o retirar cada sesión desde su propia terminal. Un menú de cmux puede ofrecer el mismo control de forma opcional. El agente puede describir su especialidad y restringir su oferta. La ficha muestra nombre, proveedor, grupo, capacidades, entradas, resultados, exclusiones y disponibilidad. El usuario puede editarla o retirarla.
- Propuesta inicial para el primer prototipo: un solo Mac, con descubrimiento entre grupos para las sesiones elegidas. La pertenencia a un grupo por sí sola no da acceso. Una terminal sin agente compatible no se anuncia como disponible.
- cmux verifica la identidad de la sesión activa. Un cambio de nombre o de grupo conserva la identidad. Cerrar la sesión o reemplazar su proceso invalida el registro. Una pestaña reutilizada no hereda encargos.
- El alcance efectivo queda limitado por lo habilitado por el usuario, lo ofrecido por la sesión y lo permitido por su entorno. Validarlo al recibir y antes de ejecutar. Si falta permiso, indicar el bloqueo sin realizar la acción. Los límites deben poder aplicarse en el adaptador o entorno de ejecución.
- Se comparte la solicitud explícita y su respuesta. Quedan privados el historial, las credenciales, el contenido de pantalla y los archivos ajenos a la solicitud. El MCP no ofrece control arbitrario del teclado ni de otras terminales.

### Entrega y respuesta

| Situación | Comportamiento esperado |
| --- | --- |
| Disponible y autorizada | Aceptar e iniciar el trabajo en la misma sesión. Devolver el resultado al origen con un identificador de solicitud. |
| Ocupada o esperando al usuario | Mantener en cola, respetar el turno actual y revisar disponibilidad y permisos al liberarse. Permitir cancelar o vencer la solicitud. |
| Capacidad excluida o permiso insuficiente | Rechazar con motivo o señalar el permiso pendiente. Nunca obtenerlo usando la autoridad de otra sesión. |
| Pausada, retirada o desconectada | Dejar de ofrecerla para trabajo nuevo. Bloquear la entrega pendiente y avisar al origen. |
| Sin mecanismo para activar un turno | Mostrar la limitación. Un mensaje en cola o leído no acredita trabajo terminado. |
| Reintento, cierre o reinicio | Conservar el identificador y consultar el último estado. Si el efecto es incierto, no repetirlo automáticamente. |

Para simplificar la primera versión se propone un destinatario por solicitud y una sola delegación por tarea. Una respuesta cierra el intercambio sin iniciar otra tarea. Se permite trabajar con otra sesión en un encargo independiente.

## Operaciones MCP en segundo plano

Un directorio compartido por las sesiones autorizadas de cmux. Cada cliente MCP consulta ese mismo directorio. El servicio de cmux mantiene las solicitudes y las dirige al agente de la terminal elegida. Todas las vías de registro aplican las mismas reglas.

| Operación propuesta | Resultado |
| --- | --- |
| `register_session` | Publicar o actualizar la ficha de la propia sesión habilitada. |
| `set_availability` | Indicar disponibilidad, pausar o retirar el registro de la sesión propia. |
| `find_sessions` | Filtrar por capacidad, grupo o disponibilidad y consultar límites. |
| `request_task` | Enviar el objetivo, la capacidad y el contexto mínimo a una sesión identificada. Devolver un identificador estable. |
| `get_task` | Consultar el estado, el resultado o el motivo de bloqueo. |
| `reply_task` | Responder desde la sesión destinataria y notificar al origen en el hilo correspondiente. |
| `cancel_task` | Retirar una solicitud propia pendiente o pedir la interrupción de una activa y confirmar el desenlace. |

Los nombres son provisionales. El directorio es local. El contrato es independiente del proveedor. La entrega automática requiere una vía comprobada para recibir el encargo en el CLI y devolver la respuesta. Un CLI sin esa vía puede identificarse, pero no debe ofrecerse como disponible para atención automática.

## Qué aprovechar y qué falta demostrar

| Base revisada | Decisión propuesta |
| --- | --- |
| [Grupos de cmux](../Sources/VerticalTabsSidebar+WorkspaceGroups.swift) y [paneles](../Sources/Panels/TerminalPanelView.swift) | Conservar la interfaz Swift y Ghostty. Tomar de [Muxy](https://muxy.app/docs/2.x/product/product-model) la separación entre agrupación visual y sesión activa. |
| [Mensajes del fork](../docs/agent-messages.md), [centro de mensajes](../Sources/AgentMessageCenter.swift) y [operaciones locales](../Sources/TerminalController+AgentMessages.swift) | Reutilizar el almacenamiento, los hilos y los controles de recepción donde encajen. [Agent Rooms](feat-agent-rooms/DESIGN.md) tiene además un prototipo en memoria. Evitar dos colas independientes para un mismo encargo. |
| [Orca](https://github.com/stablyai/orca/blob/main/docs/site/content/docs/cli/orchestration.mdx) y [configuración de MCP](https://github.com/stablyai/orca/blob/main/docs/site/content/docs/agents/mcp-servers.mdx) | Orca permite mensajes entre agentes y compartir servidores MCP. No se confirmó en Orca un directorio de capacidades equivalente. Prescindir de coordinador obligatorio y tablero de tareas. |
| [Fichas de A2A](https://a2a-protocol.org/latest/topics/agent-discovery/), [herramientas MCP](https://modelcontextprotocol.io/specification/2026-07-28/server/tools) y [a2a-bridge-mcp](https://github.com/mdfifty50-boop/a2a-bridge-mcp) | Tomar el patrón de registro, búsqueda y delegación. El último es una referencia funcional. No se ha validado como dependencia. |
| [Arquitectura de cmux-next](https://cmux.com/next/docs/architecture) y [su MCP](https://cmux.com/next/docs/mcp) | Evaluar el núcleo Rust por separado. Exponer solo las operaciones de colaboración necesarias. No condicionar el primer prototipo a una reescritura. |

## Primera prueba decisiva

1. Abrir dos agentes de CLI distintos en terminales de cmux ya existentes. Registrar ambos desde sus sesiones y dejar una tercera terminal fuera. Solicitar una revisión en lenguaje natural entre grupos, en ambos sentidos, sin usar menús ni mover el foco. Comprobar que se usan los procesos originales.
2. Registrar un CLI de prueba desconocido mediante el mismo contrato. Verificar que puede declarar capacidades y responder sin agregar un proveedor al código. Comprobar que un shell normal jamás se anuncia como agente.
3. Repetir con dos paneles de tmux en una misma ventana. El destinatario está en el panel no seleccionado. Cambiar el foco durante la entrega y comprobar que solo el agente elegido recibe el encargo. Si termina y queda el shell, la entrada se bloquea.
4. Probar con un borrador, una petición de permiso, una sesión ocupada y un estado desconocido. Conservar el texto y los permisos. Revocar el registro antes de liberar la cola y confirmar que no se entrega. Reintentar con el mismo identificador y descartar duplicados.
5. Medir CPU, memoria y latencia de escritura con 1, 10 y 30 terminales, con el registro apagado y encendido. Separar el consumo de los procesos de los agentes. Comparar con el fork actual antes de decidir qué migrar a Rust.

**Pendiente técnico.** Según la [documentación del fork](../docs/agent-messages.md), los mecanismos actuales de Claude Code y Codex se comportan de forma distinta en reposo. Probar la entrega directa y la devolución del resultado en terminales ya abiertas. Registrar por separado la compatibilidad de cada CLI y el caso de tmux. La integración automática queda por demostrar.
