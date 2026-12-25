# Telarmux · Memoria local para agentes

El comando de memoria usa la entrada y salida estándar. Telarmux incluye el ejecutable de Rust como `telar`. El modo `serve` ofrece exclusivamente memoria. El comando `mcp` añade colaboración a una terminal registrada. El modo opcional `codex` conecta el CLI a un socket Unix de la sesión y usa el proveedor elegido por el usuario. Consulta la [guía de Telarmux](../Telarmux/README.es.md) y [las mediciones actuales](../Telarmux/MEDICIONES.md).

## Compilar y comprobar

Desde este directorio, con Rust estable desde 1.89 y las herramientas de Xcode, se puede reproducir la validación local.

```sh
export MACOSX_DEPLOYMENT_TARGET=14.0
cargo +stable build --release --locked
cargo +stable test --release --locked --test stdio
cargo +stable clippy --locked --all-targets -- -D warnings
python3 tests/measure.py target/release/cmux-memory
```

El ejecutable incorpora SQLite 3.55.0 con FTS5. Las mediciones generan datos ficticios en un directorio temporal y excluyen el consumo del cliente. Para medir los tokens del texto devuelto, se puede ejecutar el último comando con `--tokens` en un entorno de desarrollo con `tiktoken` y la codificación `o200k_base`. Esta dependencia se usa solo para medir.

## Probar la memoria sin un modelo

Abre un panel de Telarmux y comprueba que `command -v telar` identifica el ejecutable instalado. El siguiente ejemplo inicia un proceso de memoria en una carpeta temporal. Solo usa datos de prueba. Si acabas de compilar este componente por separado, reemplaza la línea de `BIN` por `BIN="$PWD/target/release/cmux-memory"` desde este directorio.

```sh
(
  set -eu
  BIN="$(command -v telar)"
  HOME="$(mktemp -d)"
  export HOME
  "$BIN" serve demo backend <<'MCP'
{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"demo","version":"1"}}}
{"jsonrpc":"2.0","method":"notifications/initialized"}
{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"remember","arguments":{"key":"formulario","text":"El teléfono es opcional.","ttl_seconds":3600}}}
{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"recall","arguments":{"query":"telefono","limit":1}}}
MCP
)
```

La primera respuesta negocia el protocolo. La segunda devuelve la revisión 1 en una base vacía. La tercera recupera «El teléfono es opcional» aunque la búsqueda no lleva tilde. El cambio de `HOME` se limita al bloque. La base de ejemplo queda en un directorio temporal.

## Elegir la conexión

| Necesidad | Comando del servidor | Identidad y herramientas |
| --- | --- | --- |
| Memoria de un proyecto administrado por tu lanzador | `telar serve atlas backend` | El lanzador fija proyecto y agente. Ofrece `remember` y `recall`. |
| Consultar a otras sesiones | `telar mcp` | El panel registrado determina la identidad en `sessions`. Añade `peer`. |
| Atender consultas con un cliente dedicado | `telar answer codex`, `telar answer claude` o `telar answer opencode proveedor/modelo` | Ejecuta un turno por solicitud. El proveedor del CLI puede cobrarlo. |

En un cliente que permite definir un servidor MCP por **stdio**, usa como comando la ruta absoluta a `telar` y como argumentos la lista `["mcp"]`. Inicia un proceso por panel desde su entorno registrado. Comprueba que `tools/list` ofrece `peer`. Para responder automáticamente el cliente tiene que recibir y contestar solicitudes o usar un receptor dedicado. Consulta el [ejemplo de dos sesiones](../Telarmux/REFERENCIA.md#dos-sesiones-que-colaboran) y los [errores de colaboración](../Telarmux/REFERENCIA.md#cómo-resolver-errores-de-colaboración).

## Contrato del proceso

El lanzador de confianza elige el proyecto y el identificador persistente del agente. Por ejemplo, `cmux-memory serve atlas backend` abre la memoria de backend en atlas. Usar únicamente letras minúsculas ASCII, dígitos, guion o guion bajo, entre 1 y 48 caracteres. Una sesión puede cambiar de proveedor sin cambiar de identidad si el lanzador mantiene el identificador.

El servidor de [MCP por stdio](https://modelcontextprotocol.io/specification/2025-11-25/basic/transports) ofrece dos herramientas.

| Herramienta | Ejemplo de argumentos | Efecto |
| --- | --- | --- |
| `remember` | `{"key":"registro","text":"El teléfono es opcional.","source":"contrato-v3","ttl_seconds":3600}` | Guarda un hecho privado y devuelve la revisión. La fuente y la vigencia en segundos son opcionales. |
| `recall` | `{"query":"telefono","limit":1}` | Devuelve hechos propios o compartidos vigentes, ordenados por relevancia, con autor, clave, texto y fecha Unix. Una búsqueda sin resultados devuelve `[]`. |

Para una consulta puntual usar `limit: 1`. Si se necesitan alternativas u opiniones distintas, pedir hasta cinco. Por defecto se devuelven hasta tres resultados completos y hasta 1536 bytes de texto JSON en total. Los bytes no equivalen a tokens. Los términos se buscan en la clave y el contenido. [FTS5](https://www.sqlite.org/fts5.html) reconoce acentos latinos y usa BM25. Si faltan coincidencias, se prueba también sin artículos y conectores españoles cuando aún quedan dos palabras relevantes. Se conserva la negación. No hay expansión semántica.

Una nota admite hasta 640 bytes de texto y 128 de fuente, sin caracteres de control y con un máximo conjunto de 1280 bytes para la pareja serializada. Se admiten 2048 notas vigentes por agente y proyecto. Una renovación de vigencia crea una revisión nueva. Escribir otra vez el mismo dato permanente con la misma fuente conserva su revisión. La caducidad excluye el dato al leer. Cada escritura elimina hasta 64 notas vencidas. SQLite puede reutilizar páginas liberadas.

## Compartir desde el lanzador

Las operaciones de administración están fuera de las herramientas MCP. Primero inspeccionar la nota y verificar la revisión exacta. Este ejemplo supone que la revisión devuelta es 17.

```sh
cmux-memory inspect atlas backend registro
cmux-memory share atlas backend 17 frontend
cmux-memory revoke atlas backend 17 frontend
cmux-memory forget atlas backend 17
```

Un permiso habilita lectura para un solo agente del mismo proyecto. Al reemplazar el contenido, cambiar la fuente o renovar la caducidad se cancelan los permisos de esa revisión. Revocar no borra información que un destinatario ya recibió.

## Alcance de privacidad

La base se guarda en `~/Library/Application Support/Telarmux/Memory/<proyecto>.sqlite3`, con directorio privado y archivo de modo 0600. La separación entre agentes se aplica en la API de memoria. Un proceso con acceso libre a la misma cuenta de macOS puede abrir los archivos o invocar la administración directamente. El modo de memoria independiente presupone un lanzador de confianza que controla la identidad. Antes de conectar sesiones sin restricciones hay que aislar el almacenamiento y vincular los permisos al agente real. No almacenar credenciales. Los registros no están cifrados por este módulo y el borrado es lógico.
