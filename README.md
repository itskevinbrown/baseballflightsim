# baseballflightsim

An R package for simulating physics-based flight trajectories of batted baseballs and softballs. Built on the trajectory model developed by Alan Nathan, incorporating air resistance, Magnus effect from ball spin, and environmental factors.

## Installation

```r
devtools::install_github("kpbrown01/baseballflightsim")
```

## Overview

Two functions, one shared integrator:

| Function | Returns |
|---|---|
| `simulate_endpoint()` | Tibble — one row of landing metrics per input |
| `simulate_trajectory()` | Long tibble — one row per `(bbe_id, timestep)` |

Both accept **vectorised inputs**: pass length-`n` vectors, get an `n`-row (or
long) tibble back. Length-1 arguments are recycled; mismatched lengths are an
error. `n = 1` still returns a tibble, never a bare scalar.

Ball type is a **parameter**, not a separate function: `ball = "softball"` applies
fast-pitch softball presets (6.625 oz, 12.0625 in circumference).

`simulate_trajectory()` returns the path only. Call both functions and join on
`bbe_id` to combine metrics with the path:

```r
ends <- simulate_endpoint(ev, la, spray)     # 1 row per ball
traj <- simulate_trajectory(ev, la, spray)   # long path
dplyr::left_join(traj, ends, by = "bbe_id")
```

## Quick start

```r
library(baseballflightsim)

# Single ball — returns a 1-row tibble; bbe_id appended as last column
simulate_endpoint(exit_velo = 105, launch_angle = 28)
#> # A tibble: 1 × 9
#>   distance bearing hangtime max_height x_land y_land end_speed descent_angle bbe_id
#>      <dbl>   <dbl>    <dbl>      <dbl>  <dbl>  <dbl>     <dbl>         <dbl>  <int>
#> 1     421.   0.823     5.08       97.4   6.07   423.      82.1          38.4      1
```

## API reference

### Parameters

All parameters shared between `simulate_endpoint()` and `simulate_trajectory()`.

| Parameter | Type | Default | Description |
|---|---|---|---|
| `exit_velo` | numeric | — | Exit velocity in mph |
| `launch_angle` | numeric | — | Launch angle in degrees above horizontal |
| `spray_angle` | numeric | `0` | Direction in degrees: 0 = center field, positive = left field, negative = right field |
| `handedness` | character | `"R"` | Batter handedness: `"R"` or `"L"` |
| `temp_f` | numeric | `70` | Temperature in °F |
| `elev_ft` | numeric | `15` | Elevation above sea level in feet |
| `relative_humidity` | numeric | `50` | Relative humidity as a percentage (0–100) |
| `wind_velo` | numeric | `0` | Wind speed in mph |
| `wind_direction` | numeric | `0` | Wind direction in degrees, same convention as `spray_angle`. Represents the direction the wind is blowing *toward* (0 = out to center, 180 = in from center) |
| `mass` | numeric | `5.125` (baseball) | Ball mass in ounces. Overrides `ball` preset |
| `circumference` | numeric | `9.125` (baseball) | Ball circumference in inches. Overrides `ball` preset |
| `ball` | character | `"baseball"` | `"baseball"` or `"softball"`. Sets mass/circumference presets. Accepts a length-`n` vector for per-row ball type |
| `bbe_id` | any | generated row position | Row key — see notes below |

**`bbe_id` notes:**
- `simulate_endpoint()`: on by default (generated 1-indexed integers, appended as the **last** column). Pass your own vector to use custom identifiers. Pass `bbe_id = NULL` to omit the column entirely (useful when splicing into a frame that already has a key).
- `simulate_trajectory()`: always present as the **first** column. `bbe_id = NULL` is not honored — the key is mandatory in the long frame to identify each ball's rows. Pass your own vector to use custom identifiers.
- The key is named `bbe_id` in both argument and output column, so `left_join(traj, ends, by = "bbe_id")` works without renaming.

### `simulate_endpoint()` return value

A tibble with exactly `n` rows:

| Column | Unit | Description |
|---|---|---|
| `distance` | ft | Horizontal carry at `z = 0` landing |
| `bearing` | deg | Landing direction (`+left` convention) |
| `hangtime` | s | Time of flight |
| `max_height` | ft | Peak height |
| `x_land` | ft | Landing lateral coordinate |
| `y_land` | ft | Landing forward coordinate |
| `end_speed` | mph | Ball speed at landing |
| `descent_angle` | deg | Angle below horizontal at landing |
| `bbe_id` | — | Row key — **last column**; omitted when `bbe_id = NULL` |

`result$distance` on a 1-row result returns a length-1 numeric — existing scalar call sites keep working.

### `simulate_trajectory()` return value

A long tibble, one row per `(bbe_id, timestep)`, sorted by `bbe_id` then `t`:

| Column | Unit | Description |
|---|---|---|
| `bbe_id` | — | Row key — **first column**; always present |
| `t` | s | Time (fixed 0.01 s step) |
| `x` | ft | Lateral position |
| `y` | ft | Forward position |
| `z` | ft | Height (starts at ~3 ft, ends exactly at 0) |
| `dist` | ft | Horizontal carry from contact point |
| `vx` | ft/s | Lateral velocity |
| `vy` | ft/s | Forward velocity |
| `vz` | ft/s | Vertical velocity |
| `speed` | ft/s | `sqrt(vx² + vy² + vz²)` |

The final row per `bbe_id` is interpolated to the exact `z = 0` crossing, so `dist` on the last row equals `simulate_endpoint()`'s `distance` to floating-point precision.

## Examples

### Vectorised batch

```r
simulate_endpoint(
  exit_velo    = c(105, 95, 85, 100),
  launch_angle = c(28, 15, 45, 8),
  spray_angle  = c(4, 25, -10, 5),
  handedness   = "R"
)
```

### Splice directly into a data frame

```r
library(dplyr)

batted_balls <- tibble::tribble(
  ~exit_velo, ~launch_angle, ~spray_angle, ~stand,
         105,            28,            4,    "R",
          95,            15,           25,    "L",
          85,            45,          -10,    "R",
         100,             8,            5,    "R"
)

# bbe_id = NULL keeps the spliced columns clean
batted_balls |>
  mutate(simulate_endpoint(exit_velo, launch_angle, spray_angle,
                           handedness = stand, bbe_id = NULL))
```

### Full trajectory

```r
traj <- simulate_trajectory(exit_velo = 105, launch_angle = 28)

head(traj)
#> # A tibble: 6 × 10
#>   bbe_id     t     x     y     z  dist    vx    vy     vz speed
#>    <int> <dbl> <dbl> <dbl> <dbl> <dbl> <dbl> <dbl>  <dbl> <dbl>
#> 1      1  0     0     2     3      0    1.08  154.   40.1   161.
#> ...

# Plot the flight path
plot(traj$y, traj$z, type = "l",
     xlab = "Distance (ft)", ylab = "Height (ft)")
```

### Landing metrics + full path

```r
ends <- simulate_endpoint(exit_velo = 105, launch_angle = 28)
traj <- simulate_trajectory(exit_velo = 105, launch_angle = 28)

# Join on bbe_id to annotate every timestep with endpoint metrics
dplyr::left_join(traj, ends, by = "bbe_id")
```

### Environmental effects

```r
# Sea level, standard conditions
simulate_endpoint(exit_velo = 100, launch_angle = 30)

# Denver (~5,200 ft elevation)
simulate_endpoint(exit_velo = 100, launch_angle = 30, elev_ft = 5190)

# Hot and humid
simulate_endpoint(exit_velo = 100, launch_angle = 30,
                  temp_f = 95, relative_humidity = 80)

# 10 mph headwind (blowing in from center)
simulate_endpoint(exit_velo = 100, launch_angle = 30,
                  wind_velo = 10, wind_direction = 180)
```

### Softball

```r
# Fast-pitch softball
simulate_endpoint(exit_velo = 80, launch_angle = 25, ball = "softball")

# Full softball trajectory
simulate_trajectory(exit_velo = 75, launch_angle = 30, ball = "softball")
```

## Physics model

Implements the Alan Nathan trajectory model:

- **Air density** — temperature, humidity, and elevation via standard atmospheric equations.
- **Drag** — speed- and spin-dependent drag coefficient that decays as the ball slows.
- **Magnus force** — backspin and sidespin estimated from launch angle, spray angle, and handedness.
- **Integration** — Euler method at a fixed 0.01-second internal step until `z = 0`; landing row interpolated to the exact crossing.

## References

Nathan, A.M. (2017). *Analysis of Baseball Trajectories.*
<https://baseball.physics.illinois.edu/TrajectoryAnalysis.pdf>

Nathan, A.M. (2021). *Trajectory Calculator 3D Version.*
<https://baseball.physics.illinois.edu/trajectory-calculator-new3D.html>

## License

MIT © Kevin Brown
