#' Simulate batted ball flight — full trajectory
#'
#' @description
#' `simulate_trajectory()` returns the flight path for one or more batted balls
#' as a single long data frame — one row per `(bbe_id, timestep)`. Inputs are
#' vectorised: pass length-`n` vectors and receive a long-format data frame.
#' Length-1 arguments are recycled to `n`; any other length mismatch is an error.
#'
#' To get landing metrics alongside the path, call [simulate_endpoint()] with
#' the same inputs and join on `bbe_id`:
#'
#' ```r
#' ends <- simulate_endpoint(ev, la, spray)
#' traj <- simulate_trajectory(ev, la, spray)
#' dplyr::left_join(traj, ends, by = "bbe_id")
#' ```
#'
#' @inheritParams simulate_endpoint
#' @param bbe_id Row key. Default (argument omitted or `NULL`): generated as the
#'   input row position (1-indexed integers). Pass a character or integer vector
#'   to supply custom identifiers. `bbe_id = NULL` is not honored here — the
#'   column is always present as the leading grouping key (it is the only thing
#'   separating one ball's rows from another's in the stacked long frame).
#'
#' @returns A long `data.frame` with one row per `(bbe_id, timestep)`,
#'   sorted by `bbe_id` then `t`. Columns (in order):
#'   \describe{
#'     \item{`bbe_id`}{**Leading** grouping key — always present.}
#'     \item{`t`}{Time in seconds (0, 0.01, 0.02, …).}
#'     \item{`x`}{Lateral position in feet.}
#'     \item{`y`}{Forward position in feet (starts at contact offset ~2 ft).}
#'     \item{`z`}{Height in feet (starts at ~3 ft, ends at exactly 0).}
#'     \item{`dist`}{Horizontal carry from home in feet (`sqrt(x²+y²)`).}
#'     \item{`vx`}{Lateral velocity in ft/s.}
#'     \item{`vy`}{Forward velocity in ft/s.}
#'     \item{`vz`}{Vertical velocity in ft/s.}
#'     \item{`speed`}{`sqrt(vx²+vy²+vz²)` in ft/s.}
#'   }
#'   The final row per `bbe_id` is interpolated to exactly `z = 0`, so `dist`
#'   on the last row equals `simulate_endpoint()`'s `distance` for the same
#'   input. NA-input `bbe_id`s produce no rows and emit a warning.
#'
#' @details
#' Uses the same integrator as [simulate_endpoint()]; the last-row `dist` in the
#' trajectory is guaranteed to match `simulate_endpoint()`'s `distance` for the
#' same input.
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
#' # Single ball — returns a data frame
#' traj <- simulate_trajectory(exit_velo = 105, launch_angle = 28)
#' head(traj)
#'
#' # Plot the flight path
#' with(traj, plot(y, z, type = "l",
#'      xlab = "Distance (ft)", ylab = "Height (ft)"))
#'
#' # Landing metrics + path
#' \dontrun{
#' ends <- simulate_endpoint(exit_velo = 105, launch_angle = 28)
#' traj <- simulate_trajectory(exit_velo = 105, launch_angle = 28)
#' dplyr::left_join(traj, ends, by = "bbe_id")
#' }
#'
#' @export
simulate_trajectory <- function(exit_velo, launch_angle,
                                 spray_angle = 0, handedness = "R",
                                 temp_f = 70, elev_ft = 15,
                                 relative_humidity = 50,
                                 wind_velo = 0, wind_direction = 0,
                                 mass_oz = NULL, circumference_in = NULL,
                                 ball = "baseball",
                                 bbe_id = NULL) {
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

  bp <- .resolve_mass_circ(args$ball, mass_oz, circumference_in, n)
  args$mass_oz          <- bp$mass_oz
  args$circumference_in <- bp$circumference_in

  # bbe_id = NULL (default or explicit) → auto-generate; always present
  if (is.null(bbe_id)) {
    bbe_id <- seq_len(n)
  } else if (length(bbe_id) != n) {
    stop(sprintf("bbe_id must have length %d (same as the inputs)", n), call. = FALSE)
  }

  traj_list <- vector("list", n)
  na_ids    <- character(0L)

  for (i in seq_len(n)) {
    row <- lapply(args, `[[`, i)
    if (anyNA(unlist(row[c("exit_velo","launch_angle","spray_angle","handedness",
                           "temp_f","elev_ft","relative_humidity",
                           "wind_velo","wind_direction","mass_oz","circumference_in")]))) {
      traj_list[[i]] <- NULL
      na_ids <- c(na_ids, as.character(bbe_id[i]))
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
        mass         = row$mass_oz,
        circ         = row$circumference_in,
        full_traj    = TRUE
      ),
      error = function(e) {
        warning(sprintf("bbe_id %s: %s", bbe_id[i], conditionMessage(e)), call. = FALSE)
        NULL
      }
    )
    if (is.null(res)) {
      traj_list[[i]] <- NULL
      na_ids <- c(na_ids, as.character(bbe_id[i]))
      next
    }

    df        <- as.data.frame(res$trajectory)
    df$bbe_id <- bbe_id[i]
    traj_list[[i]] <- df
  }

  if (length(na_ids) > 0L) {
    warning(sprintf(
      "NA or invalid inputs: bbe_id(s) %s omitted from trajectory",
      paste(na_ids, collapse = ", ")
    ), call. = FALSE)
  }

  valid <- Filter(Negate(is.null), traj_list)
  if (length(valid) == 0L) {
    return(data.frame(
      bbe_id = bbe_id[integer(0L)],
      t = numeric(0L), x = numeric(0L), y = numeric(0L),
      z = numeric(0L), dist = numeric(0L),
      vx = numeric(0L), vy = numeric(0L), vz = numeric(0L), speed = numeric(0L)
    ))
  }

  raw <- do.call(rbind, valid)
  ord <- order(raw$bbe_id, raw$t)
  result <- raw[ord, c("bbe_id","t","x","y","z","dist","vx","vy","vz","speed")]
  rownames(result) <- NULL
  result
}
