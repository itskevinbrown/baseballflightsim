"""
Tests for baseballflightsim Python package.

Reference values (ENDPOINT_CASES, TRAJ_CASE1_LAST) were generated from the R
package with identical inputs.  Tolerances are set loose enough to survive
floating-point differences across platforms while tight enough to catch
meaningful disagreements.
"""

import math
import pytest
import pandas as pd
import numpy as np

import baseballflightsim as bfs
from baseballflightsim import simulate_endpoint, simulate_trajectory


# ── Reference values (from R package) ─────────────────────────────────────────

ENDPOINT_CASES = [
    # (kwargs, expected)
    (
        dict(exit_velo=100, launch_angle=30),
        dict(distance=398.202034, bearing=5.709257, hangtime=5.575950,
             max_height=96.861198, x_land=39.613343, y_land=396.226757,
             end_speed=55.018969, descent_angle=49.510177),
    ),
    (
        dict(exit_velo=90, launch_angle=25, spray_angle=15, handedness="L"),
        dict(distance=348.793021, bearing=18.765839, hangtime=4.413213,
             max_height=60.149023, x_land=112.207141, y_land=330.251615,
             end_speed=53.095487, descent_angle=39.930154),
    ),
    (
        dict(exit_velo=100, launch_angle=30, ball="softball"),
        dict(distance=346.530574, bearing=8.115612, hangtime=5.745115),
    ),
]

# Last row of simulate_trajectory(exit_velo=100, launch_angle=30)
# vx/vy/vz/speed are in mph (converted from ft/s at output boundary)
TRAJ_CASE1_LAST = dict(t=5.575950, x=39.613343, y=396.226757, z=0.0,
                       dist=398.202034, speed=55.018969)
TRAJ_CASE1_NROWS = 559


# ── Known input/output pairs ───────────────────────────────────────────────────

class TestEndpointKnownValues:
    @pytest.mark.parametrize("kwargs,expected", ENDPOINT_CASES)
    def test_endpoint_reference(self, kwargs, expected):
        res = simulate_endpoint(**kwargs)
        assert isinstance(res, pd.DataFrame)
        assert len(res) == 1
        for col, ref in expected.items():
            assert res[col].iloc[0] == pytest.approx(ref, rel=1e-5), \
                f"{col}: got {res[col].iloc[0]}, expected {ref}"

    def test_trajectory_last_row(self):
        traj = simulate_trajectory(exit_velo=100, launch_angle=30)
        assert len(traj) == TRAJ_CASE1_NROWS
        last = traj.iloc[-1]
        for col, ref in TRAJ_CASE1_LAST.items():
            assert last[col] == pytest.approx(ref, rel=1e-5), \
                f"{col}: got {last[col]}, expected {ref}"

    def test_trajectory_last_dist_matches_endpoint_distance(self):
        """The last trajectory row's dist must equal endpoint distance."""
        ev, la = 100, 30
        ends = simulate_endpoint(exit_velo=ev, launch_angle=la)
        traj = simulate_trajectory(exit_velo=ev, launch_angle=la)
        last = traj.iloc[-1]
        assert last["dist"] == pytest.approx(ends["distance"].iloc[0], rel=1e-9)


# ── Type stability ─────────────────────────────────────────────────────────────

class TestTypeStability:
    def test_endpoint_returns_dataframe(self):
        res = simulate_endpoint(100, 30)
        assert isinstance(res, pd.DataFrame)
        assert len(res) == 1

    def test_trajectory_returns_dataframe(self):
        res = simulate_trajectory(100, 30)
        assert isinstance(res, pd.DataFrame)
        assert len(res) > 0

    def test_endpoint_column_names(self):
        res = simulate_endpoint(100, 30)
        expected = ["distance", "bearing", "hangtime", "max_height",
                    "x_land", "y_land", "end_speed", "descent_angle", "bbe_id"]
        assert list(res.columns) == expected

    def test_trajectory_column_names(self):
        res = simulate_trajectory(100, 30)
        expected = ["bbe_id", "t", "x", "y", "z", "dist", "vx", "vy", "vz", "speed"]
        assert list(res.columns) == expected

    def test_endpoint_bbe_id_is_last_column(self):
        res = simulate_endpoint(100, 30)
        assert res.columns[-1] == "bbe_id"

    def test_trajectory_bbe_id_is_first_column(self):
        res = simulate_trajectory(100, 30)
        assert res.columns[0] == "bbe_id"


# ── bbe_id contract ────────────────────────────────────────────────────────────

class TestBbeId:
    def test_endpoint_default_bbe_id_is_zero_indexed(self):
        res = simulate_endpoint([100, 95], [30, 25])
        assert list(res["bbe_id"]) == [0, 1]

    def test_trajectory_default_bbe_id_is_zero_indexed(self):
        res = simulate_trajectory(100, 30)
        assert res["bbe_id"].iloc[0] == 0

    def test_endpoint_bbe_id_none_omits_column(self):
        res = simulate_endpoint(100, 30, bbe_id=None)
        assert "bbe_id" not in res.columns
        assert "distance" in res.columns

    def test_trajectory_always_has_bbe_id(self):
        res = simulate_trajectory(100, 30, bbe_id=None)
        assert "bbe_id" in res.columns

    def test_custom_string_bbe_id_endpoint(self):
        ids = ["play_001", "play_002"]
        res = simulate_endpoint([100, 95], [30, 25], bbe_id=ids)
        assert list(res["bbe_id"]) == ids

    def test_custom_string_bbe_id_trajectory(self):
        ids = ["play_001", "play_002"]
        res = simulate_trajectory([100, 95], [30, 25], bbe_id=ids)
        assert set(res["bbe_id"].unique()) == set(ids)


# ── Vectorisation ──────────────────────────────────────────────────────────────

class TestVectorised:
    def test_endpoint_vectorised_n3(self):
        res = simulate_endpoint(
            exit_velo=[105, 95, 85],
            launch_angle=[28, 20, 35],
        )
        assert isinstance(res, pd.DataFrame)
        assert len(res) == 3
        assert list(res["bbe_id"]) == [0, 1, 2]
        assert not res["distance"].isna().any()

    def test_endpoint_scalar_recycled(self):
        res = simulate_endpoint(
            exit_velo=[105, 95],
            launch_angle=[28, 20],
            handedness="R",   # length-1, should recycle
        )
        assert len(res) == 2

    def test_trajectory_vectorised_n2(self):
        res = simulate_trajectory([105, 95], [28, 20])
        assert set(res["bbe_id"].unique()) == {0, 1}
        assert len(res) > 2

    def test_numpy_array_inputs(self):
        evs = np.array([100.0, 90.0])
        las = np.array([30.0, 25.0])
        res = simulate_endpoint(evs, las)
        assert len(res) == 2
        assert not res["distance"].isna().any()

    def test_endpoint_and_trajectory_agree_vectorised(self):
        ev = [100, 90]
        la = [30, 25]
        ids = ["a", "b"]
        ends = simulate_endpoint(ev, la, bbe_id=ids)
        traj = simulate_trajectory(ev, la, bbe_id=ids)
        for bid in ids:
            last_dist = traj[traj["bbe_id"] == bid].iloc[-1]["dist"]
            end_dist = ends[ends["bbe_id"] == bid]["distance"].iloc[0]
            assert last_dist == pytest.approx(end_dist, rel=1e-9)


# ── Error handling ─────────────────────────────────────────────────────────────

class TestErrors:
    def test_endpoint_length_mismatch(self):
        with pytest.raises(ValueError, match="length mismatch"):
            simulate_endpoint([100, 95, 85], [28, 20])

    def test_trajectory_length_mismatch(self):
        with pytest.raises(ValueError, match="length mismatch"):
            simulate_trajectory([100, 95], [28, 20, 35])

    def test_bbe_id_length_mismatch_endpoint(self):
        with pytest.raises(ValueError, match="bbe_id"):
            simulate_endpoint([100, 95], [28, 20], bbe_id=[1, 2, 3])

    def test_bbe_id_length_mismatch_trajectory(self):
        with pytest.raises(ValueError, match="bbe_id"):
            simulate_trajectory([100, 95], [28, 20], bbe_id=[1, 2, 3])

    def test_invalid_ball_raises(self):
        with pytest.raises(ValueError, match="ball"):
            simulate_endpoint(100, 30, ball="rugby")

    def test_invalid_handedness_warns(self):
        with pytest.warns(UserWarning):
            res = simulate_endpoint(100, 30, handedness="X")
        assert res["distance"].isna().all()

    def test_nan_input_endpoint_gives_na_row(self):
        res = simulate_endpoint(float("nan"), 30)
        assert len(res) == 1
        assert res["distance"].isna().iloc[0]
        assert res["bbe_id"].iloc[0] == 0

    def test_nan_input_trajectory_omits_row(self):
        with pytest.warns(UserWarning, match="NA or invalid"):
            res = simulate_trajectory(float("nan"), 30)
        assert len(res) == 0

    def test_partial_nan_endpoint(self):
        """Only the NaN row should be all-NA; valid rows intact."""
        res = simulate_endpoint([100, float("nan"), 90], [30, 25, 28])
        assert len(res) == 3
        assert not math.isnan(res["distance"].iloc[0])
        assert math.isnan(res["distance"].iloc[1])
        assert not math.isnan(res["distance"].iloc[2])


# ── Ball presets ───────────────────────────────────────────────────────────────

class TestBallPresets:
    def test_softball_differs_from_baseball(self):
        baseball = simulate_endpoint(100, 30, ball="baseball")
        softball = simulate_endpoint(100, 30, ball="softball")
        assert baseball["distance"].iloc[0] != pytest.approx(
            softball["distance"].iloc[0], rel=0.01
        )

    def test_mass_oz_override(self):
        default = simulate_endpoint(100, 30)
        custom = simulate_endpoint(100, 30, mass_oz=5.125)  # same as baseball preset
        assert default["distance"].iloc[0] == pytest.approx(
            custom["distance"].iloc[0], rel=1e-9
        )


# ── Velocity units (mph) ───────────────────────────────────────────────────────

class TestVelocityUnits:
    def test_trajectory_speed_at_t0_equals_exit_velo(self):
        """speed at t=0 must equal exit_velo (both in mph)."""
        ev = 105.0
        traj = simulate_trajectory(ev, 28)
        assert traj["speed"].iloc[0] == pytest.approx(ev, rel=1e-6)

    def test_trajectory_last_row_speed_matches_endpoint_end_speed(self):
        """Last-row speed and endpoint end_speed share the same source value."""
        ev, la = 100, 30
        ep = simulate_endpoint(ev, la)
        traj = simulate_trajectory(ev, la)
        assert traj["speed"].iloc[-1] == pytest.approx(
            ep["end_speed"].iloc[0], rel=1e-9
        )
