library(baseballflightsim)

# ── Type stability ─────────────────────────────────────────────────────────────

test_that("simulate_endpoint returns a tibble for n=1", {
  res <- simulate_endpoint(105, 28)
  expect_s3_class(res, "tbl_df")
  expect_equal(nrow(res), 1L)
  expect_named(res, c("id","distance","bearing","hangtime","max_height",
                       "x_land","y_land","end_speed","descent_angle"))
})

test_that("simulate_trajectory always returns list(endpoint, trajectory)", {
  res <- simulate_trajectory(105, 28)
  expect_type(res, "list")
  expect_named(res, c("endpoint", "trajectory"))
  expect_s3_class(res$endpoint, "tbl_df")
  expect_s3_class(res$trajectory, "tbl_df")
  expect_equal(nrow(res$endpoint), 1L)
})

test_that("trajectory has correct column names", {
  res <- simulate_trajectory(105, 28)
  expect_named(res$trajectory,
               c("id","t","x","y","z","dist","vx","vy","vz","speed"))
})

# ── Vectorisation ──────────────────────────────────────────────────────────────

test_that("simulate_endpoint is vectorised (n > 1)", {
  res <- simulate_endpoint(c(105, 95, 85), c(28, 20, 35))
  expect_s3_class(res, "tbl_df")
  expect_equal(nrow(res), 3L)
  expect_equal(res$id, 1:3)
  expect_true(all(!is.na(res$distance)))
})

test_that("simulate_trajectory is vectorised (n > 1)", {
  res <- simulate_trajectory(c(105, 95), c(28, 20))
  expect_equal(nrow(res$endpoint), 2L)
  expect_equal(sort(unique(res$trajectory$id)), 1:2)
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

# ── Parity: endpoint == simulate_trajectory$endpoint ─────────────────────────

test_that("simulate_endpoint and simulate_trajectory$endpoint are identical", {
  ep  <- simulate_endpoint(105, 28, spray_angle = 5, temp_f = 85,
                            relative_humidity = 60, wind_velo = 8,
                            wind_direction = 45)
  res <- simulate_trajectory(105, 28, spray_angle = 5, temp_f = 85,
                              relative_humidity = 60, wind_velo = 8,
                              wind_direction = 45)
  metric_cols <- setdiff(names(ep), "id")
  for (col in metric_cols) {
    expect_equal(ep[[col]], res$endpoint[[col]], tolerance = 1e-12,
                 label = col)
  }
})

test_that("parity holds for n > 1", {
  evs <- c(105, 90, 78)
  las <- c(28, 22, 38)
  ep  <- simulate_endpoint(evs, las)
  res <- simulate_trajectory(evs, las)
  expect_equal(ep$distance,   res$endpoint$distance,   tolerance = 1e-12)
  expect_equal(ep$bearing,    res$endpoint$bearing,     tolerance = 1e-12)
  expect_equal(ep$end_speed,  res$endpoint$end_speed,   tolerance = 1e-12)
})

# ── Landing-row interpolation ─────────────────────────────────────────────────

test_that("trajectory final row has z = 0 exactly", {
  res  <- simulate_trajectory(105, 28)
  traj <- res$trajectory
  last_z <- traj$z[nrow(traj)]
  expect_equal(last_z, 0, tolerance = 1e-12)
})

test_that("trajectory last dist equals endpoint distance", {
  res  <- simulate_trajectory(100, 30, spray_angle = 10)
  traj <- res$trajectory
  last_dist <- traj$dist[nrow(traj)]
  expect_equal(last_dist, res$endpoint$distance, tolerance = 1e-10)
})

test_that("trajectory last (x, y) is consistent with dist", {
  res  <- simulate_trajectory(105, 28)
  traj <- res$trajectory
  last <- traj[nrow(traj), ]
  # dist is measured from contact point (x0=0, y0=2)
  computed_dist <- sqrt(last$x^2 + (last$y - 2)^2)
  expect_equal(computed_dist, last$dist, tolerance = 1e-10)
})

# ── Trajectory speed column ───────────────────────────────────────────────────

test_that("trajectory speed == sqrt(vx^2 + vy^2 + vz^2)", {
  res  <- simulate_trajectory(100, 30)
  traj <- res$trajectory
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
  sb_manual <- simulate_endpoint(80, 25, mass = 6.625, circumference = 12.0625)
  expect_equal(sb_ball$distance, sb_manual$distance, tolerance = 1e-12)
})

test_that("explicit mass/circumference overrides ball preset", {
  # Passing baseball dimensions explicitly with ball='softball' should give
  # the same result as ball='baseball'
  bb         <- simulate_endpoint(80, 25, ball = "baseball")
  sb_overridden <- simulate_endpoint(80, 25, ball = "softball",
                                      mass = 5.125, circumference = 9.125)
  expect_equal(bb$distance, sb_overridden$distance, tolerance = 1e-12)
})

# ── NA handling ───────────────────────────────────────────────────────────────

test_that("NA exit_velo produces all-NA metrics row, id retained", {
  res <- simulate_endpoint(c(105, NA, 85), c(28, 20, 35))
  expect_equal(nrow(res), 3L)
  expect_equal(res$id, 1:3)
  expect_true(all(is.na(res[2, setdiff(names(res), "id")])))
  expect_false(is.na(res$distance[1]))
  expect_false(is.na(res$distance[3]))
})

test_that("NA in any field (not just exit_velo) produces NA row", {
  res <- simulate_endpoint(c(105, 95), c(NA, 20))
  expect_true(is.na(res$distance[1]))
  expect_false(is.na(res$distance[2]))
})

test_that("NA input omitted from trajectory with a warning", {
  expect_warning(
    res <- simulate_trajectory(c(105, NA, 85), c(28, 20, 35)),
    regexp = "NA"
  )
  expect_equal(nrow(res$endpoint), 3L)
  traj_ids <- unique(res$trajectory$id)
  expect_false(2L %in% traj_ids)
  expect_true(1L %in% traj_ids)
  expect_true(3L %in% traj_ids)
})

# ── Custom id ─────────────────────────────────────────────────────────────────

test_that("character id is preserved in endpoint and trajectory", {
  ids <- c("play_001", "play_002")
  res <- simulate_trajectory(c(105, 95), c(28, 20), id = ids)
  expect_equal(res$endpoint$id, ids)
  expect_true(all(unique(res$trajectory$id) %in% ids))
})

test_that("id length mismatch raises error", {
  expect_error(
    simulate_endpoint(c(105, 95), c(28, 20), id = 1:3),
    "id must have length"
  )
})

# ── end_speed sanity ──────────────────────────────────────────────────────────

test_that("end_speed is positive and less than exit_velo (energy lost to drag)", {
  res <- simulate_endpoint(100, 30)
  expect_gt(res$end_speed, 0)
  expect_lt(res$end_speed, 100)
})

test_that("descent_angle is positive (ball descending at landing)", {
  res <- simulate_endpoint(100, 30)
  expect_gt(res$descent_angle, 0)
})
