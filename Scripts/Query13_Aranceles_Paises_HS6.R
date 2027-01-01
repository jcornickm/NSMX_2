# Importaciones de EUA y derechos arancelarios: China, México, Vietnam,
# Taiwán y total mundial, HS6, mensual, desde 2017. Fuente: Census.
# Salidas: RDS/imp_aranceles_paises_hs6.rds
pacman::p_load(tidyverse, here, lubridate)
source(here("Scripts", "funciones_datos.R"))

ANIOS <- 2017:2026
FIN   <- "2026-10"

origenes <- c("Mundo" = "-", "China" = "5700", "México" = "2010",
              "Vietnam" = "5520", "Taiwán" = "5830")
pedidos  <- expand_grid(Pais = names(origenes), anio = ANIOS)

# 1. Descarga (país x año) ----
piezas <- pmap(pedidos, function(Pais, anio) {
  cty <- origenes[[Pais]]
  message(Pais, " - ", anio)
  res <- census_descargar(
    vars    = c("I_COMMODITY", "GEN_VAL_MO", "CON_VAL_MO",
                "DUT_VAL_MO", "CAL_DUT_MO"),
    desde   = sprintf("%d-01", anio),
    hasta   = min(sprintf("%d-12", anio), FIN),
    archivo = here("RDS", "raw", sprintf("q13_%s_%d.rds",
                                         if (cty == "-") "mundo" else cty, anio)),
    # Mundo: sin CTY_CODE el API devuelve el total de todos los orígenes
    filtros = if (cty == "-") list(COMM_LVL = "HS6") else list(CTY_CODE = cty)
  )
  if (!is.null(res)) mutate(res, Pais = Pais)
})

fallos <- pedidos[map_lgl(piezas, is.null), ]
if (nrow(fallos) > 0) {
  print(fallos, n = Inf)
  stop("Fallaron las descargas listadas. Volver a correr el script.")
}

# 2. Limpieza ----
# En "Mundo" los códigos llegan como enteros: se restituyen los ceros iniciales
piezas <- map(piezas, function(x) {
  if (is.numeric(x$I_COMMODITY))
    x$I_COMMODITY <- sprintf("%06d", as.integer(x$I_COMMODITY))
  x
})

crudo <- bind_rows(piezas) |>
  transmute(
    fecha        = as.Date(paste0(time, "-01")),
    Pais,
    codigo       = as.character(I_COMMODITY),
    val_general  = as.numeric(GEN_VAL_MO),
    val_consumo  = as.numeric(CON_VAL_MO),
    val_gravable = as.numeric(DUT_VAL_MO),
    derechos     = as.numeric(CAL_DUT_MO)
  )

imp <- crudo |>
  filter(nchar(codigo) == 6) |>
  rename(Cod_subpartida = codigo)

# 3. Verificaciones ----
stopifnot("Filas duplicadas" =
            anyDuplicated(imp[c("fecha", "Pais", "Cod_subpartida")]) == 0)

cat("Suma HS6 vs. total del país (máx. diferencia, %):\n")
crudo |>
  filter(codigo == "-") |>
  select(fecha, Pais, total = val_consumo) |>
  left_join(summarise(imp, hs6 = sum(val_consumo), .by = c(fecha, Pais)),
            by = c("fecha", "Pais")) |>
  summarise(max_dif = max(abs(100 * (hs6 / total - 1))), .by = Pais) |>
  print()

# 4. Guardar ----
saveRDS(imp, here("RDS", "imp_aranceles_paises_hs6.rds"))
message("✔ Filas: ", nrow(imp), " | hasta ", format(max(imp$fecha)))