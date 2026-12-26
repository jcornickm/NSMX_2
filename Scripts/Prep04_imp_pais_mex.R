# Prep04_imp_pais_mex.R   ####
# Tablas derivadas para los capítulos de importaciones de EUA (Capítulo 2).
# Antes se calculaban dentro de los chunks origAnualPerc, prep-sec-pct y
# prep-caps de C2_Revised_*.qmd.
#
# Entradas: RDS/imp_por_pais.rds (Query01), RDS/imp_mex_sec_cap.rds (Prep01)
# Salidas:
#   RDS/impMex_sec_pct_acum.rds — desde México por Sección, acumulado enero–último
#                               mes disponible de cada año, y participación
#   RDS/impPais_Perc.rds      — importaciones anuales de EUA por país (ajustadas
#                               estacionalmente) y participación, 2010–2025
#   RDS/impMex_sec_pct.rds    — importaciones anuales desde México por Sección y
#                               participación (2010–2025)
#   RDS/impMex_caps_2025.rds  — 2025: valor y participación por Capítulo dentro
#                               de las Secciones XVI, XVII y XVIII
#
# Requiere el paquete 'seasonal' (X-13) para sa_adj().

pacman::p_load(tidyverse, here, lubridate)
source(here("Scripts", "funciones.R"))   # sa_adj(), hs_relabel()

# 1. Participación de cada país en las importaciones de EUA ---------------------
impPais <- readRDS(here("RDS", "imp_por_pais.rds"))

# Último año con los 12 meses (el año en curso, parcial, no se agrega: sus
# sumas anuales no son comparables). El ajuste estacional sí usa toda la serie.
fecha_max          <- max(impPais$fecha)
ultimo_anio_compl  <- lubridate::year(fecha_max) - (lubridate::month(fecha_max) < 12)
message("Último año completo: ", ultimo_anio_compl)

impPais_Perc <- impPais |>
  filter(grupo %in% c("Top20", "Resto")) |>
  arrange(País, fecha) |>
  group_by(País, rank) |>
  mutate(Imp_mes_sa = sa_adj(Imp_mes, fecha, freq = 12)) |>
  group_by(País, rank, año = lubridate::year(fecha)) |>
  summarise(Imp_anual = sum(Imp_mes_sa, na.rm = TRUE), .groups = "drop") |>
  filter(año <= ultimo_anio_compl) |>
  group_by(año) |>
  mutate(share = Imp_anual / sum(Imp_anual)) |>
  ungroup() |>
  select(año, País, rank, Imp_anual, share)

saveRDS(impPais_Perc, here("RDS", "impPais_Perc.rds"))

# 2. Importaciones desde México por Sección -------------------------------------
impMex <- readRDS(here("RDS", "imp_mex_sec_cap.rds")) |> hs_relabel()
stopifnot("imp_mex_sec_cap.rds no llega al mismo mes que imp_por_pais.rds: corre Prep01_Imp_Mex_SecCap.R" =
            max(impMex$fecha) == fecha_max)

# Participaciones anuales por Sección del SA enero–diciembre
impMex_sec_pct <- map_dfr(2010:ultimo_anio_compl, function(año) {
  impMex |>
    filter(year(fecha) == año) |>
    group_by(año = year(fecha), Sección, Sección_corto) |>
    summarise(Val_anual = sum(Val_mes, na.rm = TRUE), .groups = "drop") |>
    group_by(año) |>
    mutate(pct = Val_anual / sum(Val_anual)) |>
    ungroup()
})

saveRDS(impMex_sec_pct, here("RDS", "impMex_sec_pct.rds"))

# 2b. Por Sección, mismos meses en todos los años (enero–último mes disponible),
#     sin ajuste estacional. Base de las figuras por períodos de C2_C3.
mes_fin <- month(max(impMex$fecha))

acum <- impMex |> filter(month(fecha) <= mes_fin)
stopifnot("Hay años con meses faltantes" =
            all(tapply(acum$fecha, year(acum$fecha), n_distinct) == mes_fin))

impMex_sec_pct_acum <- acum |>
  group_by(año = year(fecha), Sección, Sección_corto) |>
  summarise(Val_periodo = sum(Val_mes, na.rm = TRUE), .groups = "drop") |>
  group_by(año) |>
  mutate(pct = Val_periodo / sum(Val_periodo), meses = mes_fin) |>
  ungroup()

saveRDS(impMex_sec_pct_acum, here("RDS", "impMex_sec_pct_acum.rds"))
message("✔  impMex_sec_pct_acum.rds guardado (enero a mes ", mes_fin, ").")

# 3. Capítulos de las Secciones XVI, XVII y XVIII, 2025 -------------------------
secciones_interes <- c("XVI", "XVII", "XVIII")   # Maquinaria, Transporte, Instrumentos

impMex_caps_2025 <- impMex |>
  filter(Sección %in% secciones_interes, year(fecha) == 2025) |>
  group_by(Sección, Sección_corto, Capítulo, Cap_corto) |>
  summarise(Val_anual = sum(Val_mes, na.rm = TRUE), .groups = "drop") |>
  group_by(Sección) |>
  mutate(pct = Val_anual / sum(Val_anual)) |>
  ungroup()

saveRDS(impMex_caps_2025, here("RDS", "impMex_caps_2025.rds"))
message("✔  impPais_Perc.rds, impMex_sec_pct.rds e impMex_caps_2025.rds guardados.")
