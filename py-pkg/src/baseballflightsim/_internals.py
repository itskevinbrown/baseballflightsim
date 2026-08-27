from __future__ import annotations

import math
from typing import Any

_BALL_PRESETS: dict[str, dict[str, float]] = {
    "baseball": {"mass_oz": 5.125, "circumference_in": 9.125},
    "softball": {"mass_oz": 6.625, "circumference_in": 12.0625},
}


def _to_list(v: Any) -> list:
    """Coerce a scalar or array-like to a Python list."""
    if v is None:
        return [v]
    if hasattr(v, "__iter__") and not isinstance(v, str):
        return list(v)
    return [v]


def _validate_ball(ball: Any) -> list[str]:
    lst = _to_list(ball)
    bad = [b for b in lst if b not in _BALL_PRESETS]
    if bad:
        raise ValueError(
            f"ball must be 'baseball' or 'softball'; invalid value(s): {bad}"
        )
    return lst


def _recycle_inputs(kwargs: dict[str, Any]) -> tuple[dict[str, list], int]:
    """Coerce all values to lists; recycle length-1 to n; error on mismatches."""
    lists = {k: _to_list(v) for k, v in kwargs.items()}
    lengths = {k: len(v) for k, v in lists.items()}
    n = max(lengths.values())
    bad = [k for k, l in lengths.items() if l != 1 and l != n]
    if bad:
        raise ValueError(
            f"length mismatch for argument(s): {bad} (expected length 1 or {n})"
        )
    return {k: v * n if len(v) == 1 else v for k, v in lists.items()}, n


def _resolve_mass_circ(
    ball_vec: list[str],
    mass_oz: Any,
    circumference_in: Any,
    n: int,
) -> tuple[list[float], list[float]]:
    if mass_oz is None:
        mass_list: list[float] = [_BALL_PRESETS[b]["mass_oz"] for b in ball_vec]
    else:
        m = _to_list(mass_oz)
        if len(m) == 1:
            mass_list = m * n
        elif len(m) == n:
            mass_list = list(m)
        else:
            raise ValueError(f"mass_oz must have length 1 or {n}")

    if circumference_in is None:
        circ_list: list[float] = [_BALL_PRESETS[b]["circumference_in"] for b in ball_vec]
    else:
        c = _to_list(circumference_in)
        if len(c) == 1:
            circ_list = c * n
        elif len(c) == n:
            circ_list = list(c)
        else:
            raise ValueError(f"circumference_in must have length 1 or {n}")

    return mass_list, circ_list


def _is_na(v: Any) -> bool:
    """True for None, NaN (float or numpy scalar), or any value where v != v."""
    if v is None:
        return True
    if isinstance(v, str):
        return False
    try:
        return bool(v != v)  # NaN is the only value where v != v
    except TypeError:
        return False


_NA_ROW: dict[str, float] = {
    "distance":      math.nan,
    "bearing":       math.nan,
    "hangtime":      math.nan,
    "max_height":    math.nan,
    "x_land":        math.nan,
    "y_land":        math.nan,
    "end_speed":     math.nan,
    "descent_angle": math.nan,
}
