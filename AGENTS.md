# NSMX — Project Memory

Proyecto de libro/informe sobre nearshoring (NS) en México (capítulos 2 y 3). Los capítulos son documentos Quarto (`.qmd`, salida `.docx`) en [Quarto/](Quarto); los pipelines de datos son scripts R independientes en [Scripts/](Scripts) que guardan resultados intermedios como `.rds` en [RDS/](RDS).

Eres asistente de R dentro de RStudio (Posit Assistant). Trabajas con Jorge, economista e investigador. Otro asistente (Claude, en un chat aparte) diseña las queries, los scripts y los gráficos; tú ejecutas, depuras y ajustas dentro del repo. No se comunican directamente, así que **el repo es la única memoria compartida**: respeta las convenciones de abajo y no las "mejores" por tu cuenta. Este archivo es la fuente única de convenciones del proyecto.

## 1. Cómo trabajar con Jorge

- Respuestas concisas y técnicamente precisas, sin rodeos ni halagos. Si ves un error metodológico, dilo directamente.
- Responde solo lo que se pregunta. No agregues comentarios sobre cómo se relaciona con el capítulo ni extras no pedidos.
- Lo que Jorge describe como plan futuro es contexto, no una instrucción. **Espera un "adelante" explícito antes de editar archivos o ejecutar trabajo.**
- Jorge corre los scripts él mismo, uno por uno, en sesión fresca de R, de arriba a abajo; reporta la salida de consola completa y las advertencias. Posit Assistant PUEDE ejecutar código y chunks de forma interactiva cuando Jorge trabaja con él (siempre tras el "adelante"). La regla de no re-ejecutar secciones sueltas aplica solo a Claude.
- Código completo y autocontenido; si el cambio es menor, muestra solo lo que cambia. Explica el concepto antes del código, salvo que pida implementación directa.
- Si algo es incierto o los datos no son confiables, dilo. No fuerces conclusiones definitivas.
- Nunca imprimas, copies ni comitees credenciales. Viven en `.Renviron` (`CENSUS_API_KEY`, `DATAWEB_TOKEN`, `BIE_TOKEN`, `MEDIACLOUD_API_KEY`, `GCP_PROJECT_ID`); léelas con `Sys.getenv()`.
- Redacción: "supuesto", no "asunción".

## 2. Entorno y estructura del repo

- Repo: `jcornickm/NSMX_2`. Proyectos locales en `C:\Users\jorge\GIT` (fuera de OneDrive). Equipo: Surface ARM (Windows). Se trabaja en dos lugares sincronizados por Git: RStudio local y Posit Cloud. Todo el trabajo de datos es local.
- **No renderices Quarto localmente** (`quarto render`, `quarto preview` o equivalentes): no funciona bien en la Surface ARM. Los renders se hacen solo en Posit Cloud. Localmente sí: editar `.qmd`/scripts, correr los chunks `eval: false` y los pipelines de `Scripts/`.
- Sincronización con `sync(msg = NULL)`, definida en el `.Rprofile` personal de Jorge (no está en el repo): hace stage y commit de todo, luego `gert::git_pull()` (falla si hay conflicto) y `git_push()`. **Nunca hagas commits ni pushes manuales**; Jorge corre `sync()`.
- Carpetas:
  - `Scripts/` — `Query##_*.R` (traen datos de una fuente externa; corren primero), `Prep##_*.R` (numerados en el orden en que deben correr; usan solo datos locales), `Explora_*.R` (exploratorios, fuera del pipeline) y `funciones.R` (se carga desde todo lo demás).
  - `RDS/` — datos intermedios y finales (`raw/` guarda las descargas crudas por año; es transitoria, los Query la crean al descargar y se puede borrar entre actualizaciones). Es un caché: se puede regenerar desde `Scripts/`.
  - `Quarto/` — `.qmd` de los capítulos, renderizados contra `reference-doc.docx`. `C2_Revised_October_2026_v3.qmd` es el capítulo 2 activo; `C3_Tiempos_turbulentos_v2.qmd` es el capítulo 3.
  - `Plots/` — `.png`/`.pdf` guardados por los chunks de los `.qmd`; los documentos los incluyen con `knitr::include_graphics()`.
  - `Tablas/` — flextables guardadas como `.rds`; el `.qmd` solo hace `readRDS()` e imprime (equivalente de `Plots/` para tablas).
  - `Excel/` — insumos descargados o curados a mano (p. ej. `hs_nombres_cortos.csv`), no generados.
  - `MD/` — notas y documentación.
  - `geodata/` — shapefiles `sf`/GADM de los estados de México (en `.gitignore`).
- Archivos huérfanos (nadie los lee) se mueven a `RDS/Por_eliminar/` o `Excel/Por_eliminar/`; no se borran.
- Antes de crear datos o funciones, revisa lo que ya existe:
  - `Quarto/CATALOGOS_NSMX.qmd` (al 2026-10-24; reemplaza al borrado `MD/Catalogo_RDS.md`): catálogo de cada `.rds` por tema (contenido, productor, lectores, estado), figuras, tablas, fichas de Query/Prep y mapa de dependencias. Se lee como texto, no se renderiza. Consúltalo al cargar un `RDS/*.rds` del que dudes (contenido, productor, estado), al rastrear qué script produce un archivo o qué hay que re-correr (Parte II: orden de ejecución; Parte III: dependencias), y al tocar IED (`ied_*`), Media Cloud, IMMEX, ETEF, aranceles o importaciones Census (ver "Trampas conocidas", Parte I). No trae filas/columnas ni rangos de fechas de los archivos regenerados en el último repull: inspecciona el RDS.
  - `Scripts/funciones.R`: utilidades compartidas. Léelo al inicio de cada sesión (ver sección 12).

## 3. Nomenclatura y flujo de scripts

- `Query##_*`: traen datos de fuera (API o Excel/CSV bajado a mano). `Prep##_*`: usan solo datos ya guardados localmente. `Explora_*`: exploratorios.
- Los qmd nunca referencian nombres de scripts: solo cargan datos listos, y `funciones.R` con `source(here::here("Scripts", "funciones.R"))` en el chunk `setup`. El trabajo de datos que no pertenece al qmd va en los scripts; el código de gráficos de C2 vive en el qmd (chunks `save-`), no en los Query. Las etiquetas (p. ej. HS) se agregan en los Query, no con joins en el qmd.
- Las queries solo consultan. **Regla para descargas de varios años (sobre todo datos mensuales):** guarda los datos de cada año como producto intermedio (`RDS/raw/`) apenas se obtienen y ensambla al final; si el query falla, al volver a correrlo descarga solo los años que falten, nunca todo desde cero. Al actualizar, re-descarga con traslape para que los datos revisados reemplacen a los viejos.
- Los scripts de pipeline protegen las descargas costosas con un interruptor `repull` (por defecto `FALSE`): con `FALSE` reconstruyen todo desde los RDS en caché; con `TRUE` vuelven a llamar la API (requiere clave en `.Renviron`).

## 4. Convenciones de código R

- Rutas siempre con `here::here()` (no rutas relativas ni absolutas fijas). Paquetes con `pacman::p_load()`.
- Comentarios y nombres de variables en español, `snake_case`.
- Al cargar un `.rds` suele asignarse un nombre más corto que el archivo (p. ej. `impPais` desde `imp_por_pais.rds`); no "corrijas" eso.
- Prefiere `purrr::map()`/`iwalk()` a loops explícitos; `reduce(plots, '/')` en vez de índices fijos.
- `local({})` para objetos intermedios; `saveRDS()` envuelto en `tryCatch()` con mensajes de éxito/fallo.
- `fct_reorder()` va al final de la cadena `mutate()` (después de `case_when()`).
- Objetos `gt`: nunca RDS; guarda el tibble subyacente. Excepción: las flextables sí se guardan como RDS (van a Word); déjalas donde están.
- Bai-Perron: `strucchange::breakpoints()` (no `segmented`), patrón de dos llamadas (tabla RSS completa; luego número de quiebres óptimo por BIC).
- Formato de puntos porcentuales: `sprintf("%+.1f pp", x)`.
- Leyendas con cowplot: extráelas de un objeto de gráfico ya construido que contenga todos los niveles del factor.
- Mapas: `gadm41_MEX_1_pk.rds` en `geodata/` se carga con `readRDS()` + `sf::st_as_sf()`, no con `terra::vect()` ni `sf::st_read()`.
- En markdown de Quarto, URLs siempre como `<url>` (las URLs desnudas rompen Pandoc).
- Paquetes pesados o solo de gráficos (`patchwork`, `sf`, `cowplot`, `ggrepel`, `treemapify`, `glue`, `WDI`) se cargan dentro de los chunks `eval: false` que los usan, no en el chunk `loadlibs` inicial, para que el render normal sea rápido.

## 5. Gráficos

### 5.1 Tema
- No existe una función de tema compartida. Cada gráfico usa `theme_bw()` más un `theme()` corto: `panel.grid.minor = element_blank()`, `plot.title = element_text(size = 11, face = "bold")`, `axis.text.x = element_text(angle = 0)`. Sigue ese patrón; no definas temas nuevos sin avisar.
- Fuente: no se usa fuente personalizada; haz lo mismo que los gráficos existentes.
- Etiquetas de ejes y captions en español; fuente como "Elaboración propia con base en...". El título general lo pone el `fig-cap` del qmd; el título del panel solo identifica el país.
- Eje X anual: un break por año, etiquetas horizontales; `scale_x_continuous` con años enteros (o `scale_x_date` con `date_labels = "%Y"`).
- Series saturadas: `geom_text_repel(direction = "y")` para etiquetas al final de línea.

### 5.2 Colores: todo está en `Scripts/funciones.R`. Usa estos objetos, nunca hex sueltos
**Países** (`paleta_pais`, vector con nombres; cada país tiene el MISMO color en todas las figuras de C2 y C3; se probó con simulación de deuteranopia en `Quarto/Experiment.qmd`):

| País | Color |
|---|---|
| México | #2a9d8f |
| China | #c8553d |
| Vietnam | #e9b44c |
| Taiwán | #457b9d |
| Canadá | #7b6d8d |
| Japón | #b56576 |
| Corea del Sur | #8a9a5b |
| Alemania | #3d405b |
| EUA | #264653 |
| Costa Rica | #8c6a4f |
| R. Dominicana | #81b29a |
| Otros | #b8bdc2 |

- Uso: `scale_color_manual(values = paleta_pais)` / `scale_fill_manual(values = paleta_pais)`. Para una sola serie de un país: `paleta_pais[["México"]]`.
- Los nombres deben coincidir EXACTAMENTE con las claves (en español, con tilde): "EUA" (no "Estados Unidos"/"USA"), "Taiwán", "Vietnam", "Corea del Sur". Antes de graficar normaliza los nombres de la fuente (p. ej. WDI devuelve "Viet Nam"). Si un país no está en la paleta, avisa; no le inventes color.
- Si agregas un país nuevo, se agrega a `paleta_pais` en `funciones.R`, no localmente.

**Series que no son países:**
- `COL_TOTAL` (#4a4f55) totales; `COL_RESTO` (#7d868e) "Resto"; `COL_SERIE` (#2f4858) serie genérica; `COL_TENDENCIA` (#d17a22) línea de tendencia o media móvil; `COL_HITO` ("grey45") líneas verticales de referencia (p. ej. 2018).
- `paleta_seccion`: secciones XVI, XVII, XVIII y "Otras" (grises-azules).
- TCAC (mapa y tabla comparten bins y colores): `breaks_tcac`, `labels_tcac`, `paleta_tcac` (divergente discreta naranja-azul). No redefinas los cortes en otro lado.
- No uses colores brillantes/saturados ni rojos y naranjas estridentes. Treemaps: policromática fría.

### 5.3 Períodos
- Rotula los períodos con `etiqueta_periodo(ini, fin)` (el año base 2017 se rotula 2018 y el 2024 se rotula 2025).

### 5.4 Guardado
- Doble formato en `here::here("Plots", ...)`: PDF con `cairo_pdf` (diseñador/Word) y PNG a 150 dpi (Quarto). Dimensiones típicas: `width = 10, height = 5`; `ggsave()` es la única fuente de verdad.
- Si el archivo existe, bórralo antes de escribir (Windows lo bloquea si está abierto en un visor o en el panel de RStudio); si no se puede, avisa con el nombre del archivo en vez del críptico "agg could not write...". Ese helper (`guardar_fig`) hoy está definido dentro del chunk, no en `funciones.R`.
- No uses `fig-width`/`fig-height` en los chunks; usa `out.width: "100%"`.
- Las figuras con datos completos van sin sufijo (el sufijo `_2024` queda obsoleto conforme se convierte cada gráfico). México y EUA con nombres simétricos (`_mex`, `_usa`).
- Ejes duales: `sec_axis()` presupone relación matemática entre series; para ejes independientes se usa el truco de superposición con `grid`/`gtable`.
- Estimación (X-13, Bai-Perron) sobre la serie completa; se recorta solo al graficar.

## 6. Patrón de chunks en qmd

- Los chunks que generan gráficos van al inicio de cada sección del documento, antes de la prosa que los discute, y llevan `#| eval: false`: NO corren en un `quarto render` normal y hay que correrlos a mano cuando cambia su código o los datos. Si te piden "re-correr los chunks de gráficos", son esos chunks `eval: false`, no el render.
- Labels de chunk en kebab-case (minúsculas y guiones, p. ej. `fig-imp-china-mexico`), con prefijo `prep-`, `save-`, `fig-`, `load-` o `cleanup-`. Los labels viejos con mayúsculas o guion bajo se dejan como están (los cruces `@fig-` del texto dependen de ellos); no los renombres sin que Jorge lo pida.
- `prep-` (`include: false`): filtros y etiquetas.
- `save-` (`eval: false` tras validar): el gráfico se construye con `p <- local({ ... })`, `ggsave()` dos veces (PDF + PNG) a `Plots/`, `rm(p)` al final.
- `fig-`: el único que corre en cada render; solo `knitr::include_graphics(here::here("Plots", "<archivo>.png"))`, con todo el YAML (`fig-cap`, `out.width: "100%"`).
- `cleanup-*` (`eval: false`/`include: false`): al final de cada sección, `rm()` de objetos cargados de RDS tras su último uso.
- Chunks de datos y de figuras llevan `eval: false`; Jorge los corre a mano cuando hay que rehacer datos.

## 7. Tablas

- Siempre `flextable`, no `gt()`: `gt()` no emite `<w:tblGrid>` con los anchos de columna al exportar a Word en la versión usada y produce tablas con texto partido letra por letra. `flextable` da una tabla nativa de Word con anchos correctos y conserva sombreado y resaltado.
- Patrón: `flextable() |> ... |> theme_booktabs() |> autofit() |> fit_to_width(max_width = 6, unit = "in")` (6" = ancho útil de `reference-doc.docx`, con márgenes de 1.25" en carta).
- Se guardan en `Tablas/` como `.rds`; el qmd solo las carga e imprime. Los datos subyacentes van a `RDS/` y se catalogan.
- Nada de CamelCase en tablas.

## 8. Sistema Armonizado (SA/HS)

- Fuente única de nombres: `RDS/hs_dictionary.rds`, construido por `Scripts/build_hs_dictionary.R` a partir de `Excel/naladisa_2022.xlsx` (traducción NALADISA 2022) y `Excel/hs_nombres_cortos.csv`.
- Los nombres cortos se editan SOLO en `Excel/hs_nombres_cortos.csv` y después se corre `build_hs_dictionary.R`. Nada de tribbles ad hoc en Query ni en qmd.
- Etiquetas con funciones de `funciones.R`:
  - `hs_agregar_etiquetas(df)`: df con columna numérica `Capítulo`; agrega `Sección`, `Sección_corto`, `Sección_grafico`, `Cap_corto` (factores ordenados).
  - `hs_agregar_etiquetas_seccion(df)`: df con `Sección` en romano y sin `Capítulo`.
  - `hs_etiquetas_partida(df)`: df con `Cod_partida`; agrega `Part_corto` y `Part_tabla`. Con `estricto = TRUE` se detiene si falta un nombre; la solución es agregar la fila al CSV, no parchar en el código.
  - `hs_relabel(df)`: re-etiqueta un df existente con el diccionario vigente (idempotente).
  - `hs_cargar()` / `hs_tablas()`: acceso al diccionario y a las tablas de referencia.
- Columnas de nombres: `*_corto` para gráficos, `*_tabla` para tablas, `Sección_grafico` para Secciones en gráficos.
- Toda partida/capítulo/sección usada en un qmd necesita nombre corto: corto pero comprensible, igual en gráficos y tablas.
- En gráficos y tablas muestra siempre el número del ítem (Sección, Capítulo, Partida, Subpartida) junto al nombre.
- Aprobados: capítulo 87 "Vehículos", capítulo 90 "Óptica/médico" (con espacios, no CamelCase). Pendiente: nombres más cortos para `EquipTransporte` e `Instrumentos`.
- Las columnas `*_desc_es` son prescindibles si no se usan.

## 9. Períodos y fechas

- Regla (2026-12-25): los capítulos 2 y 3 se unifican (`Quarto/C2_C3 Nearshoring en los datos.qmd`). Los gráficos se regeneran hasta la última observación disponible; en barras divergentes, treemaps y similares se añaden o cambian los puntos de comparación. Se decide gráfico por gráfico. `ANIO_FIN`/`FECHA_FIN` (2024) siguen en `funciones.R` mientras queden gráficos sin convertir.
- Períodos de comparación: "2010-2017" y "2018-2024", con crecimiento medido 2010→2017 y 2017→2024 (base 2017). El período 2010-2018 es un error viejo; si lo ves en código o captions, avisa.
- TCAC (término preferido, no "CAGR"): se calcula sobre totales anuales de la serie ORIGINAL (no desestacionalizada), mientras la línea graficada sí es desestacionalizada. En C3 se comparan los mismos meses de cada año ancla (p. ej. ene-ago), no años completos.

## 10. Fuentes: trampas conocidas

- Census API: no combinar `CTY_CODE` con `COMM_LVL = "HS4"/"HS6"` (error de servidor); omite `COMM_LVL` intencionalmente (la API devuelve todos los niveles HS mezclados en `I_COMMODITY`) y filtra por `nchar(I_COMMODITY)`. Descarga año por año (falla en rangos largos) y guarda cada año como RDS apenas se obtiene. `CTY_CODE = "2010"` es México. Filtra países con `as.integer(CTY_CODE) >= 1000` (si no, entran agregados como OECD/NATO); los totales salen de una query agregada aparte, nunca de sumar países.
- Aranceles: base gravable = valor gravable / valor total; tasa implícita = derechos / valor total; tasa efectiva = derechos / valor gravable. El valor total es el de consumo (`CON_VAL_MO`), no general imports. Calcula las razones después de agregar, nunca promedies tasas.
- USITC DataWeb: más actual que Census. Para comercio T-MEC usa `Break Out CSC` con `importPrograms`.
- Data México: no cuadra con totales (~25% de cobertura); usar Census/USITC.
- ETEF (INEGI): Excel de `inegi.org.mx/temas/exportacionesef/#tabulados`; los totales por estado subestiman (celdas C = 0); los denominadores correctos son los de Query04 (BIE).
- IED: el SE/RNIE asigna la inversión al domicilio legal (casi todo CDMX), así que no sirve para análisis geográfico. En datos acumulados del SE, el valor del Q4 es el total anual (`ied_acum_mdd` es ACUMULADO dentro del año; anual = `trim == 4`, nunca sumes trimestres).
- IMMEX: `CVE_ENT = "TOT"` es el nacional (suma los 17 estados sin doble conteo de ZLF); `"ZLF"` es el agregado de Zona Libre Frontera Norte (construido).
- WDI devuelve "Viet Nam"; une por `iso2c`, no por nombre, y normaliza a "Vietnam" antes de usar `paleta_pais`.
- BigQuery/GDELT: `DATE` es INT64 (sin comillas en el SQL), sin caracteres no ASCII en los strings. Los gráficos GDELT están obsoletos; solo se usan los de menciones de Query10 (Media Cloud, colección `34412427` México / `34412234` EUA; reticulate con `py_require("mediacloud")`).
- Query10 (2026-12-25) baja Media Cloud por API, solo "nearshoring", México y EUA. Los CSV manuales quedan obsoletos.

## 11. Al cerrar una sesión

Si Jorge lo pide, deja un resumen breve en `MD/` (qué archivos tocaste, qué cambió y qué quedó pendiente), para que el otro asistente lo lea en la próxima sesión.

## 12. Resumen de `Scripts/funciones.R` (leído el 2026-11-01; reábrelo solo si hace falta)

Define, en orden: `Sys.umask("022")`; `ANIO_FIN`, `FECHA_FIN`; `sa_adj(x, dates, freq = NULL)` (ajuste estacional con X-13ARIMA-SEATS vía `seasonal`; detecta frecuencia mensual/trimestral); helpers HS (`hs_cargar`, `hs_tablas`, `hs_agregar_etiquetas`, `hs_etiquetas_partida`, `hs_agregar_etiquetas_seccion`, `hs_relabel`); `breaks_tcac`/`labels_tcac`/`paleta_tcac`; `paleta_pais` (12 claves); `COL_TOTAL/RESTO/SERIE/TENDENCIA/HITO`; `paleta_seccion` (XVI, XVII, XVIII, Otras); `etiqueta_periodo(ini, fin)`. No hay una función de tema de ggplot compartida.
