from __future__ import annotations

import warnings
from typing import Any, Optional

import pandas as pd

from . import _core
from ._internals import (
    _NA_ROW,
    _is_na,
    _recycle_inputs,
    _resolve_mass_circ,
    _to_list,
    _validate_ball,
)

_MISSING = object()  # sentinel: bbe_id not passed → auto-generate + include

_NUMERIC_CHECKS = (
    "exit_velo", "launch_angle", "spray_angle", "temp_f", "elev_ft",
    "relative_humidity", "wind_velo", "wind_direction",
)


def simulate_endpoint(
    exit_velo,
    launch_angle,
    spray_angle=0.0,
    handedness="R",
    temp_f=70.0,
    elev_ft=15,
    relative_humidity=50.0,
    wind_velo=0.0,
    wind_direction=0.0,
    mass_oz=None,
    circumference_in=None,
    ball="baseball",
    bbe_id=_MISSING,
) -> pd.DataFrame:
    """Simulate batted ball flight and return landing metrics.

    Inputs are vectorised: pass length-*n* scalars/arrays and receive an
    *n*-row DataFrame. Length-1 arguments are recycled to *n*; any other
    length mismatch raises ``ValueError``.

    Parameters
    ----------
    exit_velo : float or array-like
        Exit velocity in mph.
    launch_angle : float or array-like
        Launch angle in degrees above horizontal.
    spray_angle : float or array-like, default 0.0
        Spray angle in degrees. 0 = center field, positive = left field,
        negative = right field.
    handedness : str or array-like, default "R"
        Batter handedness: ``"R"`` or ``"L"``.
    temp_f : float or array-like, default 70.0
        Temperature in degrees Fahrenheit.
    elev_ft : int or array-like, default 15
        Elevation above sea level in feet.
    relative_humidity : float or array-like, default 50.0
        Relative humidity as a percentage (0–100).
    wind_velo : float or array-like, default 0.0
        Wind speed in mph.
    wind_direction : float or array-like, default 0.0
        Wind direction in degrees. Represents the direction the wind is
        blowing *toward* (0 = out to center field, 180 = in from center).
        Same angular convention as ``spray_angle``.
    mass_oz : float or array-like, optional
        Ball mass in ounces. Overrides the ``ball`` preset.
    circumference_in : float or array-like, optional
        Ball circumference in inches. Overrides the ``ball`` preset.
    ball : str or array-like, default "baseball"
        Ball type: ``"baseball"`` or ``"softball"``. Sets mass/circumference
        presets:

        - ``"baseball"``: 5.125 oz, 9.125 in circumference
        - ``"softball"``: 6.625 oz, 12.0625 in circumference

        Ignored for any argument explicitly supplied via ``mass_oz`` or
        ``circumference_in``.
    bbe_id : array-like or None, optional
        Row key. Default (argument omitted): generated as 0-indexed integers;
        the ``bbe_id`` column is included as the last column. Pass an array
        to supply custom identifiers. Pass ``None`` to omit the column.

    Returns
    -------
    pandas.DataFrame
        Exactly *n* rows, in input order. Columns (in order):
        ``distance`` (ft), ``bearing`` (deg, +left), ``hangtime`` (s),
        ``max_height`` (ft), ``x_land`` (ft), ``y_land`` (ft),
        ``end_speed`` (mph), ``descent_angle`` (deg), ``bbe_id`` (last,
        present unless ``bbe_id=None``).
        Rows with any ``NaN`` input yield an all-``NaN`` metrics row with
        ``bbe_id`` retained.
    """
    include_bbe_id = bbe_id is not None
    auto_bbe_id = bbe_id is _MISSING

    ball_list = _validate_ball(ball)

    args, n = _recycle_inputs({
        "exit_velo":         exit_velo,
        "launch_angle":      launch_angle,
        "spray_angle":       spray_angle,
        "handedness":        handedness,
        "temp_f":            temp_f,
        "elev_ft":           elev_ft,
        "relative_humidity": relative_humidity,
        "wind_velo":         wind_velo,
        "wind_direction":    wind_direction,
        "ball":              ball_list,
    })

    mass_list, circ_list = _resolve_mass_circ(args["ball"], mass_oz, circumference_in, n)

    if auto_bbe_id:
        bbe_id_list = list(range(n))
    elif bbe_id is None:
        bbe_id_list = None
    else:
        bbe_id_list = _to_list(bbe_id)
        if len(bbe_id_list) != n:
            raise ValueError(f"bbe_id must have length {n} (same as the inputs)")

    rows: list[dict] = []
    for i in range(n):
        numeric_vals = [
            args["exit_velo"][i], args["launch_angle"][i], args["spray_angle"][i],
            args["temp_f"][i], args["elev_ft"][i], args["relative_humidity"][i],
            args["wind_velo"][i], args["wind_direction"][i],
            mass_list[i], circ_list[i],
        ]
        if any(_is_na(v) for v in numeric_vals) or _is_na(args["handedness"][i]):
            rows.append(dict(_NA_ROW))
            continue
        bid = bbe_id_list[i] if bbe_id_list is not None else i
        try:
            r = _core.simulate(
                float(args["exit_velo"][i]),
                float(args["launch_angle"][i]),
                float(args["spray_angle"][i]),
                float(args["temp_f"][i]),
                int(args["elev_ft"][i]),
                str(args["handedness"][i]),
                float(args["relative_humidity"][i]),
                float(args["wind_velo"][i]),
                float(args["wind_direction"][i]),
                float(mass_list[i]),
                float(circ_list[i]),
                False,
            )
            rows.append({
                "distance":      r["distance"],
                "bearing":       r["bearing"],
                "hangtime":      r["hangtime"],
                "max_height":    r["max_height"],
                "x_land":        r["x_land"],
                "y_land":        r["y_land"],
                "end_speed":     r["end_speed"],
                "descent_angle": r["descent_angle"],
            })
        except Exception as exc:
            warnings.warn(f"bbe_id {bid}: {exc}", stacklevel=2)
            rows.append(dict(_NA_ROW))

    out = pd.DataFrame(rows, columns=list(_NA_ROW.keys()))
    if include_bbe_id:
        out["bbe_id"] = bbe_id_list
    return out


def simulate_trajectory(
    exit_velo,
    launch_angle,
    spray_angle=0.0,
    handedness="R",
    temp_f=70.0,
    elev_ft=15,
    relative_humidity=50.0,
    wind_velo=0.0,
    wind_direction=0.0,
    mass_oz=None,
    circumference_in=None,
    ball="baseball",
    bbe_id=None,
) -> pd.DataFrame:
    """Simulate batted ball flight and return the full trajectory.

    Returns a long-format DataFrame — one row per ``(bbe_id, timestep)`` —
    with ``bbe_id`` as the leading grouping key. Use in conjunction with
    :func:`simulate_endpoint` and join on ``bbe_id`` to combine the path
    with landing metrics.

    Parameters
    ----------
    exit_velo : float or array-like
        Exit velocity in mph.
    launch_angle : float or array-like
        Launch angle in degrees above horizontal.
    spray_angle : float or array-like, default 0.0
        Spray angle in degrees. 0 = center field, positive = left field,
        negative = right field.
    handedness : str or array-like, default "R"
        Batter handedness: ``"R"`` or ``"L"``.
    temp_f : float or array-like, default 70.0
        Temperature in degrees Fahrenheit.
    elev_ft : int or array-like, default 15
        Elevation above sea level in feet.
    relative_humidity : float or array-like, default 50.0
        Relative humidity as a percentage (0–100).
    wind_velo : float or array-like, default 0.0
        Wind speed in mph.
    wind_direction : float or array-like, default 0.0
        Wind direction in degrees. Represents the direction the wind is
        blowing *toward* (0 = out to center field, 180 = in from center).
    mass_oz : float or array-like, optional
        Ball mass in ounces. Overrides the ``ball`` preset.
    circumference_in : float or array-like, optional
        Ball circumference in inches. Overrides the ``ball`` preset.
    ball : str or array-like, default "baseball"
        Ball type: ``"baseball"`` or ``"softball"``. Sets mass/circumference
        presets:

        - ``"baseball"``: 5.125 oz, 9.125 in circumference
        - ``"softball"``: 6.625 oz, 12.0625 in circumference

        Ignored for any argument explicitly supplied via ``mass_oz`` or
        ``circumference_in``.
    bbe_id : array-like, optional
        Row key. Default (``None``): generated as 0-indexed integers. Always
        present in the output (cannot be omitted — it is the only column that
        separates one ball's rows from another's in the stacked long frame).

    Returns
    -------
    pandas.DataFrame
        Long-format DataFrame sorted by ``bbe_id`` then ``t``. Columns (in
        order): ``bbe_id``, ``t`` (s), ``x`` (ft), ``y`` (ft), ``z`` (ft),
        ``dist`` (ft), ``vx`` (ft/s), ``vy`` (ft/s), ``vz`` (ft/s),
        ``speed`` (ft/s). The final row per ``bbe_id`` is interpolated to
        exactly ``z = 0``, so its ``dist`` matches
        :func:`simulate_endpoint`'s ``distance`` for the same input.
        NaN-input balls produce no rows and emit a warning.
    """
    ball_list = _validate_ball(ball)

    args, n = _recycle_inputs({
        "exit_velo":         exit_velo,
        "launch_angle":      launch_angle,
        "spray_angle":       spray_angle,
        "handedness":        handedness,
        "temp_f":            temp_f,
        "elev_ft":           elev_ft,
        "relative_humidity": relative_humidity,
        "wind_velo":         wind_velo,
        "wind_direction":    wind_direction,
        "ball":              ball_list,
    })

    mass_list, circ_list = _resolve_mass_circ(args["ball"], mass_oz, circumference_in, n)

    if bbe_id is None:
        bbe_id_list = list(range(n))
    else:
        bbe_id_list = _to_list(bbe_id)
        if len(bbe_id_list) != n:
            raise ValueError(f"bbe_id must have length {n} (same as the inputs)")

    _TRAJ_COLS = ["bbe_id", "t", "x", "y", "z", "dist", "vx", "vy", "vz", "speed"]

    frames: list[pd.DataFrame] = []
    na_ids: list[str] = []

    for i in range(n):
        numeric_vals = [
            args["exit_velo"][i], args["launch_angle"][i], args["spray_angle"][i],
            args["temp_f"][i], args["elev_ft"][i], args["relative_humidity"][i],
            args["wind_velo"][i], args["wind_direction"][i],
            mass_list[i], circ_list[i],
        ]
        bid = bbe_id_list[i]
        if any(_is_na(v) for v in numeric_vals) or _is_na(args["handedness"][i]):
            na_ids.append(str(bid))
            continue
        try:
            r = _core.simulate(
                float(args["exit_velo"][i]),
                float(args["launch_angle"][i]),
                float(args["spray_angle"][i]),
                float(args["temp_f"][i]),
                int(args["elev_ft"][i]),
                str(args["handedness"][i]),
                float(args["relative_humidity"][i]),
                float(args["wind_velo"][i]),
                float(args["wind_direction"][i]),
                float(mass_list[i]),
                float(circ_list[i]),
                True,
            )
        except Exception as exc:
            warnings.warn(f"bbe_id {bid}: {exc}", stacklevel=2)
            na_ids.append(str(bid))
            continue

        path = r["path"]
        npt = len(path["t"])
        df = pd.DataFrame({
            "bbe_id": [bid] * npt,
            "t":      path["t"],
            "x":      path["x"],
            "y":      path["y"],
            "z":      path["z"],
            "dist":   path["dist"],
            "vx":     path["vx"],
            "vy":     path["vy"],
            "vz":     path["vz"],
            "speed":  path["speed"],
        }, columns=_TRAJ_COLS)
        frames.append(df)

    if na_ids:
        warnings.warn(
            f"NA or invalid inputs: bbe_id(s) {', '.join(na_ids)} omitted from trajectory",
            stacklevel=2,
        )

    if not frames:
        return pd.DataFrame(columns=_TRAJ_COLS)

    out = pd.concat(frames, ignore_index=True)
    out = out.sort_values(["bbe_id", "t"]).reset_index(drop=True)
    return out
