# baseballflightsim — API & Data Contract

Source-of-truth spec for the vectorized API refactor. Builds on the current
README: **all function names, parameter names, defaults, and sign conventions
are preserved.** The only thing that changes is the *return shape* — from
scalar-in / named-list-out to vectorized, type-stable data frames.

If R and Python are shipped off one engine, everything here applies to both;
anything that differs between them is a bug in one.

---

## 1. Principles (the two hard contracts)

1. **Vectorized.** Inputs are length-`n` (scalars recycle to `n`). Output is
   aligned to input position.
2. **Type-stable.** Same return *class* every call. `n = 1` still returns a
   tibble, never a bare scalar. Column set, order, and dtypes never depend on
   argument *values*.

dplyr / pandas / polars compatibility falls out of those two.

---

## 2. Functions

| Function | Returns |
|---|---|
| `simulate_endpoint()` | endpoint frame (1 row per input) |
| `simulate_trajectory()` | trajectory frame (long; 1 row per timestep) |

Two functions, one shared core. Ball type is a **parameter, not a separate
function**: `ball = c("baseball", "softball")`, default `"baseball"`. Selecting
`ball = "softball"` applies fast-pitch softball presets — circumference
12.0625 in, mass 6.625 oz — which the `mass` / `circumference` arguments still
override. (No `_softball` functions.)

> Naming note (non-blocking): `endpoint` is kept per the current README, though
> its return includes `max_height` (apex, mid-flight) and `hangtime` (a
> duration), which aren't endpoint quantities. Not worth renaming a chosen
> public API; just documenting the tension.

---

## 3. Coordinate frame & conventions

**The engine is the source of truth. These match the current README — do not
flip them.**

- Origin at home plate. `+y` toward center field, `+x` lateral, `+z` up.
- Contact offset: at `t = 0` the ball is at `(x = 0, y ≈ 2.0, z ≈ 3.0)` ft — a
  documented `contact_height`/forward offset, not the origin.
- **`spray_angle`**: `0` = center field, **positive = left field**, negative =
  right field.
- **`bearing`**: the *computed* landing direction (Magnus + handedness deflect
  it away from `spray_angle`), reported in the **same `+left` convention**.
- **`wind_direction`**: direction the wind blows *toward*; `0` = out to center,
  `180` = in from center. Same angular convention as `spray_angle`.
- **`distance`**: horizontal carry `sqrt(x² + y²)` at the `z = 0` landing.
- The final trajectory row is **interpolated to the exact `z = 0` crossing**, so
  the last `(x, y)` in the trajectory equals `distance`/landing in the endpoint
  frame to floating-point precision. `simulate_endpoint()` and
  `simulate_trajectory()` are never allowed to disagree — they share one
  integrator, and the metrics are reductions of the path.

---

## 4. Units (documented centrally, not in column names)

| Quantity | Unit | Where |
|---|---|---|
| `exit_velo` (input) | mph | both |
| `launch_angle`, `spray_angle`, `wind_direction` | degrees | both |
| `temp_f` | °F | input |
| `elev_ft` | feet | input |
| `relative_humidity` | % (0–100) | input |
| `wind_velo` | mph | input |
| `mass` | ounces | input |
| `circumference` | inches | input |
| `distance`, `max_height`, `x`, `y`, `z`, `dist` | feet | output |
| `hangtime` | seconds | endpoint |
| `bearing` | degrees | endpoint |
| `end_speed` | **mph** | endpoint (human-facing) |
| `t` | seconds | trajectory |
| `vx`, `vy`, `vz`, `speed` | **ft/s** | trajectory (dx/dt-consistent) |

Intentional velocity split: `end_speed` in mph (what a baseball reader quotes),
trajectory components in ft/s so `vx == dx/dt` holds with `x` in ft, `t` in s.
`1 mph = 1.46667 ft/s`.

---

## 5. Shared input contract

Both functions take the same parameters as the current README
(`exit_velo`, `launch_angle`, `spray_angle = 0`, `handedness = "R"`,
`temp_f = 70`, `elev_ft = 15`, `relative_humidity = 50`, `wind_velo = 0`,
`wind_direction = 0`, `mass`, `circumference`), plus:

| Arg | Notes |
|---|---|
| `ball` | `c("baseball","softball")`, default `"baseball"`; sets ball mass/circumference presets (still overridable via `mass` / `circumference`). |
| `bbe_id` | key; default = generated row position (on). Endpoint: `bbe_id = NULL` omits the column. Trajectory: always present, `NULL` not honored. Pass your own vector (e.g. a real `play_id`) to carry a meaningful key through. See §8. |

Integration step is fixed at `0.01` s internally and is **not** a public
argument (see §12).

**Recycling:** length-1 args recycle to `n`. Any other length mismatch is an
error (don't silently recycle length-2 into length-6).

---

## 6. `simulate_endpoint()` — output schema

A flat frame (tibble / data.frame), **exactly `n` rows**, in input order.

| Column | Dtype | Unit | Notes |
|---|---|---|---|
| `distance` | double | ft | carry at `z=0` |
| `bearing` | double | deg | computed landing direction, `+left` |
| `hangtime` | double | s | time of flight |
| `max_height` | double | ft | apex |
| `x` | double | ft | landing lateral |
| `y` | double | ft | landing forward |
| `end_speed` | double | mph | speed at landing *(new)* |
| `descent_angle` | double | deg | angle below horizontal at landing *(optional/recommended — completes the landing-velocity vector alongside `end_speed`)* |
| `bbe_id` | see §8 | — | **trailing** key; on by default, `bbe_id = NULL` omits it. Matches trajectory key. |

`$distance` on a 1-row result returns a length-1 numeric, so existing scalar
call sites keep working. `bbe_id` is last so it stays out of the way in a
`mutate()` splice (and `bbe_id = NULL` drops it entirely).

---

## 7. `simulate_trajectory()` — return

Returns **one flat long tibble** — the flight path, 1 row per `(id, timestep)`.
It does **not** bundle endpoint metrics. Callers who want metrics *and* path call
both functions and join on `id` (both are individually cheap; see §12):

```r
ends <- simulate_endpoint(ev, la, spray)     # 1 row per ball
traj <- simulate_trajectory(ev, la, spray)   # long path
both <- dplyr::left_join(traj, ends, by = "bbe_id")
```

**`trajectory` frame** — 1 row per `(bbe_id, timestep)`:

| Column | Dtype | Unit | Notes |
|---|---|---|---|
| `bbe_id` | see §8 | — | **leading** grouping key; always present. Repeats per timestep; groups a ball's rows |
| `t` | double | s | 0, 0.01, 0.02, … (fixed 0.01 s step) |
| `x` | double | ft | starts at 0 |
| `y` | double | ft | starts at contact offset (~2) |
| `z` | double | ft | starts at `contact_height` (~3), ends at 0 |
| `dist` | double | ft | horizontal distance from home, `sqrt(x²+y²)` |
| `vx` | double | ft/s | *(new)* |
| `vy` | double | ft/s | *(new)* |
| `vz` | double | ft/s | *(new)* |
| `speed` | double | ft/s | `sqrt(vx²+vy²+vz²)` *(new)* |

Sorted by `bbe_id`, then `t`. Final row per `bbe_id` interpolated to `z = 0`
(§3), so the last row's `dist` equals `simulate_endpoint()`'s `distance` for the
same input. `bbe_id` is mandatory here (it's the only thing separating one ball's
rows from another's in the stacked long frame) — `bbe_id = NULL` is not honored
by this function.

Note this frame is *not* spliceable into the input via `mutate()` — it multiplies
row count (many timesteps per ball), so it's always a standalone call, never a
column op. Only `simulate_endpoint()` (cardinality-preserving) splices.

---

## 8. The `bbe_id` contract

Named `bbe_id` (not bare `id`) so it doesn't collide with a user's existing
columns, and to self-document as "which batted ball." Same name for the argument
and the output column; identical name/dtype/values across both functions so the
join key is stable. (Swap to `sim_id` if you prefer a ball-agnostic name — just
keep it identical in both places.)

- **On by default**, generated as the input row position. Endpoint drops it with
  `bbe_id = NULL`; trajectory always keeps it (it's the only thing separating
  stacked balls in the long frame).
- **Position differs by role, deliberately:** trailing in the endpoint frame
  (incidental tag on a complete row), leading in the trajectory frame (grouping
  key you scan to orient). Position never affects joins — those go by name.
- Default row position diverges across languages if a Python twin exists:
  **R 1-indexed** (`seq_along`), **Python 0-indexed** (`arange`). Harmless within
  a language; for cross-language reproducibility (a Statcast validation harness
  comparing R vs Python row-by-row), pass an explicit `bbe_id` (a real `play_id`)
  so the indexing base never enters the comparison.
- Preserve the caller's dtype (integer in → integer column; character in →
  character column). No factors/categoricals.

```r
ends <- simulate_endpoint(ev, la, spray)
traj <- simulate_trajectory(ev, la, spray)
dplyr::left_join(traj, ends, by = "bbe_id")  # just works
```

---

## 9. Type-stability & NA handling

- Return class is fixed per function — never value-dependent.
- `simulate_endpoint()` returns exactly `n` rows, input order; `n = 1` is a
  1-row frame, not a scalar.
- `simulate_trajectory()` always returns a long tibble (0 rows if every input is
  NA — see below).
- **NA / invalid input:**
  - endpoint: yields an all-NA metrics row (preserves length `n` and splice
    alignment); `bbe_id` retained.
  - trajectory: NA-input ids produce **no rows** and emit a warning listing the
    dropped `bbe_id`s (variable-length output has no row to align, so dropping is
    safe but documented). To keep a full picture for NA inputs, call
    `simulate_endpoint()` (which retains their row) and join.

---

## 10. Splice recipes

The whole point of the refactor — the `rowwise()` + `unnest_wider()` dance in the
current README goes away:

```r
# before (scalar-in / list-out): needs rowwise + unnest
# after (vectorized frame-out): an unnamed data-frame result unpacks into columns
batted_balls |>
  mutate(simulate_endpoint(exit_velo, launch_angle, spray_angle,
                           handedness = stand))
```

If a Python twin exists, `output = "dict"` on the endpoint function returns a
columnar dict of numpy arrays for `df.assign(**...)` / `df.with_columns(**...)`.

---

## 11. Backward-compatibility summary

Kept: the `simulate_endpoint` / `simulate_trajectory` names, every parameter
name/default, the `+left` spray/bearing convention, the wind convention, contact
offsets, softball ball presets, the `t/x/y/z/dist` trajectory columns.

Changed: return type — both functions now return a single flat tibble
(`simulate_endpoint` → 1 row per input; `simulate_trajectory` → long path). The
old scalar-in / named-list-out shape is gone. `$field` access on a single-row
endpoint result still works, so most scalar call sites are unaffected. Softball
is now a `ball = "softball"` argument rather than separate `_softball` functions.
`simulate_trajectory()` returns the path only (not metrics) — get metrics from
`simulate_endpoint()` and join on `bbe_id`.

Added: `end_speed` (+ optional `descent_angle`) on endpoint; `vx/vy/vz/speed` on
trajectory; `bbe_id` (on by default, nullable on endpoint); landing-row
interpolation.

---

## 12. Implementation notes & recorded decisions

- **One integrator core** both entrypoints call. `simulate_endpoint` runs it and
  reduces to the summary; `simulate_trajectory` runs it and returns the full
  path. Never two independent solvers — a shared core is what guarantees the
  landing-`dist` / `distance` cross-check in §13.
- **`simulate_trajectory()` returns the path only.** It does not bundle metrics.
  Callers who want both call both functions and join on `bbe_id`; both share the
  core and are individually cheap, so the double run is acceptable and keeps every
  return a single flat tibble. This join is the primary reason `bbe_id` exists.
- **No custom class (S3/S4/S7).** Both functions return plain tibbles. A class
  would let you attach `print`/`plot` methods, but dplyr verbs strip custom
  attributes (so it degrades to a tibble on first use), it has no pandas/polars
  equivalent (breaking parity), and it reintroduces the "not-just-a-frame"
  surprise the flat design removes. Revisit a lightweight **S3** print/plot layer
  only if a bundled multi-frame return is ever reintroduced — which this version
  deliberately does not do.
- **Fixed timestep, private stepping function.** The integration step is fixed at
  `0.01` s and not exposed on either function — under Euler the landing metrics
  are step-dependent, so exposing it (especially asymmetrically) would let the two
  functions disagree for identical inputs. Keep `dt` as an internal parameter with
  a `0.01` default, called identically by both paths, so the per-step method could
  be swapped later without touching the public API. (If lighter trajectory output
  is ever needed, expose an output-sampling interval that thins returned rows — a
  separate concept from the integration step, out of scope here.)
- **RK4: considered, declined.** Euler at `dt = 0.01` is sufficient given the
  model is already validated against Statcast (R² ≈ 0.979). Not exposed as a flag
  (it would fork the validated output and reintroduce result instability). The
  private stepping function keeps a future swap cheap if validation ever demands
  it.

---

## 13. Parity checklist (before tagging)

- [ ] Column names identical, snake_case; column order stable.
- [ ] Units (§4) and coordinate frame (§3), including `+left` spray/bearing.
- [ ] `contact_height` / contact offset defaults.
- [ ] Integration step fixed at `0.01` s internally, identical for both
      functions (not a public argument).
- [ ] Landing-row interpolation → `simulate_trajectory()`'s last-row `dist` (and
      `x`,`y`) == `simulate_endpoint()`'s `distance` for the same input (shared
      core).
- [ ] `ball = "softball"` applies softball mass/circumference presets (and
      differs from `"baseball"` for identical kinematics).
- [ ] Golden-file test: fixed inputs → stable numeric output (within tolerance),
      and identical across R/Python if both exist.
