#' Simulate batted ball flight — full trajectory
#'
#' @description
#' `simulate_trajectory()` returns landing metrics and full flight paths for
#' one or more batted balls. Inputs are vectorised: pass length-`n` vectors and
#' receive an `n`-row endpoint tibble alongside a long trajectory tibble.
#' Length-1 arguments are recycled to `n`; any other length mismatch is an error.
#'
#' @inheritParams simulate_endpoint
#'
#' @returns A named list with two elements:
#'   \describe{
#'     \item{`endpoint`}{A [tibble::tibble()] with `n` rows, identical in
#'       structure and values to [simulate_endpoint()] for the same input:
#'       `id`, `distance` (ft), `bearing` (deg), `hangtime` (s),
#'       `max_height` (ft), `x` (ft), `y` (ft), `end_speed` (mph),
#'       `descent_angle` (deg).}
#'     \item{`trajectory`}{A long [tibble::tibble()] with one row per
#'       `(id, timestep)`, sorted by `id` then `t`. Columns:
#'       `id`, `t` (s), `x` (ft), `y` (ft), `z` (ft), `dist` (ft),
#'       `vx` (ft/s), `vy` (ft/s), `vz` (ft/s), `speed` (ft/s).
#'       The final row per `id` is interpolated to exactly `z = 0`, so
#'       `dist` on the last row equals `endpoint$distance` for the same `id`.
#'       `dist` is measured from the contact point, so it starts at 0.}
#'   }
#'   `simulate_trajectory()` always returns this two-element list; the return
#'   type never depends on argument values.
#'   NA-input `id`s appear in `endpoint` as all-`NA` rows and are absent from
#'   `trajectory` (a warning lists the affected `id`s).
#'
#' @details
#' Uses the same integrator as [simulate_endpoint()]; the `endpoint` element is
#' guaranteed to be identical to [simulate_endpoint()] for the same inputs.
#'
#' @seealso [simulate_endpoint()]
#'
#' @references
#' Nathan, A.M. (2017). *Analysis of Baseball Trajectories.*
#' \url{https://baseball.physics.illinois.edu/TrajectoryAnalysis.pdf}
#'
#' Nathan, A.M. (2021). *Trajectory Calculator 3D Version.*
#' \url{https://baseball.physics.illinois.edu/trajectory-calculator-new3D.html}
#'
#' @examples
#' res <- simulate_trajectory(exit_velo = 105, launch_angle = 28)
#' res$endpoint
#' head(res$trajectory)
#'
#' # Join endpoint and trajectory on id
#' \dontrun{
#' dplyr::left_join(res$trajectory, res$endpoint, by = "id")
#' }
#'
#' # Plot the flight path
#' with(res$trajectory, plot(y, z, type = "l",
#'      xlab = "Distance (ft)", ylab = "Height (ft)"))
#'
#' @export
simulate_trajectory <- function(exit_velo, launch_angle,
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

  ep_rows   <- vector("list", n)
  traj_list <- vector("list", n)
  na_ids    <- character(0L)

  for (i in seq_len(n)) {
    row <- lapply(args, `[[`, i)
    if (anyNA(unlist(row[c("exit_velo","launch_angle","spray_angle","handedness",
                           "temp_f","elev_ft","relative_humidity",
                           "wind_velo","wind_direction","mass","circumference")]))) {
      ep_rows[[i]]   <- .na_endpoint_row()
      traj_list[[i]] <- NULL
      na_ids <- c(na_ids, as.character(id[i]))
      next
    }
    res <- tryCatch(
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
        full_traj    = TRUE
      ),
      error = function(e) {
        warning(sprintf("id %s: %s", id[i], conditionMessage(e)), call. = FALSE)
        NULL
      }
    )
    if (is.null(res)) {
      ep_rows[[i]]   <- .na_endpoint_row()
      traj_list[[i]] <- NULL
      na_ids <- c(na_ids, as.character(id[i]))
      next
    }

    ep_rows[[i]] <- res[c("distance","bearing","hangtime","max_height",
                           "x","y","end_speed","descent_angle")]

    df       <- as.data.frame(res$trajectory)
    df$id    <- id[i]
    traj_list[[i]] <- df
  }

  if (length(na_ids) > 0L) {
    warning(sprintf(
      "NA or invalid inputs: id(s) %s omitted from $trajectory",
      paste(na_ids, collapse = ", ")
    ), call. = FALSE)
  }

  # ── Endpoint tibble ──────────────────────────────────────────────────────────
  endpoint <- tibble::tibble(
    id            = id,
    distance      = .pull_dbl(ep_rows, "distance"),
    bearing       = .pull_dbl(ep_rows, "bearing"),
    hangtime      = .pull_dbl(ep_rows, "hangtime"),
    max_height    = .pull_dbl(ep_rows, "max_height"),
    x_land        = .pull_dbl(ep_rows, "x"),
    y_land        = .pull_dbl(ep_rows, "y"),
    end_speed     = .pull_dbl(ep_rows, "end_speed"),
    descent_angle = .pull_dbl(ep_rows, "descent_angle")
  )

  # ── Trajectory tibble ────────────────────────────────────────────────────────
  valid <- Filter(Negate(is.null), traj_list)
  if (length(valid) == 0L) {
    trajectory <- tibble::tibble(
      id = id[integer(0L)], t = numeric(0L), x = numeric(0L), y = numeric(0L),
      z = numeric(0L), dist = numeric(0L),
      vx = numeric(0L), vy = numeric(0L), vz = numeric(0L), speed = numeric(0L)
    )
  } else {
    raw <- do.call(rbind, valid)
    ord <- order(raw$id, raw$t)
    trajectory <- tibble::as_tibble(
      raw[ord, c("id","t","x","y","z","dist","vx","vy","vz","speed")]
    )
  }

  list(endpoint = endpoint, trajectory = trajectory)
}
