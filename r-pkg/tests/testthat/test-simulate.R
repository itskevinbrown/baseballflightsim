library(baseballflightsim)

# ── Type stability ─────────────────────────────────────────────────────────────

test_that("simulate_endpoint returns a data.frame for n=1", {
  res <- simulate_endpoint(105, 28)
  expect_s3_class(res, "data.frame")
  expect_equal(nrow(res), 1L)
  expect_named(res, c("distance","bearing","hangtime","max_height",
                       "x_land","y_land","end_speed","descent_angle","bbe_id"))
})

test_that("bbe_id is the last column in simulate_endpoint", {
  res <- simulate_endpoint(105, 28)
  expect_equal(names(res)[ncol(res)], "bbe_id")
})

test_that("simulate_trajectory returns a data.frame, not a list", {
  res <- simulate_trajectory(105, 28)
  expect_s3_class(res, "data.frame")
  # Confirm it is NOT a named list with $endpoint / $trajectory
  expect_false("endpoint"   %in% names(res))
  expect_false("trajectory" %in% names(res))
  expect_gt(nrow(res), 0L)
})

test_that("trajectory has correct column names and bbe_id is first", {
  res <- simulate_trajectory(105, 28)
  expect_named(res, c("bbe_id","t","x","y","z","dist","vx","vy","vz","speed"))
  expect_equal(names(res)[1L], "bbe_id")
})

# ── bbe_id contract ───────────────────────────────────────────────────────────

test_that("bbe_id present by default in simulate_endpoint", {
  res <- simulate_endpoint(105, 28)
  expect_true("bbe_id" %in% names(res))
  expect_equal(res$bbe_id, 1L)
})

test_that("simulate_endpoint with bbe_id = NULL omits the column", {
  res <- simulate_endpoint(105, 28, bbe_id = NULL)
  expect_false("bbe_id" %in% names(res))
  # All metric columns still present
  expect_true("distance" %in% names(res))
})

test_that("simulate_trajectory always includes bbe_id even when NULL passed", {
  res <- simulate_trajectory(105, 28, bbe_id = NULL)
  expect_true("bbe_id" %in% names(res))
})

test_that("custom character bbe_id is preserved in both functions", {
  ids <- c("play_001", "play_002")
  ep   <- simulate_endpoint(c(105, 95), c(28, 20), bbe_id = ids)
  traj <- simulate_trajectory(c(105, 95), c(28, 20), bbe_id = ids)
  expect_equal(ep$bbe_id, ids)
  expect_true(all(unique(traj$bbe_id) %in% ids))
})

test_that("bbe_id length mismatch raises error in simulate_endpoint", {
  expect_error(
    simulate_endpoint(c(105, 95), c(28, 20), bbe_id = 1:3),
    "bbe_id"
  )
})

test_that("bbe_id length mismatch raises error in simulate_trajectory", {
  expect_error(
    simulate_trajectory(c(105, 95), c(28, 20), bbe_id = 1:3),
    "bbe_id"
  )
})

# ── Vectorisation ──────────────────────────────────────────────────────────────

test_that("simulate_endpoint is vectorised (n > 1)", {
  res <- simulate_endpoint(c(105, 95, 85), c(28, 20, 35))
  expect_s3_class(res, "data.frame")
  expect_equal(nrow(res), 3L)
  expect_equal(res$bbe_id, 1:3)
  expect_true(all(!is.na(res$distance)))
})

test_that("simulate_trajectory is vectorised (n > 1)", {
  res <- simulate_trajectory(c(105, 95), c(28, 20))
  expect_true(all(c(1L, 2L) %in% unique(res$bbe_id)))
})

test_that("simulate_endpoint recycles length-1 args", {
  res <- simulate_endpoint(c(105, 95, 85), c(28, 20, 35), handedness = "R")
  expect_equal(nrow(res), 3L)
})

# ── Recycling errors ───────────────────────────────────────────────────────────

test_that("length mismatch (non-conforming, non-1) raises error", {
  expect_error(
    simulate_endpoint(c(105, 95), c(28, 20, 35)),
    "length mismatch"
  )
})

test_that("length mismatch in simulate_trajectory raises error", {
  expect_error(
    simulate_trajectory(c(105, 95), c(28, 20, 35)),
    "length mismatch"
  )
})

# ── Cross-check: trajectory last-row dist == endpoint distance ────────────────

test_that("simulate_trajectory last-row dist == simulate_endpoint distance", {
  ev <- 100; la <- 30; sa <- 10
  ep   <- simulate_endpoint(ev, la, spray_angle = sa)
  traj <- simulate_trajectory(ev, la, spray_angle = sa)
  expect_equal(traj$dist[nrow(traj)], ep$distance, tolerance = 1e-10)
})

test_that("cross-check holds for n > 1", {
  evs <- c(105, 90, 78)
  las <- c(28, 22, 38)
  ep   <- simulate_endpoint(evs, las)
  traj <- simulate_trajectory(evs, las)
  for (id in 1:3) {
    rows      <- traj[traj$bbe_id == id, ]
    last_dist <- rows$dist[nrow(rows)]
    expect_equal(last_dist, ep$distance[id], tolerance = 1e-10,
                 label = paste0("bbe_id=", id))
  }
})

test_that("cross-check holds for same env params", {
  ep   <- simulate_endpoint(105, 28, spray_angle = 5, temp_f = 85,
                             relative_humidity = 60, wind_velo = 8,
                             wind_direction = 45)
  traj <- simulate_trajectory(105, 28, spray_angle = 5, temp_f = 85,
                               relative_humidity = 60, wind_velo = 8,
                               wind_direction = 45)
  expect_equal(traj$dist[nrow(traj)], ep$distance, tolerance = 1e-10)
})

# ── Landing-row interpolation ─────────────────────────────────────────────────

test_that("trajectory final row has z = 0 exactly", {
  traj <- simulate_trajectory(105, 28)
  expect_equal(traj$z[nrow(traj)], 0, tolerance = 1e-12)
})

test_that("trajectory last (x, y) is consistent with dist", {
  traj <- simulate_trajectory(105, 28)
  last <- traj[nrow(traj), ]
  computed_dist <- sqrt(last$x^2 + last$y^2)
  expect_equal(computed_dist, last$dist, tolerance = 1e-10)
})

# ── Trajectory speed column ───────────────────────────────────────────────────

test_that("trajectory speed == sqrt(vx^2 + vy^2 + vz^2)", {
  traj <- simulate_trajectory(100, 30)
  expected <- sqrt(traj$vx^2 + traj$vy^2 + traj$vz^2)
  expect_equal(traj$speed, expected, tolerance = 1e-10)
})

# ── Ball type ─────────────────────────────────────────────────────────────────

test_that("ball='softball' differs from baseball for identical kinematics", {
  bb <- simulate_endpoint(80, 25, ball = "baseball")
  sb <- simulate_endpoint(80, 25, ball = "softball")
  expect_false(isTRUE(all.equal(bb$distance, sb$distance, tolerance = 0.01)))
})

test_that("ball='softball' matches explicit softball mass/circumference", {
  sb_ball   <- simulate_endpoint(80, 25, ball = "softball")
  sb_manual <- simulate_endpoint(80, 25, mass_oz = 6.625, circumference_in = 12.0625)
  expect_equal(sb_ball$distance, sb_manual$distance, tolerance = 1e-12)
})

test_that("explicit mass/circumference overrides ball preset", {
  bb            <- simulate_endpoint(80, 25, ball = "baseball")
  sb_overridden <- simulate_endpoint(80, 25, ball = "softball",
                                      mass_oz = 5.125, circumference_in = 9.125)
  expect_equal(bb$distance, sb_overridden$distance, tolerance = 1e-12)
})

# ── NA handling ───────────────────────────────────────────────────────────────

test_that("NA exit_velo in endpoint produces all-NA metrics row, bbe_id retained", {
  res <- simulate_endpoint(c(105, NA, 85), c(28, 20, 35))
  expect_equal(nrow(res), 3L)
  expect_equal(res$bbe_id, 1:3)
  metric_cols <- setdiff(names(res), "bbe_id")
  expect_true(all(is.na(res[2, metric_cols])))
  expect_false(is.na(res$distance[1]))
  expect_false(is.na(res$distance[3]))
})

test_that("NA in any field produces NA endpoint row", {
  res <- simulate_endpoint(c(105, 95), c(NA, 20))
  expect_true(is.na(res$distance[1]))
  expect_false(is.na(res$distance[2]))
})

test_that("NA input omitted from trajectory with a warning", {
  expect_warning(
    traj <- simulate_trajectory(c(105, NA, 85), c(28, 20, 35)),
    regexp = "NA"
  )
  expect_false(2L %in% unique(traj$bbe_id))
  expect_true(1L %in% unique(traj$bbe_id))
  expect_true(3L %in% unique(traj$bbe_id))
})

# ── Velocity units (mph) ─────────────────────────────────────────────────────

test_that("trajectory speed at t=0 equals exit_velo (mph)", {
  ev <- 105
  traj <- simulate_trajectory(ev, 28)
  expect_equal(traj$speed[1L], ev, tolerance = 1e-6)
})

test_that("trajectory last-row speed matches endpoint end_speed", {
  ep   <- simulate_endpoint(100, 30)
  traj <- simulate_trajectory(100, 30)
  expect_equal(traj$speed[nrow(traj)], ep$end_speed, tolerance = 1e-10)
})

# ── end_speed / descent_angle sanity ─────────────────────────────────────────

test_that("end_speed is positive and less than exit_velo (energy lost to drag)", {
  res <- simulate_endpoint(100, 30)
  expect_gt(res$end_speed, 0)
  expect_lt(res$end_speed, 100)
})

test_that("descent_angle is positive (ball descending at landing)", {
  res <- simulate_endpoint(100, 30)
  expect_gt(res$descent_angle, 0)
})
