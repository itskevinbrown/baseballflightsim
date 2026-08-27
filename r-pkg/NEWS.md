# baseballflightsim 0.1.0

* Initial release.
* `simulate_endpoint()` — vectorised landing metrics (distance, bearing, hangtime, max height, landing coordinates, end speed, descent angle) for one or more batted balls.
* `simulate_trajectory()` — full flight path as a long data frame, one row per timestep, compatible with `simulate_endpoint()` via `bbe_id`.
* Physics based on the Alan Nathan trajectory model: Euler integration at 0.01 s, air resistance, Magnus effect, and environmental factors (temperature, elevation, humidity, wind).
* Supports baseball and softball ball types via the `ball` argument.
* NA inputs yield NA output rows (endpoint) or are omitted with a warning (trajectory).
