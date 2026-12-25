# =============================================================================
# Query10_NS_MentionsMX.R — Menciones de "nearshoring" en medios (Media Cloud)
# Fuente: API de Media Cloud (search.mediacloud.org), conteos diarios
# Búsqueda (igual para ambos países): "nearshoring"
# Colecciones: México - National (34412427) y EUA - National (34412234)
# Requiere MEDIACLOUD_API_KEY en .Renviron
#
# Salidas (RDS en formato largo, una columna `pais` = "México" / "EUA"):
#   RDS/media_cloud_diario.rds  : pais, date, count, total_count, ratio
#   RDS/media_cloud_mensual.rds : pais, anio_mes, menciones, total_dias,
#                                 ratio_mensual, mm3 (media móvil 3 meses)
#   RDS/meta_media_cloud.rds    : una fila por país
# Figuras: chunk `save-fig-media-cloud` de
#   Quarto/C2_C3 Nearshoring en los datos.qmd
# =============================================================================

reticulate::py_require("mediacloud")
pacman::p_load(tidyverse, here, lubridate, zoo, reticulate)

mc_key <- Sys.getenv("MEDIACLOUD_API_KEY")
stopifnot("MEDIACLOUD_API_KEY no encontrado" = nchar(mc_key) > 0)
mc_search <- import("mediacloud.api")$SearchApi(mc_key)

CONSULTA <- "nearshoring"
INICIO   <- as.Date("2017-01-01")   # incluye el inicio del primer gobierno Trump
# Último mes COMPLETO (el mes en curso es parcial y queda fuera)
ULTIMO_MES <- floor_date(Sys.Date(), "month") %m-% months(1)
FIN        <- ceiling_date(ULTIMO_MES, "month") - days(1)

colecciones <- tribble(
  ~pais,    ~coleccion,
  "México", 34412427L,
  "EUA",    34412234L
)

# -----------------------------------------------------------------------------
# 1. Descarga: conteos diarios, un año por llamada
# -----------------------------------------------------------------------------

# Reintenta ante errores (límite de la API, red); si falla 3 veces, se detiene:
# es preferible a guardar una serie con huecos.
# Cada país-año se guarda en RDS/raw/ apenas llega: si la corrida se interrumpe,
# al relanzar se retoma. El caché vale VIGENCIA_DIAS; después se vuelve a bajar
# todo, para recoger las revisiones del índice de Media Cloud.
VIGENCIA_DIAS <- 7
dir.create(here::here("RDS", "raw"), showWarnings = FALSE, recursive = TRUE)

bajar_anio <- function(pais, coleccion, anio, intentos = 3) {
  ini <- max(INICIO, make_date(anio, 1, 1))
  fin <- min(FIN,    make_date(anio, 12, 31))

  cache <- here::here("RDS", "raw",
                      paste0("mc_", CONSULTA, "_", coleccion, "_", anio, ".rds"))
  if (file.exists(cache) &&
      difftime(Sys.time(), file.mtime(cache), units = "days") < VIGENCIA_DIAS) {
    previo <- readRDS(cache)
    if (nrow(previo) > 0 && max(previo$date) >= fin) {
      message("• ", pais, " ", anio, ": desde caché")
      return(previo)
    }
  }

  for (i in seq_len(intentos)) {
    res <- tryCatch(
      mc_search$story_count_over_time(
        query          = CONSULTA,
        start_date     = ini,
        end_date       = fin,
        collection_ids = list(coleccion)
      ),
      error = function(e) {
        message("  Error (", pais, " ", anio, ", intento ", i, "): ",
                conditionMessage(e))
        NULL
      }
    )
    if (!is.null(res)) break
    Sys.sleep(30)
  }
  if (is.null(res)) stop("No se pudo bajar ", pais, " ", anio)

  message("✓ ", pais, " ", anio, ": ", length(res), " días")
  Sys.sleep(1)

  datos <- map(res, \(x) tibble(
    pais        = pais,
    date        = as.Date(substr(as.character(x$date), 1, 10)),
    count       = as.integer(x$count),
    total_count = as.integer(x$total_count),
    ratio       = as.numeric(x$ratio)
  )) |>
    list_rbind()

  saveRDS(datos, cache)
  datos
}

llamadas <- expand_grid(colecciones, anio = year(INICIO):year(FIN))

media_cloud_diario <- pmap(list(llamadas$pais, llamadas$coleccion, llamadas$anio),
                           bajar_anio) |>
  list_rbind() |>
  arrange(pais, date)

# -----------------------------------------------------------------------------
# 2. Verificaciones
# -----------------------------------------------------------------------------

verif <- media_cloud_diario |>
  group_by(pais) |>
  summarise(
    n_dias     = n(),
    desde      = min(date),
    hasta      = max(date),
    duplicadas = sum(duplicated(date)),
    faltantes  = length(setdiff(seq(INICIO, FIN, by = "day"), date)),
    n_na       = sum(is.na(count) | is.na(total_count)),
    .groups = "drop"
  )
message("Verificación:")
print(verif)
stopifnot("Hay fechas duplicadas" = all(verif$duplicadas == 0),
          "Hay conteos NA"        = all(verif$n_na == 0))

# Cobertura por año: un total_count muy bajo (p. ej. en 2017) indica que los
# ceros de menciones no son comparables con los años siguientes
message("Cobertura anual:")
media_cloud_diario |>
  group_by(pais, anio = year(date)) |>
  summarise(menciones = sum(count), articulos = sum(total_count),
            dias = n(), .groups = "drop") |>
  print(n = Inf)

# -----------------------------------------------------------------------------
# 3. Agregación mensual y metadatos
# -----------------------------------------------------------------------------

media_cloud_mensual <- media_cloud_diario |>
  mutate(anio_mes = floor_date(date, "month")) |>
  group_by(pais, anio_mes) |>
  summarise(
    menciones  = sum(count),
    total_dias = sum(total_count),
    .groups    = "drop"
  ) |>
  arrange(pais, anio_mes) |>
  mutate(ratio_mensual = menciones / total_dias) |>
  group_by(pais) |>
  mutate(mm3 = rollmean(menciones, k = 3, fill = NA, align = "right")) |>
  ungroup()

meta_media_cloud <- colecciones |>
  left_join(verif, by = "pais") |>
  transmute(
    pais,
    descripcion = paste0("Menciones diarias de '", CONSULTA,
                         "' en medios en línea (Media Cloud)"),
    fuente      = paste0("Media Cloud Online News Archive, API (colección ",
                         coleccion, ")"),
    fecha_inicio = desde,
    fecha_fin    = hasta,
    n_filas      = n_dias,
    descargado   = as.character(Sys.Date()),
    ultimo_mes_completo = ULTIMO_MES
  )

tryCatch({
  saveRDS(media_cloud_diario,  here::here("RDS", "media_cloud_diario.rds"))
  saveRDS(media_cloud_mensual, here::here("RDS", "media_cloud_mensual.rds"))
  saveRDS(meta_media_cloud,    here::here("RDS", "meta_media_cloud.rds"))
  message("✓ media_cloud_diario.rds, media_cloud_mensual.rds y meta_media_cloud.rds guardados.")
}, error = function(e) message("✗ Error al guardar: ", e$message))
