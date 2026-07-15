#' Simulate batted ball flight — landing metrics
#'
#' @description
#' `simulate_endpoint()` computes landing metrics for one or more batted balls.
#' Inputs are vectorised: pass length-`n` vectors and receive an `n`-row tibble.
#' Length-1 arguments are recycled to `n`; any other length mismatch is an error.
#'
#' @param exit_velo Exit velocity in mph.
#' @param launch_angle Launch angle in degrees above horizontal.
#' @param spray_angle Spray angle in degrees. 0 = center field, positive = left
#'   field, negative = right field.
#' @param handedness Batter handedness: `"R"` or `"L"`.
#' @param temp_f Temperature in degrees Fahrenheit.
#' @param elev_ft Elevation above sea level in feet.
#' @param relative_humidity Relative humidity as a percentage (0–100).
#' @param wind_velo Wind speed in mph.
#' @param wind_direction Wind direction in degrees (same convention as
#'   `spray_angle`). Represents the direction the wind is blowing *toward*
#'   (0 = out to center field, 180 = in from center).
#' @param mass Ball mass in ounces. Overrides the `ball` preset.
#' @param circumference Ball circumference in inches. Overrides the `ball` preset.
#' @param ball Ball type: `"baseball"` (default) or `"softball"`. Sets mass and
#'   circumference to fast-pitch softball values (6.625 oz, 12.0625 in) when
#'   `"softball"`. Ignored for any argument explicitly supplied via `mass` or
#'   `circumference`. May be a length-`n` vector to vary ball type per row.
#' @param id Row key. Default is `seq_along(exit_velo)` (1-indexed integers).
#'   Pass a character or integer vector of the same length as the inputs to use
#'   custom identifiers. The `id` column in the output matches the `id` column
#'   in [simulate_trajectory()]`$trajectory`, so the two frames join cleanly.
#'
#' @returns A [tibble::tibble()] with exactly `n` rows, in input order:
#'   \describe{
#'     \item{`id`}{Row key (integer or caller-supplied).}
#'     \item{`distance`}{Horizontal carry in feet at `z = 0` landing.}
#'     \item{`bearing`}{Landing direction in degrees (`+left` convention).}
#'     \item{`hangtime`}{Time of flight in seconds.}
#'     \item{`max_height`}{Peak height in feet.}
#'     \item{`x_land`}{Landing lateral coordinate in feet.}
#'     \item{`y_land`}{Landing forward coordinate in feet.}
#'     \item{`end_speed`}{Ball speed at landing in mph.}
#'     \item{`descent_angle`}{Angle below horizontal at landing in degrees.}
#'   }
#'   Rows with any `NA` input yield an all-`NA` metrics row with `id` retained.
#'   `result$distance` on a single-row result returns a length-1 numeric, so
#'   existing scalar call sites continue to work.
#'
#' @details
#' Implements the physics-based trajectory model of Alan Nathan, incorporating
#' air resistance, Magnus effect from ball spin, and environmental factors.
#' Uses Euler integration at a fixed internal step of 0.01 s. The landing row
#' is interpolated to the exact `z = 0` crossing.
#'
#' Uses the same integrator as [simulate_trajectory()]; both functions return
#' identical metrics for the same input.
#'
#' @seealso [simulate_trajectory()]
#'
#' @references
#' Nathan, A.M. (2017). *Analysis of Baseball Trajectories.*
#' \url{https://baseball.physics.illinois.edu/TrajectoryAnalysis.pdf}
#'
#' Nathan, A.M. (2021). *Trajectory Calculator 3D Version.*
#' \url{https://baseball.physics.illinois.edu/trajectory-calculator-new3D.html}
#'
#' @examples
#' # Single ball
#' simulate_endpoint(exit_velo = 105, launch_angle = 28)
#'
#' # Vectorised batch — no rowwise() needed
#' simulate_endpoint(
#'   exit_velo    = c(105, 95, 85),
#'   launch_angle = c(28, 15, 35),
#'   spray_angle  = c(4, 25, -10),
#'   handedness   = "R"
#' )
#'
#' # Splice directly into a data frame
#' \dontrun{
#' library(dplyr)
#' batted_balls |>
#'   mutate(simulate_endpoint(exit_velo, launch_angle, spray_angle,
#'                            handedness = stand))
#' }
#'
#' @export
simulate_endpoint <- function(exit_velo, launch_angle,
                               spray_angle = 0, handedness = "R",
                               temp_f = 70, elev_ft = 15,
                               relative_humidity = 50,
                               wind_velo = 0, wind_direction = 0,
                               mass = NULL, circumference = NULL,
                               ball = "baseball",
                               id = NULL) {
  ball <- .validate_ball(ball)

  args <- .recycle_inputs(list(
    exit_velo         = exit_velo,
    launch_angle      = launch_angle,
    spray_angle       = spray_angle,
    handedness        = handedness,
    temp_f            = temp_f,
    elev_ft           = elev_ft,
    relative_humidity = relative_humidity,
    wind_velo         = wind_velo,
    wind_direction    = wind_direction,
    ball              = ball
  ))
  n <- length(args[[1L]])

  bp <- .resolve_mass_circ(args$ball, mass, circumference, n)
  args$mass          <- bp$mass
  args$circumference <- bp$circumference

  if (is.null(id)) id <- seq_len(n)
  if (length(id) != n)
    stop(sprintf("id must have length %d (same as the inputs)", n), call. = FALSE)

  results <- vector("list", n)
  for (i in seq_len(n)) {
    row <- lapply(args, `[[`, i)
    if (anyNA(unlist(row[c("exit_velo","launch_angle","spray_angle","handedness",
                           "temp_f","elev_ft","relative_humidity",
                           "wind_velo","wind_direction","mass","circumference")]))) {
      results[[i]] <- .na_endpoint_row()
      next
    }
    results[[i]] <- tryCatch(
      simulate_trajectory_cpp(
        exit         = row$exit_velo,
        launch_angle = row$launch_angle,
        spray_angle  = row$spray_angle,
        temp_f       = row$temp_f,
        elev_ft      = row$elev_ft,
        handedness   = row$handedness,
        RH           = row$relative_humidity,
        vwind        = row$wind_velo,
        phiwind      = row$wind_direction,
        mass         = row$mass,
        circ         = row$circumference,
        full_traj    = FALSE
      ),
      error = function(e) {
        warning(sprintf("id %s: %s", id[i], conditionMessage(e)), call. = FALSE)
        .na_endpoint_row()
      }
    )
  }

  tibble::tibble(
    id            = id,
    distance      = .pull_dbl(results, "distance"),
    bearing       = .pull_dbl(results, "bearing"),
    hangtime      = .pull_dbl(results, "hangtime"),
    max_height    = .pull_dbl(results, "max_height"),
    x_land        = .pull_dbl(results, "x"),
    y_land        = .pull_dbl(results, "y"),
    end_speed     = .pull_dbl(results, "end_speed"),
    descent_angle = .pull_dbl(results, "descent_angle")
  )
}
