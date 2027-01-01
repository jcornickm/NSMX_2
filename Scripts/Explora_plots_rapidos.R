# Explora_plots_rapidos.R   ####
# Gráficos rápidos de exploración (no son parte del pipeline ni para imprimir).

pacman::p_load(tidyverse, here, lubridate, seasonal)
source(here("Scripts", "funciones.R"))

# 0. Identificar los 10 principales orígenes y su peso en el total ----
# Suma desde enero de 2025 hasta el último mes disponible.
imp_rec <- readRDS(here("RDS", "imp_por_pais_all.rds")) |>
  filter(fecha >= as.Date("2025-01-01"))

total_rec <- imp_rec |>
  distinct(fecha, Imp_total) |>
  summarise(total = sum(Imp_total)) |>
  pull(total)

rank_top10 <- imp_rec |>
  summarise(valor = sum(Imp_mes, na.rm = TRUE), .by = CTY_NAME) |>
  slice_max(valor, n = 10, with_ties = FALSE) |>
  mutate(valor_bn = valor / 1e9, pct = 100 * valor / total_rec) |>
  select(CTY_NAME, valor_bn, pct)

print(rank_top10)
cat(sprintf("Top 10, 01/2025 a %s: %.1f%% del total de importaciones de EUA\n",
            format(max(imp_rec$fecha), "%m/%Y"), sum(rank_top10$pct)))


# 1. Importaciones de EUA: 10 principales orígenes (2025 + 2026) ----
top10 <- c("México", "Canadá", "China", "Taiwán", "Vietnam",
           "Alemania", "Japón", "Corea del Sur", "Tailandia", "Irlanda")

# Tailandia e Irlanda no están en paleta_pais: color genérico
colores <- setNames(rep(COL_SERIE, length(top10)), top10)
colores[intersect(top10, names(paleta_pais))] <- paleta_pais[intersect(top10, names(paleta_pais))]

imp_top10 <- readRDS(here("RDS", "imp_por_pais.rds")) |>
  mutate(País = recode(País, "Corea_S" = "Corea del Sur")) |>
  filter(País %in% top10) |>
  arrange(País, fecha) |>
  group_by(País) |>
  mutate(Imp_bn_sa = sa_adj(Imp_mes / 1e9, fecha, freq = 12)) |>
  ungroup() |>
  mutate(País = factor(País, levels = top10))

stopifnot(n_distinct(imp_top10$País) == 10)

ggplot(imp_top10, aes(fecha, Imp_bn_sa, colour = País)) +
  geom_line(linewidth = 0.6) +
  facet_wrap(~País, ncol = 5) +
  scale_colour_manual(values = colores, guide = "none") +
  scale_x_date(date_breaks = "4 years", date_labels = "%Y") +
  labs(
    title    = "Importaciones de EUA por país de origen",
    subtitle = paste("Miles de millones de US$, mensual desestacionalizado, hasta",
                     format(max(imp_top10$fecha), "%m/%Y")),
    x = NULL, y = NULL,
    caption  = "Elaboración propia con base en US Census Bureau - International Trade API."
  ) +
  theme_bw() +
  theme(panel.grid.minor = element_blank())


# 2. Mismos datos en un solo panel: China y orígenes en crecimiento ----
pacman::p_load(ggrepel)

sel <- c("México", "Canadá", "China", "Taiwán", "Vietnam",
         "Corea del Sur")

imp_sel <- imp_top10 |>
  filter(País %in% sel) |>
  mutate(País = as.character(País))

ggplot(imp_sel, aes(fecha, Imp_bn_sa, colour = País)) +
  geom_line(linewidth = 0.7) +
  geom_text_repel(
    data = filter(imp_sel, fecha == max(fecha)),
    aes(label = País), direction = "y", hjust = 0, nudge_x = 120,
    size = 3, segment.colour = "grey70"
  ) +
  scale_colour_manual(values = colores, guide = "none") +
  scale_x_date(date_breaks = "1 year", date_labels = "%Y",
               expand = expansion(mult = c(0.02, 0.12))) +
  labs(
    title    = "Importaciones de EUA: China y principales orígenes en crecimiento",
    subtitle = paste("Miles de millones de US$, mensual desestacionalizado, hasta",
                     format(max(imp_sel$fecha), "%m/%Y")),
    x = NULL, y = NULL,
    caption  = "Elaboración propia con base en US Census Bureau - International Trade API."
  ) +
  theme_bw() +
  theme(panel.grid.minor = element_blank())


# 3. Exportaciones de México a EUA por subpartida (HS6): participación ----
# Cleveland: top 15 de 2017, 2024 o 2026 (unión), enero-octubre de cada año.
MES_CORTE <- 10
anios     <- c(2010, 2017, 2024, 2026)

exp_mex <- readRDS(here("RDS", "raw_df_mex_vnm_twn.rds")) |>
  filter(Pais == "México", month(fecha) <= MES_CORTE, year(fecha) %in% anios) |>
  mutate(anio = year(fecha), codigo = as.character(I_COMMODITY))

# Los cuatro años deben tener los mismos meses
stopifnot(count(distinct(exp_mex, anio, fecha), anio)$n == rep(MES_CORTE, length(anios)))

totales <- exp_mex |>
  filter(codigo == "-") |>
  summarise(total = sum(GEN_VAL_MO), .by = anio)

# Uniones por cambios del SA en 2022
part_sub <- exp_mex |>
  filter(nchar(codigo) == 6) |>
  mutate(grupo = case_when(
    codigo %in% c("870120", "870121", "870122", "870123", "870124", "870129") ~ "8701.2",
    codigo %in% c("940190", "940191", "940199") ~ "9401.9",
    .default = codigo
  )) |>
  summarise(valor = sum(GEN_VAL_MO), .by = c(anio, grupo)) |>
  left_join(totales, by = "anio") |>
  mutate(pct = 100 * valor / total)

sel <- part_sub |>
  filter(anio %in% c(2017, 2024, 2026)) |>
  slice_max(pct, n = 15, by = anio, with_ties = FALSE) |>
  distinct(grupo) |>
  pull(grupo)

# 980100 (devoluciones a EUA) no es un producto: fuera del gráfico, no del total
sel <- setdiff(sel, "980100")

# Nombres cortos (hs_dictionary solo llega a Partida). Letras = notas al pie
nombres <- c(
  "847150" = "Servidores  847150",
  "847170" = "Almacenamiento de datos  847170",
  "851762" = "Equipo de redes  851762",
  "852872" = "Televisores  852872",
  "853710" = "Tableros eléctricos  853710",
  "854430" = "Arneses  854430",
  "270900" = "Petróleo crudo  270900",
  "8701.2" = "Tractocamiones (a)  8701.2",
  "9401.9" = "Partes de asientos (b)  9401.9",
  "870322" = "Autos 1.0-1.5 L (c)  870322",
  "870323" = "Autos 1.5-3.0 L (c)  870323",
  "870380" = "Autos eléctricos (d)  870380",
  "870421" = "Diésel hasta 5 t (e)  870421",
  "870422" = "Diésel 5-20 t (e)  870422",
  "870431" = "Pickups gasolina (e)  870431",
  "870829" = "Carrocería (e)  870829",
  "870899" = "Otras autopartes  870899",
  "901890" = "Instrumental médico  901890"
)
stopifnot("Falta nombre corto para alguna subpartida" = all(sel %in% names(nombres)))

datos_sub <- part_sub |>
  filter(grupo %in% sel) |>
  select(grupo, anio, pct) |>
  complete(grupo, anio) |>
  mutate(pct = if_else(pct < 0.05, NA_real_, pct))  # no caben en escala log

orden <- datos_sub |> filter(anio == 2026) |> arrange(pct) |> pull(grupo)

datos_sub <- datos_sub |>
  mutate(etiqueta = factor(nombres[grupo], levels = unname(nombres[orden])),
         anio = factor(anio))

rangos <- datos_sub |>
  filter(!is.na(pct)) |>
  summarise(minimo = min(pct), maximo = max(pct), .by = etiqueta)

peso_2026 <- sum(datos_sub$pct[datos_sub$anio == "2026"], na.rm = TRUE)

# Azules de claro (2010) a marino (2026), sobre blanco
colores_anio <- setNames(c("#B5D4F4", "#85B7EB", "#378ADD", "#042C53"), anios)

notas <- paste(
  "(a) 870120 hasta 2021; 870121-29 desde 2022.  (b) 940190 hasta 2021; 940191 y 940199 desde 2022.",
  "(c) Hasta 2016 incluye híbridos.  (d) Sin código propio antes de 2017.",
  "(e) En 2022 se separaron códigos nuevos; no estrictamente comparable.",
  "No se muestran participaciones menores a 0.05%.",
  "Elaboración propia con base en US Census Bureau - International Trade API.",
  sep = "\n"
)

ggplot(datos_sub, aes(pct, etiqueta)) +
  geom_segment(data = rangos,
               aes(x = minimo, xend = maximo, y = etiqueta, yend = etiqueta),
               colour = "#C2C2C2", linewidth = 0.6) +
  geom_point(aes(colour = anio, size = anio), na.rm = TRUE) +
  scale_colour_manual(values = colores_anio) +
  scale_size_manual(values = c(3, 3, 3, 3.8)) +
  scale_x_log10(breaks = c(0.1, 0.2, 0.5, 1, 2, 5, 10, 20),
                labels = function(x) paste0(x, "%")) +
  labs(
    title    = "Exportaciones de México a EUA por subpartida",
    subtitle = sprintf("%% del total, enero-octubre, escala logarítmica. Mostradas: %.1f%% en 2026",
                       peso_2026),
    x = NULL, y = NULL, colour = NULL, size = NULL,
    caption  = notas
  ) +
  theme_bw() +
  theme(
    panel.border          = element_blank(),
    panel.grid.minor      = element_blank(),
    panel.grid.major.y    = element_blank(),
    panel.grid.major.x    = element_line(colour = "#E7E7E7", linewidth = 0.4),
    axis.ticks            = element_blank(),
    axis.text             = element_text(colour = "#666666", size = 9),
    legend.position       = "top",
    legend.justification  = "left",
    plot.title            = element_text(size = 11, face = "bold"),
    plot.subtitle         = element_text(size = 9, colour = "#666666"),
    plot.caption          = element_text(hjust = 0, size = 7, colour = "#666666"),
    plot.title.position   = "plot",
    plot.caption.position = "plot"
  )


# 4. Posición de los diez principales orígenes: cintas (bump chart proporcional) ----
# Enero-octubre de cada año, serie original. Ancho de la cinta = valor importado;
# orden vertical = posición entre los diez; "#" = posición entre TODOS los orígenes.
pacman::p_load(ggrepel)

anios_c   <- c(2010, 2018, 2024, 2026)
MES_CORTE <- 10
HUECO     <- 8      # separación entre cintas (miles de millones de US$)
ANCHO     <- 0.07   # semiancho de la barra de cada año

paises_c <- c(
  "MEXICO" = "México", "CANADA" = "Canadá", "CHINA" = "China",
  "TAIWAN" = "Taiwán", "VIETNAM" = "Vietnam", "KOREA, SOUTH" = "Corea del Sur",
  "GERMANY" = "Alemania", "JAPAN" = "Japón", "THAILAND" = "Tailandia",
  "INDIA" = "India"
)

# Valor y posición mundial de cada origen
base_c <- readRDS(here("RDS", "imp_por_pais_all.rds")) |>
  filter(year(fecha) %in% anios_c, month(fecha) <= MES_CORTE) |>
  mutate(fecha_anio = year(fecha)) |>
  summarise(valor = sum(Imp_mes, na.rm = TRUE) / 1e9, meses = n_distinct(fecha),
            .by = c(CTY_NAME, fecha_anio)) |>
  mutate(puesto = min_rank(desc(valor)), .by = fecha_anio)

# Apilado: el mayor arriba
nodos <- base_c |>
  filter(CTY_NAME %in% names(paises_c)) |>
  mutate(País = unname(paises_c[CTY_NAME]), x = match(fecha_anio, anios_c)) |>
  arrange(x, valor) |>
  mutate(ymin = cumsum(lag(valor + HUECO, default = 0)),
         ymax = ymin + valor, ymid = (ymin + ymax) / 2, .by = x)

stopifnot(nrow(nodos) == length(paises_c) * length(anios_c),
          all(nodos$meses == MES_CORTE))

# Cintas: transición suave (coseno) entre años consecutivos
t_c <- seq(0, 1, length.out = 60)
s_c <- (1 - cos(pi * t_c)) / 2

cintas <- nodos |>
  arrange(País, x) |>
  mutate(ymin2 = lead(ymin), ymax2 = lead(ymax), .by = País) |>
  filter(!is.na(ymin2)) |>
  reframe(
    xx = x + ANCHO + t_c * (1 - 2 * ANCHO),
    lo = ymin + s_c * (ymin2 - ymin),
    hi = ymax + s_c * (ymax2 - ymax),
    .by = c(País, x)
  )

rotulo <- function(d) sprintf("%s  #%d  %.0f", d$País, d$puesto, d$valor)
extremo <- function(i, lado) {
  d <- filter(nodos, x == i)
  geom_text_repel(
    data = d, aes(x, ymid, label = rotulo(d), colour = País),
    nudge_x = lado * 0.18, direction = "y", hjust = if (lado < 0) 1 else 0,
    size = 3, segment.colour = "grey70", min.segment.length = 0.2, seed = 1
  )
}

# Años intermedios: rótulo solo si la barra es suficientemente alta
medios <- nodos |> filter(x %in% c(2, 3), valor >= 45)

ggplot() +
  geom_ribbon(data = cintas,
              aes(xx, ymin = lo, ymax = hi, fill = País, group = interaction(País, x)),
              alpha = 0.55) +
  geom_rect(data = nodos,
            aes(xmin = x - ANCHO, xmax = x + ANCHO, ymin = ymin, ymax = ymax,
                fill = País)) +
  geom_text(data = medios, aes(x, ymid, label = sprintf("#%d  %.0f", puesto, valor)),
            size = 2.6, colour = "white", fontface = "bold") +
  extremo(1, -1) +
  extremo(length(anios_c), 1) +
  scale_fill_manual(values = paleta_pais[unname(paises_c)], guide = "none") +
  scale_colour_manual(values = paleta_pais[unname(paises_c)], guide = "none") +
  scale_x_continuous(breaks = seq_along(anios_c), labels = anios_c,
                     limits = c(0.25, length(anios_c) + 0.75)) +
  labs(
    title    = "Importaciones de EUA: diez principales orígenes",
    subtitle = "Enero-octubre, miles de millones de US$. #: posición entre todos los orígenes",
    x = NULL, y = NULL,
    caption  = "Elaboración propia con base en US Census Bureau - International Trade API."
  ) +
  theme_bw() +
  theme(panel.grid = element_blank(), panel.border = element_blank(),
        axis.text.y = element_blank(), axis.ticks = element_blank())


# 5. Importaciones de EUA de acero (productos 232): total y México ----
# Datos: Query12. Series mensuales desestacionalizadas.
# Valor y volumen son imports for consumption (misma base que los aranceles).
acero <- readRDS(here("RDS", "imp_acero_hs6.rds")) |>
  filter(cubierto_232, CTY_CODE %in% c("-", "2010")) |>
  mutate(origen = if_else(CTY_CODE == "-", "Total", "México")) |>
  summarise(
    `Valor (miles de millones de US$)` = sum(val_consumo) / 1e9,
    `Volumen (millones de t)`          = sum(Cant_consumo_kg, na.rm = TRUE) / 1e9,
    .by = c(origen, fecha)
  ) |>
  pivot_longer(-c(origen, fecha), names_to = "medida", values_to = "valor") |>
  arrange(origen, medida, fecha) |>
  mutate(valor_sa = sa_adj(valor, fecha, freq = 12), .by = c(origen, medida))

# Junio 2018: arancel a México; mayo 2019: se levanta; marzo 2025: se restablece
hitos <- as.Date(c("2018-06-01", "2019-05-01", "2025-03-01"))

ggplot(acero, aes(fecha, valor_sa, colour = origen)) +
  geom_vline(xintercept = hitos, colour = COL_HITO, linetype = "dashed") +
  geom_line(linewidth = 0.6) +
  facet_wrap(~medida, ncol = 1, scales = "free_y") +
  scale_colour_manual(values = c(Total = COL_TOTAL, paleta_pais["México"])) +
  scale_x_date(date_breaks = "1 year", date_labels = "%Y") +
  expand_limits(y = 0) +
  labs(
    title    = "Importaciones de EUA de acero para consumo: total y desde México",
    subtitle = paste("Productos de la Sección 232 (HS6), mensual desestacionalizado, hasta",
                     format(max(acero$fecha), "%m/%Y")),
    x = NULL, y = NULL, colour = NULL,
    caption  = "Elaboración propia con base en US Census Bureau - International Trade API."
  ) +
  theme_bw() +
  theme(panel.grid.minor = element_blank(), legend.position = "top")


# 6. Exportaciones mexicanas de acero (232) a EUA, desde 2018 ----
# Usa `acero` e `hitos` de la sección 5: la serie se desestacionaliza con toda
# la historia y después se recorta.
acero |>
  filter(origen == "México", startsWith(medida, "Valor"), fecha >= as.Date("2018-01-01")) |>
  ggplot(aes(fecha, valor_sa * 1000)) +
  geom_vline(xintercept = hitos, colour = COL_HITO, linetype = "dashed") +
  geom_line(colour = paleta_pais[["México"]], linewidth = 0.7) +
  scale_x_date(date_breaks = "1 year", date_labels = "%Y") +
  scale_y_continuous(labels = scales::comma) +
  expand_limits(y = 0) +
  labs(
    title    = "Exportaciones mexicanas de acero a EUA",
    subtitle = paste("Productos de la Sección 232, millones de US$, mensual desestacionalizado, 2018 a",
                     format(max(acero$fecha), "%m/%Y")),
    x = NULL, y = NULL,
    caption  = "Importaciones de EUA para consumo. Elaboración propia con base en US Census Bureau."
  ) +
  theme_bw() +
  theme(panel.grid.minor = element_blank())


# 7. Ventaja arancelaria de México: arancel y participación, 2017 y 2024 ----
# Datos: Query13. Imports for consumption, enero-octubre de cada año.
# Arancel con canasta común: importaciones totales de EUA de 2017 (HS6); donde
# falta la tasa de un país se usa la de HS4 y, si tampoco existe, la de HS2.
pacman::p_load(tidyverse, here, lubridate, scales, ggrepel)
source(here("Scripts", "funciones.R"))   # paleta_pais

base <- readRDS(here("RDS", "imp_aranceles_paises_hs6.rds")) |>
  filter(month(fecha) <= 10) |>
  mutate(anio = year(fecha)) |>
  filter(anio %in% c(2017, 2024))

# Tasa de un país-año con ponderadores fijos (HS6; si falta, HS4 y luego HS2)
tasa_canasta <- function(d, canasta) {
  niveles <- map(c(6, 4, 2), function(n) {
    r <- d |>
      mutate(k = substr(Cod_subpartida, 1, n)) |>
      summarise(v = sum(val_consumo), t = sum(derechos), .by = k) |>
      filter(v > 0)
    i <- match(substr(canasta$Cod_subpartida, 1, n), r$k)
    r$t[i] / r$v[i]
  })
  weighted.mean(coalesce(!!!niveles), canasta$peso, na.rm = TRUE)
}

armar_panel <- function(d) {
  canasta <- d |>
    filter(Pais == "Mundo", anio == 2017) |>
    summarise(peso = sum(val_consumo), .by = Cod_subpartida) |>
    filter(peso > 0)
  mundo <- d |>
    filter(Pais == "Mundo") |>
    summarise(total = sum(val_consumo), .by = anio)
  d |>
    filter(Pais != "Mundo") |>
    nest(.by = c(Pais, anio)) |>
    mutate(
      arancel = map_dbl(data, \(x) tasa_canasta(x, canasta)),
      valor   = map_dbl(data, \(x) sum(x$val_consumo))
    ) |>
    left_join(mundo, by = "anio") |>
    mutate(participacion = valor / total) |>
    select(Pais, anio, arancel, participacion)
}

posicion <- bind_rows(
  "Total"                = armar_panel(base),
  "Cap. 84, 85, 87 y 90" = armar_panel(
    filter(base, substr(Cod_subpartida, 1, 2) %in% c("84", "85", "87", "90"))),
  .id = "grupo"
) |>
  mutate(grupo = fct_inorder(grupo)) |>
  arrange(grupo, Pais, anio)

print(posicion, n = Inf)

ggplot(posicion, aes(arancel, participacion, colour = Pais)) +
  geom_path(aes(group = Pais), linewidth = 0.9,
            arrow = arrow(length = unit(0.25, "cm"), type = "closed")) +
  geom_point(aes(shape = factor(anio)), size = 2.8) +
  geom_text_repel(data = filter(posicion, anio == 2024),
                  aes(label = Pais), show.legend = FALSE) +
  facet_wrap(~ grupo, scales = "free_y") +
  scale_x_continuous(labels = label_percent(accuracy = 1)) +
  scale_y_continuous(labels = label_percent(accuracy = 1)) +
  scale_colour_manual(values = paleta_pais, guide = "none") +
  scale_shape_manual(values = c("2017" = 1, "2024" = 16)) +
  labs(
    x = "Arancel con canasta común (importaciones totales de EUA, 2017)",
    y = "Participación en las importaciones de EUA",
    shape = NULL,
    caption = "Elaboración propia con base en US Census Bureau. Imports for consumption, enero-octubre."
  ) +
  theme_bw() +
  theme(legend.position = "bottom")


# 8. Tasa efectiva, tasa implícita y base gravable, 2017-2024 ----
# Datos: Query13. Imports for consumption, enero-octubre de cada año.
# Tasa efectiva = derechos / valor gravable; tasa implícita = derechos / valor
# de consumo; base gravable = valor gravable / valor de consumo.
# Izquierda: niveles. Derecha: brecha de cada competidor frente a México
# (competidor menos México, puntos porcentuales), 2017 y 2024. Las brechas son
# de lo pagado: incluyen diferencias en la canasta exportada por cada país.
pacman::p_load(tidyverse, here, lubridate, scales, ggrepel, patchwork)
source(here("Scripts", "funciones.R"))   # paleta_pais

tasas_paises <- readRDS(here("RDS", "imp_aranceles_paises_hs6.rds")) |>
  mutate(anio = year(fecha)) |>
  filter(Pais != "Mundo", between(anio, 2017, 2024),
         month(fecha) <= 10) |>
  summarise(across(c(val_consumo, val_gravable, derechos), sum),
            .by = c(Pais, anio)) |>
  mutate(
    efectiva  = derechos / val_gravable,
    implicita = derechos / val_consumo,
    base      = val_gravable / val_consumo
  )

competidores <- c("China", "Vietnam", "Taiwán")

# Niveles: México destacado y países rotulados al final de la línea
panel_niveles <- function(d, titulo, paso) {
  ggplot(d, aes(anio, valor, colour = Pais)) +
    geom_line(aes(linewidth = Pais == "México")) +
    geom_point(data = filter(d, anio %in% c(2017, 2024)), size = 2.2) +
    geom_text_repel(data = filter(d, anio == 2024), aes(label = Pais),
                    direction = "y", hjust = 0, nudge_x = 0.25, size = 3.2,
                    segment.colour = "grey75", seed = 1) +
    scale_linewidth_manual(values = c("TRUE" = 0.9, "FALSE" = 0.8),
                           guide = "none") +
    scale_colour_manual(values = paleta_pais, guide = "none") +
    scale_x_continuous(breaks = 2017:2024, limits = c(2017, 2025.1)) +
    scale_y_continuous(breaks = seq(0, 1, paso), limits = c(0, NA),
                       labels = label_percent(accuracy = 1),
                       expand = expansion(mult = c(0.02, 0.06))) +
    labs(title = titulo, x = NULL, y = NULL) +
    theme_bw() +
    theme(panel.grid.minor = element_blank(), panel.border = element_blank(),
          axis.ticks = element_blank(),
          plot.title = element_text(face = "bold", size = 11))
}

# Brecha frente a México: círculo hueco = 2017, lleno = 2024
panel_brecha <- function(d, titulo) {
  g <- d |>
    filter(anio %in% c(2017, 2024)) |>
    select(Pais, anio, valor) |>
    pivot_wider(names_from = Pais, values_from = valor) |>
    pivot_longer(all_of(competidores), names_to = "Pais", values_to = "otro") |>
    mutate(brecha = 100 * (otro - `México`),
           Pais = factor(Pais, levels = rev(competidores))) |>
    select(Pais, anio, brecha)
  ancho <- g |>
    pivot_wider(names_from = anio, values_from = brecha, names_prefix = "a")

  ggplot(g, aes(brecha, Pais, colour = Pais)) +
    geom_vline(xintercept = 0, colour = paleta_pais[["México"]],
               linewidth = 1.2) +
    geom_segment(data = ancho, aes(x = a2017, xend = a2024, yend = Pais),
                 linewidth = 1.4,
                 arrow = arrow(length = unit(0.22, "cm"), type = "closed")) +
    geom_point(aes(shape = factor(anio)), size = 3, fill = "white",
               stroke = 1.1) +
    # 2017 rotulado debajo del punto y 2024 encima
    geom_text(aes(label = sprintf("%+.1f", brecha),
                  vjust = if_else(anio == 2017, 2.1, -1.1),
                  fontface = if_else(anio == 2024, "bold", "plain")),
              size = 3.1, show.legend = FALSE) +
    scale_shape_manual(values = c("2017" = 21, "2024" = 16), guide = "none") +
    scale_colour_manual(values = paleta_pais, guide = "none") +
    scale_x_continuous(expand = expansion(mult = c(0.08, 0.12))) +
    scale_y_discrete(expand = expansion(add = 0.7)) +
    labs(title = titulo, x = NULL, y = NULL) +
    theme_minimal() +
    theme(panel.grid = element_blank(), axis.text.x = element_blank(),
          plot.title = element_text(size = 9, colour = "grey30"))
}

fila <- function(medida, titulo, paso, titulo_brecha = NULL) {
  d <- tasas_paises |> select(Pais, anio, valor = all_of(medida))
  list(panel_niveles(d, titulo, paso), panel_brecha(d, titulo_brecha))
}

encabezado <- "Brecha frente a México (pp)\n○ 2017  → ● 2024"
paneles <- c(
  fila("efectiva",  "Tasa efectiva",  0.02, encabezado),
  fila("implicita", "Tasa implícita", 0.02),
  fila("base",      "Base gravable",  0.10)
)

wrap_plots(paneles, ncol = 2, widths = c(2.4, 1)) +
  plot_annotation(
    title    = "Trump 1: la ventaja de México creció únicamente frente a China",
    subtitle = "Aranceles pagados en EUA según origen, 2017-2024",
    caption  = paste(
      "Tasa efectiva: derechos arancelarios / valor gravable.",
      "Tasa implícita: derechos arancelarios / valor total importado.",
      "Base gravable: valor gravable / valor total importado.",
      "Brecha: competidor menos México; incluye diferencias en la canasta exportada.",
      "Elaboración propia con base en US Census Bureau. Imports for consumption, enero-octubre.",
      sep = "\n"),
    theme = theme(plot.title = element_text(face = "bold", size = 15),
                  plot.caption = element_text(hjust = 0, colour = "grey35"))
  )
