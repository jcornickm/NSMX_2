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
