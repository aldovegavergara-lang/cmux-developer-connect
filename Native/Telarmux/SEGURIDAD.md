# Telarmux · Seguridad y casos de uso

## Decisiones de privacidad en 1.1.4

| Acción | Qué sale del panel | Qué puedes controlar |
| --- | --- | --- |
| Buscar con ⌘K | La aplicación consulta nombres y líneas conservadas por tmux en el Mac. | Oculta la búsqueda antes de compartir pantalla. |
| Crear una tarea sin sesión | El título, las notas y los demás campos se guardan localmente. | Vincular un panel tampoco inicia el envío. Revisa la tarjeta antes de delegar. |
| Registrar una terminal | El directorio local identifica el panel, su nombre y sus temas. La sugerencia opcional de tema puede usar el nombre de sesión en el Mac. | Revisa la ficha y activa el receptor solo cuando quieras recibir solicitudes. |
| Enviar desde Kanban | El agente recibe el título y la descripción. El CLI puede enviar la consulta a su proveedor. | Excluye secretos, usa un tema específico y revisa los permisos y el proveedor del receptor. |
| Compartir memoria | Un destinatario del mismo proyecto puede recuperar una revisión autorizada. | Comparte solo el dato necesario. Revocar el acceso no recupera copias ya leídas. |
| Instalar conectores | Se modifican las preferencias de los CLI elegidos para enviar eventos de actividad. | Revisa los archivos y las copias privadas. Puedes retirar cada conector por separado. |

**Antes de investigar un fallo**, anota versión de Telarmux y del CLI, modo de conexión, pasos con datos ficticios, resultado esperado y mensaje de error sin identificadores privados. Evita adjuntar la base SQLite, archivos de configuración, rutas personales, variables de entorno, transcripciones, copias de los conectores o capturas con conversaciones reales. Usa un panel desechable y un ejemplo breve para reproducirlo.

Los datos locales dependen de la protección de la cuenta de macOS. La memoria carece de cifrado propio. Los límites escritos en la ficha orientan al modelo, mientras que los permisos efectivos dependen de las herramientas habilitadas en el cliente. La firma local permite verificar la integridad de la aplicación. No acredita una identidad de desarrollador ante Apple. Las pruebas históricas siguientes describen controles concretos y su alcance.

## Receptores de texto en 1.1.0

Solo inicia un receptor para clientes y proveedores de confianza. El registro y el arranque son pasos distintos. Un bloqueo local impide que dos receptores dedicados compitan por el mismo panel. Las capacidades se comprueban en SQLite. La descripción de los límites es una instrucción al modelo. No clasifica ni verifica la intención de un texto.

- `telar codex` ajusta la aprobación de la herramienta local `peer` únicamente en su servidor privado. Puede iniciar consultas de texto y consumir la cuota del agente que las atienda. La autorización de sesión sigue comprobando identidad, generación, capacidad y bloqueos. Durante un turno entrante queda bloqueado el acceso MCP a la memoria y a otras delegaciones. Es preferible un hilo sin datos privados.
- `telar answer` arranca el CLI con directorio y perfil temporales privados, sin heredar el entorno de tmux ni los servidores MCP del proyecto. La consulta viaja por entrada estándar. Solo procesa respuestas de texto completas y acotadas. Descarta fallos, herramientas, respuestas tardías y resultados demasiado grandes. Las versiones ensayadas fueron Codex 0.172.0, Claude Code 2.1.358 y OpenCode 2.3.2. Repite las pruebas después de actualizar los clientes.
- Codex recibe un perfil de solo lectura con herramientas restringidas. Claude Code usa el modo mínimo y una lista vacía de herramientas. OpenCode usa un servidor independiente con [permisos denegados](https://opencode.ai/docs/permissions/) y un agente dedicado. La configuración del cliente limita las herramientas del modelo. El ejecutable sigue corriendo con los privilegios de la cuenta local. Elige binarios confiables en PATH.
- Codex y OpenCode acceden al archivo de autenticación propio del cliente mediante un enlace temporal. Claude recibe sus variables de autenticación y proveedor. El directorio temporal se elimina al terminar normalmente o al cancelar. Un cierre forzado del receptor puede dejar archivos temporales. Evita compartir registros de diagnóstico que contengan datos privados.
- La notificación contiene el tipo y la marca temporal del evento, además de la etiqueta del panel. Un clic exige la misma identidad y evento. Las pruebas automatizadas del perfil aislado inspeccionan las solicitudes nativas y ejecutan el manejador de apertura. No cambian los permisos del perfil personal.

## Actividad en 1.0.17

El evento de cierre de Codex solo afecta a los hijos directos pendientes de la sesión indicada en el mismo panel. El identificador de sesión se resume antes de consultar SQLite. El cierre por sí solo deja el resultado sin confirmar. OpenCode vuelve a comprobar la caché local hasta tres veces cuando recibe un inicio antes que sus metadatos. Los temporizadores se cancelan al descargar el complemento.

El resumen se consulta solo con el ejecutable local. No amplía las herramientas MCP. Consulta el origen exacto y descarta registros anteriores a un cambio de identidad observado desde la actualización. Los títulos de tareas, mensajes y respuestas no forman parte del resumen. La pantalla muestra hasta 64 destinos y hasta 64 subagentes por panel. Los avisos de macOS para esta vista solo indican qué panel necesita actualizarse. No contienen mensajes.

Los hooks reciben JSON por entrada estándar. Se acepta un máximo de 1 MiB por evento. Solo se conservan el panel, identificadores abreviados derivados con SHA-256, el tipo, las horas y el estado. Nunca se abre la ruta de transcripción. Los registros de subagentes caducan al cabo de 24 horas desde su última actualización y se purgan al usar el servicio. Un cliente local puede informar un estado incorrecto. El evento nunca ejecuta instrucciones del mensaje ni toma decisiones de autorización.

Los conectores son optativos. El instalador se prueba sobre perfiles sintéticos, rechaza claves JSON duplicadas y guarda copias privadas junto al archivo original. Los hooks existentes y sus respaldos pueden incluir información sensible. Mantenlos fuera de los repositorios.

## Atención y cola en 1.0.15

La aplicación descarta eventos inválidos, futuros fuera de tolerancia y paneles cerrados. Al saltar desde un aviso se vuelve a comprobar la identidad del panel y el evento. Marcarlo como leído guarda el identificador, el tipo de evento y su marca de tiempo en la configuración local. Esta acción carece de efectos sobre permisos, respuestas y entrada del terminal.

Solo el operador local puede poner una tarjeta guardada en cola. El ejecutable comprueba su revisión, la identidad y generación del registro, el tema y la pausa dentro de una transacción. La recepción vuelve a verificar la autorización. El trabajo queda reservado al agente elegido. Pausar o sustituir el registro revoca las esperas, incluso al hacerlo con un cliente anterior.

La cola guarda una copia temporal del título y descripción en SQLite. Vacía el mensaje al terminar, cancelar, revocar o detectar el vencimiento. Los plazos se aplican al acceder a la base y la tarjeta original permanece en el tablero. Con el tablero cerrado, la bandeja lee únicamente los identificadores y títulos de las respuestas pendientes de revisión. No hay nuevos permisos MCP. Mantén fuera de las tarjetas los secretos y otros datos que el agente no deba recibir.

## Kanban en 1.0.13

Las tarjetas residen en la base local de Telarmux. Se guardan sin cifrado propio en la cuenta de macOS. Los otros procesos con los permisos del mismo usuario pueden leer la base o invocar el ejecutable local. Evita guardar credenciales en títulos, descripciones, respuestas o notas. El tablero no añade herramientas al catálogo MCP y no indexa las tarjetas en la memoria de los agentes.

La interfaz intercambia JSON por la entrada estándar del ejecutable privado. El envío explícito valida en una transacción la revisión guardada de la tarjeta, el destinatario, la generación de su registro, la capacidad elegida, la disponibilidad y la ausencia de otro encargo. No se pegan instrucciones en la terminal. El adaptador de Codex agrega sus límites habituales. El proveedor configurado por el usuario puede recibir contexto propio del CLI además del encargo. El tablero conserva la respuesta en la tarjeta después de que caduque el historial breve de colaboración.

Las pruebas usan directorios privados, tareas sintéticas y un proveedor de bucle local. Cubren permisos de envío, rechazo de duplicados, ediciones obsoletas, pérdida de disponibilidad, pausa, cancelación, vencimiento y exclusión de comentarios y subtareas. Son comprobaciones funcionales locales y no constituyen una certificación de cumplimiento.

## Revisión de 1.0.1

Revisión local del 24 de diciembre de 2026 en Apple Silicon con macOS 26.6.2. Alcance limitado a Telarmux, su ejecutable de memoria y el flujo de colaboración. La evidencia permite usarlo en una cuenta personal con agentes de confianza. Quedan pendientes la distribución pública y la evaluación contra una norma de cumplimiento específica.

## Qué cambió

| Riesgo observado en 1.0.0 | Medida y prueba en 1.0.1 |
| --- | --- |
| Un agente podía invocar su memoria MCP durante una tarea entrante y consultar otros agentes. | Se valida el registro en la misma transacción de lectura o escritura. El agente que atiende solo puede responder. En Codex, incluso tras cancelar, el bloqueo sigue hasta que el hilo está libre o termina el CLI. Se probó con una respuesta demorada. |
| El servicio aceptaba campos extra y una cancelación ajena devolvía el estado sin cancelar. | Se rechazan ambos casos. Solo el emisor cancela y solo el destinatario responde. Pausar revoca el encargo y retirar el registro invalida la conexión. |
| Un reintento con texto diferente podía recuperar una respuesta anterior una vez eliminado el texto. | Una huella SHA-256 permite reconocer el mismo pedido con la misma clave. Si cambian el contenido, la capacidad o el destino se rechaza. Un pedido antiguo sin texto ni huella requiere una clave nueva. |
| La dependencia de SQLite figuraba en [RUSTSEC-2026-0459](https://rustsec.org/advisories/RUSTSEC-2026-0459.html). | La versión anterior enlazaba SQLite de macOS. El aviso del paquete por sí solo no demuestra exposición del binario anterior. Se incorporó SQLite 3.55.0 con libsqlite3-sys 0.41.0. Cargo Audit revisó 54 dependencias contra 1.691 avisos de RustSec en bc59f0e y quedó sin hallazgos. |
| Se podía cerrar un panel distinto si cambiaba el foco durante el diálogo. | Antes de cerrar se vuelve a comprobar la identidad del panel y la pestaña. Se verificaron el rechazo ante un cambio de foco y la cancelación con Esc. |
| Un pegado con saltos de línea puede ejecutar varias órdenes. | Se pide confirmación para saltos de línea y controles. Se probó la clasificación con texto simple, retornos y escapes. Ghostty deniega lecturas y escrituras del portapapeles solicitadas por programas. La copia por selección usa pbcopy. |

## Casos recorridos

- **Terminal real.** Teclado y eco, división, ajuste de tamaño, intercambio y cierre. La vuelta a una sesión conserva su pestaña. Al salir y volver a entrar se conservaron tres procesos de shell y la segunda pestaña. Una migración sintética desde 1.0.0 conservó el agente, el servidor y la lectura de una nota.
- **Búsqueda.** Se verificó que el texto del buscador no se escribe en el shell, que una sesión plegada aparece por nombre y que al seleccionar una coincidencia el historial retrocede 4.058 líneas. Se probaron 1, 10 y 30 terminales. Las cifras están en MEDICIONES.md.
- **Colaboración.** Dos agentes con capacidades distintas, tercer panel sin acceso, identificación simulada de cmux, cierre de panel, capacidad no concedida, duplicados, petición caducada a cinco minutos, estado y revocación. El adaptador de Codex CLI 0.172.0 respetó un borrador y el foco del otro panel. Las respuestas provinieron de un proveedor local determinista.
- **Memoria.** Pasaron siete pruebas de protocolo, límites de entrada y salida, acentos, caducidad, archivos privados, permisos por revisión y concurrencia. Se comprobaron los modos 0700 del directorio y 0600 de la base. Se rechazan alias de archivo y propietarios inesperados.
- **Entrega.** Firma local con Hardened Runtime y validación estricta de los tres ejecutables. Las bibliotecas dinámicas observadas son del sistema. Se fijaron las descargas de [tmux](https://github.com/tmux/tmux/releases) y utf8proc por SHA-256. La ventana de prueba no tenía un puerto TCP en escucha en la muestra. Gitleaks no detectó secretos en los dos directorios. Clippy y los nueve catálogos pasaron. El único fallo de los 17 controles generales fue el mismo de la línea base, diez fechas de revisión de funciones vencidas en el fork.

## Límites y uso recomendado

1. **Permisos locales.** El directorio pertenece al usuario. El protocolo separa agentes, pero un proceso con acceso a esa cuenta puede abrir la base o invocar los comandos de administración. Los marcadores de cmux y los PID de tmux identifican contexto dentro de una cuenta de confianza. No autentican a procesos hostiles. Usa otra cuenta de macOS para cargas que no sean de confianza.
2. **Datos.** SQLite carece de cifrado propio. Las notas persisten hasta que se eliminan o caducan. Los trabajos se depuran al volver a usar el servicio tras 24 horas. Las respuestas guardadas en tarjetas de Kanban permanecen en esas tarjetas después de la limpieza. La limpieza de SQLite no garantiza eliminar copias en respaldos, historial de terminal o registros del CLI. Evita secretos y comprueba la política del proveedor del modelo.
3. **Delegación.** Los límites escritos orientan al modelo. Solo son controles técnicos las capacidades verificadas, el aislamiento de herramientas y las restricciones del cliente. Usa un hilo limpio para recibir consultas. Cancelar impide incorporar la respuesta tardía, pero un proveedor puede completar y cobrar el turno iniciado. Los clientes genéricos deben implementar su propio ciclo de recepción y aislamiento. La prueba interactiva de esta revisión inicial se limitó a Codex.
4. **Alcance de cumplimiento.** Se tomaron como referencia las [prácticas de seguridad de MCP](https://modelcontextprotocol.io/specification/2025-11-25/basic/security_best_practices). La auditoría de dependencias cubre el archivo de bloqueo de Rust. Quedan fuera una auditoría independiente, el análisis completo de bibliotecas nativas y la certificación de una norma. Para distribuir fuera de este entorno falta una identidad Developer ID válida y completar la [notarización de Apple](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution).

Las pruebas usan cuentas y notas sintéticas. La guía incluye los comandos para repetir la compilación, las pruebas de terminal y las de agentes.
