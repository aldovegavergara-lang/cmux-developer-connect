# Telarmux 1.1.4 para desarrolladores

[Uso diario](../Native/Telarmux/README.es.md) · [Cambios de la barra en imágenes](../Native/Telarmux/Preview/barra.md) · [Memoria MCP](../Native/AgentMemory/README.es.md) · [Mediciones](../Native/Telarmux/MEDICIONES.md) · [Seguridad](../Native/Telarmux/SEGURIDAD.md)

Para **instalar** una entrega ya compilada, sigue [Instalar y actualizar](../Native/Telarmux/REFERENCIA.md#instalar-y-actualizar). Esta página describe cómo obtener las fuentes, generar una copia local, probar cambios y preparar una imagen de disco.

## Elegir el punto de partida

| Objetivo | Referencia |
| --- | --- |
| Reproducir la entrega 1.1.4, compilación 23 | Etiqueta `telarmux-v1.1.4`, commit `40d5237e4b` |
| Trabajar con las últimas instrucciones y el código integrado del fork | Rama `developer-connect` |
| Probar solo el motor de memoria | [Compilar y comprobar Rust](../Native/AgentMemory/README.es.md#compilar-y-comprobar) |

La etiqueta fija el código de la entrega. Las correcciones posteriores del manual se leen en la rama principal. La aplicación se construye con [build.sh](../Native/Telarmux/build.sh). El proyecto de Xcode y el instalador de Developer Connect tienen otro destino.

## Compilar desde cero

Usa un Mac Apple Silicon con macOS 26, Xcode completo con Metal, Git, Python 3, Homebrew en `/opt/homebrew`, Zig compatible con el Ghostty del fork y Rust estable 1.89 o posterior gestionado por rustup. Revisa [los requisitos comunes](../CONTRIBUTING.md#getting-started) y [la comprobación de Zig](../scripts/ghostty-zig-version.sh). La preparación descarga dependencias. Trabaja en una copia de confianza.

```sh
git clone --branch developer-connect https://github.com/aldovegavergara-lang/cmux-developer-connect.git
cd cmux-developer-connect
git switch --detach telarmux-v1.1.4
git rev-parse --short=10 HEAD
python3 scripts/verify-local.py
```

Para desarrollar, omite el cambio de etiqueta y crea tu rama desde `developer-connect`. El control general detectó diez fechas de revisión vencidas en `Sources/FeatureFlags.swift` al validar la entrega. Comprueba el informe y separa cualquier fallo nuevo antes de continuar. Este control por sí solo no ejecuta Telarmux.

```sh
export CMUX_DEV_BACKEND_MODE=local
brew install libevent ncurses
rustup toolchain install stable
./scripts/setup.sh
test -f GhosttyKit.xcframework/macos-arm64_x86_64/ghostty-internal.a
test -f ghostty/LICENSE
```

[setup.sh](../scripts/setup.sh) inicializa los submódulos y prepara GhosttyKit. Si esos archivos faltan, corrige primero el paso que falló. La compilación de Telarmux usa las bibliotecas estáticas de Homebrew, descarga tmux 3.8a y utf8proc 2.11.3, comprueba sus sumas y aplica [el parche de eventos](../Native/Telarmux/tools/tmux.sh). Conserva la misma terminal para los siguientes comandos.

```sh
OUT="$(mktemp -d)"
export CARGO_TARGET_DIR="$OUT/target" MACOSX_DEPLOYMENT_TARGET=14.0
CMUX_TAG=local Native/Telarmux/build.sh "$OUT"
APP="$OUT/local/Telarmux.app"
BIN="$APP/Contents/MacOS/telar"
codesign --verify --deep --strict "$APP"
"$APP/Contents/MacOS/tmux" -V
du -sh "$APP"
```

Espera una firma válida y `tmux 3.8a`. Aunque el compilador de Swift usa un destino 14.0, el paquete exige macOS 26 por las dependencias nativas. El script rechaza una carpeta de aplicación ya existente. Conserva cada salida que quieras comparar y usa un directorio nuevo para repetir la misma etiqueta.

**Aislamiento.** La etiqueta controla el identificador de la app y el nombre del servidor tmux. El directorio personal determina las rutas de datos. Dos etiquetas que usen el mismo `HOME` pueden compartir tablero y configuración. Para probar la interfaz usa el ejecutor de pruebas con un directorio temporal. Evita abrir manualmente otra copia con el perfil `local` junto a la instalación habitual.

## Verificar un cambio

Desde la raíz del repositorio, con las variables del bloque anterior, elige el recorrido más cercano al cambio. La [lista de pruebas completa](../Native/Telarmux/REFERENCIA.md#compilación-y-pruebas-locales) incluye estrés, reinicios, conectores, receptores y resistencia.

| Cambio | Prueba inicial | Resultado esperado |
| --- | --- | --- |
| Manual o imágenes | `python3 Native/Telarmux/check_guide.py` | Enlaces y 11 capturas válidos. |
| MCP y memoria | `cargo +stable test --manifest-path Native/AgentMemory/Cargo.toml --locked --release` | Casos de integración ejecutados en `stdio`. |
| Kanban y cola | `python3 Native/AgentMemory/tests/kanban_queue.py "$BIN"` | Entregas en orden y cancelación comprobada. |
| Agentes | `python3 Native/AgentMemory/tests/collaboration.py "$BIN" --mixed` | Dos agentes trabajan mientras los demás permanecen en espera. |
| Eventos de terminal | `python3 Native/Telarmux/alerts.py "$APP/Contents/MacOS"` | Eventos de panel en segundo plano y compatibilidad OSC. |

Las pruebas gráficas requieren una sesión de macOS. El siguiente bloque compila una copia instrumentada. [bench.py](../Native/Telarmux/bench.py) comprueba la etiqueta y usa un directorio personal temporal y un servidor privado. Ejecuta una prueba por vez con una etiqueta que no esté en uso.

```sh
CMUX_TAG=telarcheck-doc CHECK=1 Native/Telarmux/build.sh "$OUT"
QA="$OUT/telarcheck-doc/Telarmux.app"
python3 Native/Telarmux/bench.py "$QA" --experience
python3 Native/Telarmux/bench.py "$QA" --recovery
python3 Native/Telarmux/bench.py "$QA"
```

Comprueba la salida y el código de retorno de cada ejecución. Para la barra unificada, contrasta también los atajos y el clic en una ventana estrecha. Para interpretar el consumo, separa la huella de la aplicación, el servidor y los clientes. Compara muestras con el mismo número de procesos y la misma optimización de Swift.

## Cómo se conectan las piezas

```mermaid
flowchart LR
    UI["Ventana Swift y AppKit"] --> G["GhosttyKit"]
    G <--> T["tmux privado"]
    T <--> P["Shell o CLI del panel"]
    UI --> L["layout.json y terminal.conf"]
    UI --> R["telar en Rust"]
    P -->|MCP por stdio| R
    R <--> D["SQLite local y FTS5"]
    P -->|Eventos de estado| T
    T -->|Estado del panel| UI
    UI --> N["Notificaciones de macOS"]
```

**Buscar y recordar son operaciones distintas.** La búsqueda de ⌘K usa títulos y el historial que conserva tmux. FTS5 indexa hechos guardados mediante `remember`. Los eventos de actividad describen relaciones de agentes. Consultar el tablero o abrir la barra de actividad no envía una transcripción a un modelo.

| Para cambiar… | Empieza aquí |
| --- | --- |
| Acciones, atajos y controles de ventana | [main.swift](../Native/Telarmux/main.swift), [UI.swift](../Native/Telarmux/UI.swift), [SessionStrip.swift](../Native/Telarmux/SessionStrip.swift) |
| Sesiones, búsqueda, recuperación y terminal | [Workspace.swift](../Native/Telarmux/Workspace.swift), [Terminal.swift](../Native/Telarmux/Terminal.swift), [tmux.conf](../Native/Telarmux/tmux.conf) |
| Avisos y prioridad de atención | [Alerts.swift](../Native/Telarmux/Alerts.swift), [Attention.swift](../Native/Telarmux/Attention.swift) |
| Tarjetas, edición y cola | [TaskBoard.swift](../Native/Telarmux/TaskBoard.swift), [TaskEditor.swift](../Native/Telarmux/TaskEditor.swift), [kanban.rs](../Native/AgentMemory/src/kanban.rs) |
| Registro, consultas y subagentes | [Collaboration.swift](../Native/Telarmux/Collaboration.swift), [Activity.swift](../Native/Telarmux/Activity.swift), [board.rs](../Native/AgentMemory/src/board.rs), [activity.rs](../Native/AgentMemory/src/activity.rs) |
| Receptores dedicados e hilo interactivo | [answer.rs](../Native/AgentMemory/src/answer.rs), [codex.rs](../Native/AgentMemory/src/codex.rs) |
| Herramientas, memoria y permisos | [mcp.rs](../Native/AgentMemory/src/mcp.rs), [store.rs](../Native/AgentMemory/src/store.rs), [schema.sql](../Native/AgentMemory/src/schema.sql) |
| Traducciones y pruebas de interfaz | [strings.tsv](../Native/Telarmux/strings.tsv), [localize.py](../Native/Telarmux/localize.py), [Checks.swift](../Native/Telarmux/Checks.swift) |

## Preparar una entrega local

1. Revisa la versión y la compilación en `build.sh`, el nombre de imagen en [package.sh](../Native/Telarmux/package.sh) y la versión de la [galería](../Native/Telarmux/guia/index.html). Conserva las capturas con datos ficticios y documenta las mediciones junto a sus condiciones.
2. Compila con `CMUX_TAG=local` en una salida nueva, sin `CHECK`. Valida el binario a distribuir. El empaquetador rechaza perfiles de prueba.
3. Genera la imagen y verifica también la copia de la guía de la entrega.

```sh
CMUX_TAG=local Native/Telarmux/package.sh "$OUT" "$OUT/entrega"
python3 Native/Telarmux/check_guide.py "$OUT/entrega"
(cd "$OUT/entrega" && shasum -a 256 -c Telarmux-1.1.4-arm64.dmg.sha256)
```

Monta la imagen en modo de solo lectura, verifica la firma y abre la galería sin conexión antes de distribuir. En la imagen, la guía se llama `Guia.md`. El manual técnico del repositorio y las herramientas de desarrollo quedan fuera del paquete. No incluyas perfiles personales, credenciales, bases de datos ni conversaciones en una entrega.
