# Una sola barra para pestañas y búsqueda

En esta propuesta, la terminal empieza a 44 puntos del borde superior de la ventana. En la versión 1.1.3 empezaba a 81. Con la misma ventana de 1140 × 590 puntos, el alto útil pasa de 501 a 538.

La barra muestra solo los iconos de las acciones y mantiene visibles los títulos de las pestañas. Deja el puntero sobre un botón un instante para ver qué hace y qué atajo tiene. Puedes hacer clic de inmediato en el icono o en el texto cuando aparece. Al retirar el puntero, el botón vuelve a su tamaño original.

![Telarmux con dos pestañas y la lupa a la derecha](barra.png)

![Al pasar el puntero sobre la lupa aparecen Buscar y el atajo ⌘K](barra-buscar.png)

- Haz clic en la lupa o pulsa **⌘K** para buscar sesiones y transcripciones. **Esc** vuelve a la terminal o a Kanban.
- Con el icono de ventana junto a la lupa abres una pestaña (**⌘T**). La **×** cierra la pestaña activa. Para cerrar otra, haz clic derecho en ella y selecciona **Cerrar**. Los dos botones a su derecha dividen la terminal.
- El icono de tres nodos en el extremo superior derecho abre y cierra **Colaboración**. Al pasar el puntero verás cuántos agentes hay si tienes alguno registrado. También puedes usar **⇧⌘M**.
- El **+** de abajo a la izquierda abre el editor de **Nueva sesión** en el proyecto actual. Haz clic derecho en ese mismo botón para elegir otro grupo, aunque esté vacío. Al pasar el puntero verás el nombre y el atajo **⌘N**. Confirma con **Enter** o cancela con **Esc**.
- La carpeta con **+** al pie de la barra lateral crea un grupo.
- El engranaje al pie del menú izquierdo abre **Ajustes**. También puedes pulsar **⌘,** para cambiar el tema, las alertas, el tamaño de letra o el cursor.
- Al abrir Kanban se ocultan las pestañas y los controles de división. La búsqueda sigue disponible.

![El botón de nueva sesión se expande al pasar el puntero](barra-sesion.png)

![Ajustes se abre desde el engranaje en la parte inferior del menú izquierdo](barra-ajustes.png)

## Kanban

El botón **Kanban** de la izquierda cambia a **Volver a la terminal**. Para crear una tarjeta usa **Nueva tarea** arriba a la derecha. Elige la columna en **Estado**. Puedes dejarla **Sin sesión**.

![Tablero vacío con un único botón para crear tareas](barra-kanban.png)

## Ventana estrecha

Por debajo de 960 puntos de ancho se oculta el nombre de la aplicación para dejar más espacio a las pestañas. Si las pestañas ocupan más espacio del disponible, puedes desplazarte horizontalmente sobre ellas.

![Ventana de 840 × 465 puntos con los dos títulos completos](barra-compacta.png)

Si minimizas la barra lateral, el engranaje queda debajo del **+**. Ambos botones muestran su nombre al pasar el puntero sin cambiar el tamaño de la terminal.

Las capturas muestran la aplicación nativa con un proyecto ficticio en un perfil de prueba.
