# baseballflightsim

Physics-based flight simulation for batted baseballs and softballs. Give it an
exit velocity and launch angle — get back where the ball lands, how long it hangs,
how high it peaks, and the full flight path. Built on Alan Nathan's trajectory
model, with drag, Magnus force from spin, and environmental effects (temperature,
altitude, humidity, wind).

## Installation

```r
devtools::install_github("kpbrown01/baseballflightsim")
```

## Quick start

```r
library(baseballflightsim)

# A 105 mph, 28° home run — where does it land?
simulate_endpoint(exit_velo = 105, launch_angle = 28)
#> # A tibble: 1 × 9
#>   distance bearing hangtime max_height x_land y_land end_speed descent_angle bbe_id
#>      <dbl>   <dbl>    <dbl>      <dbl>  <dbl>  <dbl>     <dbl>         <dbl>  <int>
#> 1     421.   0.823     5.08       97.4   6.07   423.      82.1          38.4      1
```

Want the whole flight, not just the landing? `simulate_trajectory()` gives you the
ball's position every 0.01 s:

```r
traj <- simulate_trajectory(exit_velo = 105, launch_angle = 28)

plot(traj$y, traj$z, type = "l", xlab = "Distance (ft)", ylab = "Height (ft)")
```

## Two functions

| Function | Use it when you want… |
|---|---|
| `simulate_endpoint()` | the outcome — distance, hang time, landing spot, and other landing metrics. Faster. |
| `simulate_trajectory()` | the full path — position and velocity at every timestep, for plotting, animation, or park analysis. |

Switch to softball with one argument — `ball = "softball"` applies fast-pitch
presets (6.625 oz, 12.0625 in circumference):

```r
simulate_endpoint(exit_velo = 80, launch_angle = 25, ball = "softball")
```

## Examples

### Simulate a whole column of batted balls

Pass vectors — one per batted ball — and get a row back for each:

```r
simulate_endpoint(
  exit_velo    = c(105, 95, 85, 100),
  launch_angle = c( 28, 15, 45,   8),
  spray_angle  = c(  4, 25, -10,   5)
)
#> # A tibble: 4 × 9
#> ...
```

### Add results straight onto a data frame

```r
library(dplyr)

batted_balls <- tibble::tribble(
  ~exit_velo, ~launch_angle, ~spray_angle, ~stand,
         105,            28,            4,    "R",
          95,            15,           25,    "L",
          85,            45,          -10,    "R",
         100,             8,            5,    "R"
)

batted_balls |>
  mutate(simulate_endpoint(exit_velo, launch_angle, spray_angle,
                           handedness = stand, bbe_id = NULL))
```

The metrics become new columns alongside your existing ones. (`bbe_id = NULL`
skips the row-key column, since your frame is already keyed by its own rows.)

### Landing metrics *and* the full path

`simulate_trajectory()` returns just the path. To annotate every timestep with its
ball's landing metrics, run both and join on `bbe_id`:

```r
ends <- simulate_endpoint(exit_velo = c(105, 95), launch_angle = c(28, 32))
traj <- simulate_trajectory(exit_velo = c(105, 95), launch_angle = c(28, 32))

dplyr::left_join(traj, ends, by = "bbe_id")
```

### Environmental effects

```r
# Sea level, standard conditions
simulate_endpoint(exit_velo = 100, launch_angle = 30)

# Denver — thin air carries it farther
simulate_endpoint(exit_velo = 100, launch_angle = 30, elev_ft = 5190)

# Hot and humid
simulate_endpoint(exit_velo = 100, launch_angle = 30,
                  temp_f = 95, relative_humidity = 80)

# 10 mph wind blowing in from center
simulate_endpoint(exit_velo = 100, launch_angle = 30,
                  wind_velo = 10, wind_direction = 180)
```

### Pull, oppo, and handedness

```r
# RH batter pulling to left field
simulate_endpoint(exit_velo = 100, launch_angle = 15,
                  spray_angle = 25, handedness = "R")
```

## API reference

### Parameters

Shared by both functions.

| Parameter | Type | Default | Description |
|---|---|---|---|
| `exit_velo` | numeric | — | Exit velocity in mph |
| `launch_angle` | numeric | — | Launch angle in degrees above horizontal |
| `spray_angle` | numeric | `0` | Direction in degrees: 0 = center field, positive = left, negative = right |
| `handedness` | character | `"R"` | Batter handedness: `"R"` or `"L"` |
| `temp_f` | numeric | `70` | Temperature in °F |
| `elev_ft` | numeric | `15` | Elevation above sea level in feet |
| `relative_humidity` | numeric | `50` | Relative humidity (0–100) |
| `wind_velo` | numeric | `0` | Wind speed in mph |
| `wind_direction` | numeric | `0` | Direction the wind blows *toward*, same convention as `spray_angle` (0 = out to center, 180 = in from center) |
| `mass`          | numeric | `NULL` | Ball mass in ounces. `NULL` uses the `ball` preset (5.125 baseball / 6.625 softball); set to override |
| `circumference` | numeric | `NULL` | Ball circumference in inches. `NULL` uses the `ball` preset (9.125 baseball / 12.0625 softball); set to override |
| `ball` | character | `"baseball"` | `"baseball"` or `"softball"` — sets mass/circumference presets |
| `bbe_id` | any | row number | Row key. See [Details](#details) |

### `simulate_endpoint()` returns

One row of landing metrics per input:

| Column | Unit | Description |
|---|---|---|
| `distance` | ft | Horizontal carry to landing |
| `bearing` | deg | Landing direction (`+left`) |
| `hangtime` | s | Time of flight |
| `max_height` | ft | Peak height |
| `x_land` | ft | Landing lateral coordinate |
| `y_land` | ft | Landing forward coordinate |
| `end_speed` | mph | Ball speed at landing |
| `descent_angle` | deg | Angle below horizontal at landing |
| `bbe_id` | — | Row key (last column; omit with `bbe_id = NULL`) |

### `simulate_trajectory()` returns

A long tibble, one row per `(bbe_id, timestep)`, sorted by `bbe_id` then `t`:

| Column | Unit | Description |
|---|---|---|
| `bbe_id` | — | Row key (first column) |
| `t` | s | Time, in 0.01 s steps |
| `x` | ft | Lateral position |
| `y` | ft | Forward position |
| `z` | ft | Height (starts ~3 ft, ends at 0) |
| `dist` | ft | Horizontal distance from contact |
| `vx`, `vy`, `vz` | ft/s | Velocity components |
| `speed` | ft/s | Speed, `sqrt(vx² + vy² + vz²)` |

The last row of each ball is interpolated to the exact `z = 0` landing, so its
`dist` matches `simulate_endpoint()`'s `distance`.

## Details

Reference notes for the edges — most users won't need these.

**Vectorization.** Every parameter is vectorized. Pass length-`n` vectors and get
`n` results (endpoint) or `n` stacked paths (trajectory). Length-1 arguments are
recycled to match; any other length mismatch is an error. A single ball still
returns a tibble, never a bare scalar — so code written for one ball works
unchanged for a million.

**`bbe_id`.** The row key tying results back to inputs, and the two functions to
each other.
- `simulate_endpoint()`: on by default (generated row numbers, as the **last**
  column). Pass your own vector — a real `play_id`, say — to carry a meaningful
  key through. Pass `bbe_id = NULL` to drop it when you're splicing into a frame
  that's already keyed.
- `simulate_trajectory()`: always present, as the **first** column — it's the only
  thing distinguishing one ball's rows from the next in the stacked output, so it
  can't be dropped.
- Same name in both, so `left_join(traj, ends, by = "bbe_id")` just works.

**Softball.** `ball = "softball"` swaps in softball mass and circumference. You can
also set `mass` / `circumference` directly to override either preset, or to model
a non-standard ball.

**Missing inputs.** An `NA` input to `simulate_endpoint()` yields an all-`NA` row
(so output length always matches input length). In `simulate_trajectory()`, `NA`
inputs are dropped from the output with a warning — call `simulate_endpoint()` if
you need every input represented.

## Physics model

Implements the Alan Nathan trajectory model:

- **Air density** — from temperature, humidity, and elevation via standard
  atmospheric equations.
- **Drag** — speed- and spin-dependent drag coefficient that decays as the ball
  slows.
- **Magnus force** — from backspin and sidespin, estimated from launch angle,
  spray angle, and handedness.
- **Integration** — Euler's method at a fixed 0.01 s step until the ball lands,
  with the final step interpolated to the exact `z = 0` crossing.

## References

Nathan, A.M. (2017). *Analysis of Baseball Trajectories.*
<https://baseball.physics.illinois.edu/TrajectoryAnalysis.pdf>

Nathan, A.M. (2021). *Trajectory Calculator 3D Version.*
<https://baseball.physics.illinois.edu/trajectory-calculator-new3D.html>

## License

MIT © Kevin Brown
