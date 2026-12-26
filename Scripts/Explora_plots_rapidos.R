# Explora_plots_rapidos.R   ####
# Gráficos rápidos de exploración (no son parte del pipeline ni para imprimir).

pacman::p_load(tidyverse, here, lubridate, seasonal)
source(here("Scripts", "funciones.R"))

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
         "Corea del Sur", "Tailandia")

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
