# Tiqo

Tareas, calendario, hábitos, Focus, notas y estudios en una sola app. Offline-first, sin anuncios ni rastreo,
tus datos exportables siempre. Hecha con Flutter por InlitX.

Estado: v0.8, en desarrollo. Plataformas de la fase 1: Android, Windows y Web.

## Qué hay ya

- **Tareas**: lenguaje natural en castellano e inglés (`Llamar a Ana mañana a las 17 ~trabajo #clientes !alta`).
  Subtareas de varios niveles, checklist, fecha de inicio y de fin, duración y estimación, prioridad,
  etiquetas anidadas con color, notas en Markdown con casillas tocables, adjuntos, comentarios, historial,
  dependencias, fijar, duplicar, plantillas, copiar enlace (`tiqo://task/…`), notas de lista, papelera de
  30 días y deshacer en todo.
- **Repeticiones**: diaria, laborables, semanal con días, mensual (día fijo, último día, «el segundo martes»),
  anual, cada X, desde que se completa, con fin por fecha o número de veces, y saltar una.
- **Recordatorios**: varios por tarea, por defecto en las tareas con hora, hora de aviso para las que no la
  tienen, resumen diario, posponer y marcar hecha desde el aviso, avisos de hábitos.
- **Matriz de Eisenhower**: cuatro tarjetas configurables, arrastrar entre ellas y añadir en cada cuadrante.
- **Organización**: listas con color, icono y carpetas anidadas sin límite, secciones, archivar, plantillas de
  lista, filtros guardados (listas, etiquetas, prioridad, fecha, tipo y texto), listas inteligentes que se
  pueden ocultar, gestor de etiquetas (renombrar, unir, color, borrar).
- **Vistas**: lista (agrupar por lista, fecha, prioridad o etiqueta; con o sin detalles; reordenar
  arrastrando), tablero Kanban, línea de tiempo tipo Gantt con dependencias, matriz de Eisenhower
  configurable y calendario (mes, semana, 3 días, día, agenda y año) con bloques que se arrastran, se estiran
  y se reparten en columnas si se solapan, panel de tareas sin hora y números de semana.
- **Calendarios externos**: suscripción por URL `.ics` (Google, Outlook, iCloud), importar y exportar `.ics`.
- **Planificación**: colocar automáticamente las tareas del día en los huecos libres, aviso si planificas más
  de lo que cabe y repaso guiado del día (vencidas una a una, plan de hoy, pasar lo pendiente a mañana).
- **Hábitos**: días concretos, X veces por semana o cada X días, objetivo por cantidad, partes del día, aviso,
  fecha de fin, objetivo en días, nota y ánimo diarios, rachas, calendario, tareas que suman a un hábito.
- **Focus**: pomodoro y cronómetro que siguen tras cerrar la app, modo estricto, ligado a tarea, hábito o
  asignatura, nota al acabar, registro editable y semana.
- **Estadísticas**: 7, 30, 90 días o un año; completadas y Focus por día, mapa de calor anual, puntualidad,
  rachas, por lista, prioridad y etiqueta, mejores días y horas, estimado frente a real, nivel.
- **Bóveda**: notas Markdown con carpetas, etiquetas, `[[enlaces]]` que se actualizan al renombrar,
  backlinks y grafo al estilo de Obsidian: física de fuerzas, resaltado de vecinas con vista previa, filtros
  (búsqueda con `tag:`/`path:`, etiquetas, notas sin crear, huérfanas), grupos de color, flechas, tamaños,
  fuerzas ajustables, colores editables (nodos, enlaces, etiquetas, fondo, texto o el color de la portada de
  cada nota), grafo local por profundidad, animación por fecha de creación y menú contextual. Portadas de
  nota editables: degradados o imagen propia.
- **Estudios**: cada asignatura es un aula: portada (degradado, trama o imagen), icono, profesor, aula,
  horario y nota objetivo. Temas con nivel de dominio, apunte y materiales; materiales (archivos guardados
  en Tiqo, enlaces y notas de la bóveda); evaluación con tipos y pesos, media ponderada y nota necesaria;
  tareas de la asignatura; estudiar con IA (explicar, test, tarjetas, resumen de apuntes, plan, corregir);
  repaso espaciado, plan de estudio convertido en tareas, Focus y tiempo estudiado.
- **Lienzo**: editor con el aspecto de Excalidraw (sus iconos, colores, medidas y modo oscuro por filtro),
  hecho en Flutter sin WebView a partir de markdraw: trazo a mano, formas, flechas que se enganchan, texto,
  imágenes, marcos, capas, girar y redimensionar, deshacer, zoom, exportar PNG y SVG. Cada dibujo se guarda
  como `.excalidraw`, así que se abre también en Excalidraw y en Obsidian. Galería con carpetas, fijados,
  búsqueda, orden, cuadrícula o lista, duplicar, importar y exportar.
- **Archivos**: recientes con filtros por tipo y visor propio: PDF con miniaturas, páginas, zoom, ajustar al
  ancho y búsqueda; imágenes con zoom; Markdown, texto y código.
- **Más**: paleta de comandos (`Ctrl+K`), pestañas, isla de escritorio, asistente de IA con tu clave y servidor
  MCP local, bloqueo con PIN, copia completa en JSON (incluye bóveda, adjuntos y ajustes), CSV propio e
  importación desde TickTick, Todoist y otras apps.

La lista completa de lo que falta está en [IDEA.md](IDEA.md).

## Arquitectura

```
lib/
  main.dart            arranque: datos, ventana, proveedores y la app
  app/                 armazón: navegación, riel, paneles, barra superior, tema, ventana nativa, isla
  data/
    models.dart        modelos (tareas, listas, hábitos, Focus, filtros, calendarios…) con JSON
    app_state.dart     almacén: cajas Hive, deshacer por instantáneas y ajustes
    state/             operaciones del almacén por tema (consultas, tareas, organización, hábitos,
                       calendario, importar y exportar), como `part` de app_state
    vault.dart         bóveda, estudios, lienzos y archivos recientes
  logic/               lógica pura y probada: lenguaje natural, repeticiones, recordatorios, ICS, CSV,
                       estadísticas, calendarios externos, asistente, red
  ui/                  una carpeta por sección, más piezas comunes (common, kit) y capas globales
                       (avisos, bloqueo)
test/                  lógica y recorrido de todas las pantallas
packages/markdraw/     copia de markdraw (MIT, Scott Horn) con la interfaz de Excalidraw (MIT, LICENSE-excalidraw):
                       iconos convertidos de icons.tsx, fuente Assistant (OFL), sin super_clipboard ni Google Fonts
```

Reglas: la interfaz solo lee el estado y llama a sus operaciones; todo cambio pasa por `_action` para poder
deshacerse; la lógica que no pinta va en `logic/` y tiene tests.

## Compilar

```
flutter pub get
flutter run -d windows   # o chrome, o un Android
flutter test
```
