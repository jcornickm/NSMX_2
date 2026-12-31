# Query12_USA_imports_acero_HS6.R   ####
# Importaciones de EUA de acero (productos de la Sección 232) por país de
# origen, Subpartida (HS6), mensual, enero 2010 a octubre 2026.
# Fuente: US Census Bureau — International Trade API
#
# Se bajan las partidas 7206-7229, 7301, 7302 y 7304-7306, una partida-año por
# petición: pedir un capítulo entero da timeout (error 524, más de 120 s).
# Sin COMM_LVL, cada petición trae HS4, HS6 y HS10. El valor sale de las filas
# HS6; la cantidad, de sumar las filas HS10 (arriba de HS10 viene en cero).
#
# cubierto_232 marca el universo exacto de la Proclamación 9705:
#   7206.10-7216.50, 7216.99-7301.10, 7302.10, 7302.40-7302.90, 7304.10-7306.90
# No incluye los derivados de las proclamaciones posteriores.
#
# Dos bases de importación, que no son iguales:
#   val_general (Val_mes)  general imports
#   val_consumo            imports for consumption; es la base de val_gravable
#                          y derechos, y la única válida para calcular tasas
# Se guardan niveles, no tasas: las tasas se calculan DESPUÉS de agregar.
#   base gravable  = val_gravable / val_consumo
#   tasa implícita = derechos / val_consumo
#   tasa efectiva  = derechos / val_gravable
#
# Cada partida-año queda en RDS/raw/q12_acero_<partida>_<año>.rds. Si algo
# falla, se vuelve a correr el script y solo se baja lo que falta.
# Son 493 peticiones: cuente con una a dos horas.
#
# Entradas:  API de Census (CENSUS_API_KEY)
# Salidas:   RDS/imp_acero_hs10.rds, RDS/imp_acero_hs6.rds,
#            RDS/meta_query12_acero.rds

pacman::p_load(tidyverse, here, lubridate)
source(here("Scripts", "funciones_datos.R"))

ANIOS <- 2010:2026
FIN   <- "2026-10"

# 1. Descarga (partida x año) ----
partidas <- c(7206:7229, 7301, 7302, 7304:7306)
pedidos  <- expand_grid(partida = partidas, anio = ANIOS)

piezas <- pmap(pedidos, function(partida, anio) {
  message(partida, " - ", anio)
  census_descargar(
    vars    = c("CTY_CODE", "CTY_NAME", "I_COMMODITY", "I_COMMODITY_LDESC",
                "GEN_VAL_MO", "CON_VAL_MO", "DUT_VAL_MO", "CAL_DUT_MO",
                "GEN_QY1_MO", "CON_QY1_MO", "UNIT_QY1"),
    desde   = sprintf("%d-01", anio),
    hasta   = min(sprintf("%d-12", anio), FIN),
    archivo = here("RDS", "raw", sprintf("q12_acero_%d_%d.rds", partida, anio)),
    filtros = list(I_COMMODITY = paste0(partida, "*"))
  )
})

fallos <- pedidos[map_lgl(piezas, is.null), ]
if (nrow(fallos) > 0) {
  print(fallos, n = Inf)
  stop("Fallaron las descargas listadas. Volver a correr el script.")
}

# 2. Limpieza ----
crudo <- bind_rows(piezas) |>
  # Se conservan el total mundial ("-") y los países (códigos 1000+);
  # fuera los agregados regionales y de bloques
  filter(CTY_CODE == "-" | grepl("^[1-9][0-9]{3}$", CTY_CODE)) |>
  transmute(
    fecha    = as.Date(paste0(time, "-01")),
    CTY_CODE,
    CTY_NAME,
    codigo   = as.character(I_COMMODITY),
    Desc_api = I_COMMODITY_LDESC,
    valor    = as.numeric(GEN_VAL_MO),
    val_consumo  = as.numeric(CON_VAL_MO),
    val_gravable = as.numeric(DUT_VAL_MO),
    derechos     = as.numeric(CAL_DUT_MO),
    cantidad = as.numeric(GEN_QY1_MO),
    cant_consumo = as.numeric(CON_QY1_MO),
    unidad   = UNIT_QY1
  )

# Detalle HS10: se guarda completo, con la unidad original
imp_acero_hs10 <- crudo |>
  filter(nchar(codigo) == 10) |>
  mutate(Cod_subpartida = substr(codigo, 1, 6)) |>
  rename(Cod_hs10 = codigo, Val_mes = valor, Cant_mes = cantidad,
         Cant_consumo = cant_consumo, Unidad = unidad) |>
  arrange(fecha, CTY_CODE, Cod_hs10)

# Cantidad en kg por HS6, a partir de HS10
kg <- crudo |>
  filter(nchar(codigo) == 10) |>
  mutate(Cod_subpartida = substr(codigo, 1, 6), es_kg = unidad == "KG") |>
  summarise(
    Cant_kg    = sum(cantidad[es_kg]),
    Cant_consumo_kg = sum(cant_consumo[es_kg]),
    Val_hs10   = sum(valor),
    Val_sin_kg = sum(valor[!es_kg]),
    .by = c(fecha, CTY_CODE, Cod_subpartida)
  )

imp_acero <- crudo |>
  filter(nchar(codigo) == 6) |>
  transmute(
    fecha, CTY_CODE, CTY_NAME,
    Capítulo       = as.integer(substr(codigo, 1, 2)),
    Cod_subpartida = codigo,
    Desc_api,
    Val_mes        = valor,
    val_consumo, val_gravable, derechos
  ) |>
  left_join(kg, by = c("fecha", "CTY_CODE", "Cod_subpartida")) |>
  mutate(
    n            = as.integer(Cod_subpartida),
    cubierto_232 = between(n, 720610, 721650) | between(n, 721699, 730110) |
      n == 730210 | between(n, 730240, 730290) | between(n, 730410, 730690)
  ) |>
  select(-n) |>
  arrange(fecha, CTY_CODE, Cod_subpartida)

# 3. Verificaciones ----
stopifnot(
  "Filas duplicadas" =
    anyDuplicated(imp_acero[c("fecha", "CTY_CODE", "Cod_subpartida")]) == 0,
  "Faltan meses" =
    n_distinct(imp_acero$fecha) ==
    length(seq(as.Date("2010-01-01"), as.Date(paste0(FIN, "-01")), by = "month")),
  "No vino el total mundial (CTY_CODE == '-')" = any(imp_acero$CTY_CODE == "-")
)

verif <- imp_acero |>
  summarise(total  = sum(Val_mes[CTY_CODE == "-"]),
            paises = sum(Val_mes[CTY_CODE != "-"]),
            .by = fecha) |>
  mutate(dif_pct = 100 * (paises / total - 1))
cat("Máxima diferencia suma de países vs. total (%):",
    round(max(abs(verif$dif_pct)), 3), "\n")

hs10 <- imp_acero |> filter(CTY_CODE == "-", cubierto_232)
cat("Diferencia HS10 vs. HS6 en valor (%):",
    round(100 * (sum(hs10$Val_hs10, na.rm = TRUE) / sum(hs10$Val_mes) - 1), 3), "\n")
cat("Valor sin cantidad en kg (%):",
    round(100 * sum(hs10$Val_sin_kg, na.rm = TRUE) / sum(hs10$Val_mes), 3), "\n")
imp_acero <- imp_acero |> select(-Val_hs10)

cat("\nFilas con valor gravable mayor que el de consumo:",
    sum(imp_acero$val_gravable > imp_acero$val_consumo), "\n")
cat("\nMéxico, productos 232, por año:\n")
imp_acero |>
  filter(CTY_CODE == "2010", cubierto_232) |>
  mutate(anio = year(fecha)) |>
  summarise(across(c(val_consumo, val_gravable, derechos), sum),
            .by = anio) |>
  mutate(base_gravable  = val_gravable / val_consumo,
         tasa_implicita = derechos / val_consumo,
         tasa_efectiva  = derechos / val_gravable) |>
  print(n = Inf)

# 4. Guardar ----
meta <- list(
  fuente         = "US Census Bureau — International Trade API",
  endpoint       = CENSUS_IMPORTS,
  fecha_descarga = Sys.time(),
  periodo        = range(imp_acero$fecha),
  notas          = "Partidas 232 (7206-7229, 7301, 7302, 7304-7306), HS6; Val_mes = general imports; val_consumo, val_gravable y derechos = imports for consumption; Cant_kg desde HS10; CTY_CODE '-' = total mundial."
)

tryCatch({
  saveRDS(imp_acero_hs10, here("RDS", "imp_acero_hs10.rds"))
  saveRDS(imp_acero, here("RDS", "imp_acero_hs6.rds"))
  saveRDS(meta,      here("RDS", "meta_query12_acero.rds"))
  message("✔ imp_acero_hs6.rds guardado. Filas: ", nrow(imp_acero))
}, error = function(e) message("✗ Error al guardar: ", conditionMessage(e)))
