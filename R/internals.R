# Ball-type presets (mass oz, circumference inches)
.BALL_PRESETS <- list(
  baseball = list(mass = 5.125, circumference = 9.125),
  softball = list(mass = 6.625, circumference = 12.0625)
)

# Validate ball argument — accepts length-1 (with partial matching) or length-n.
.validate_ball <- function(ball) {
  if (length(ball) == 1L) {
    match.arg(ball, c("baseball", "softball"))
  } else {
    invalid <- !ball %in% c("baseball", "softball")
    if (any(invalid)) {
      stop(sprintf(
        "ball must be 'baseball' or 'softball'; invalid value(s): %s",
        paste(unique(ball[invalid]), collapse = ", ")
      ), call. = FALSE)
    }
    ball
  }
}

# Resolve mass/circumference per-row from per-row ball preset + explicit overrides.
# ball_vec: validated character vector of length n.
# mass, circumference: NULL (use preset per row) or numeric (length 1 or n).
.resolve_mass_circ <- function(ball_vec, mass, circumference, n) {
  if (!is.null(mass)) {
    if (length(mass) == 1L) mass <- rep(mass, n)
    else if (length(mass) != n)
      stop(sprintf("mass must have length 1 or %d", n), call. = FALSE)
  } else {
    mass <- vapply(ball_vec, function(b) .BALL_PRESETS[[b]]$mass, numeric(1L))
  }
  if (!is.null(circumference)) {
    if (length(circumference) == 1L) circumference <- rep(circumference, n)
    else if (length(circumference) != n)
      stop(sprintf("circumference must have length 1 or %d", n), call. = FALSE)
  } else {
    circumference <- vapply(ball_vec, function(b) .BALL_PRESETS[[b]]$circumference, numeric(1L))
  }
  list(mass = mass, circumference = circumference)
}

# Validate that all args are length 1 or length n; recycle length-1 to n.
# `args` is a named list of vectors.
.recycle_inputs <- function(args) {
  lens <- vapply(args, length, integer(1L))
  n    <- max(lens)
  bad  <- lens != 1L & lens != n
  if (any(bad)) {
    stop(sprintf(
      "length mismatch for argument(s): %s (expected length 1 or %d)",
      paste(names(args)[bad], collapse = ", "), n
    ), call. = FALSE)
  }
  lapply(args, function(x) if (length(x) == 1L) rep(x, n) else x)
}

# Skeleton for an all-NA endpoint row (used when any input for that row is NA).
.na_endpoint_row <- function() {
  list(
    distance      = NA_real_,
    bearing       = NA_real_,
    hangtime      = NA_real_,
    max_height    = NA_real_,
    x             = NA_real_,
    y             = NA_real_,
    end_speed     = NA_real_,
    descent_angle = NA_real_
  )
}

# Extract a named double field from every element of a result list.
.pull_dbl <- function(lst, field) {
  vapply(lst, function(r) {
    v <- r[[field]]
    if (is.null(v)) NA_real_ else as.double(v)
  }, numeric(1L))
}
