# baseballflightsim <img src="r-pkg/man/figures/logo.png" align="right" height="139" />

A physics-based batted-ball flight simulator, built on Alan Nathan's
trajectory model and validated against real Statcast data. Input an exit
velocity and launch angle and get back where the ball lands, or its full flight
path through the air.

Available in both R and Python.

- 📦 **R** — [`r-pkg/`](r-pkg/) · `devtools::install_github("itskevinbrown/baseballflightsim", subdir = "r-pkg")`
- 🐍 **Python** — [`py-pkg/`](py-pkg/)
  - pip: `pip install "baseballflightsim @ git+https://github.com/itskevinbrown/baseballflightsim.git#subdirectory=py-pkg"`
  - uv: `uv add "baseballflightsim @ git+https://github.com/itskevinbrown/baseballflightsim.git#subdirectory=py-pkg"`
- 🌐 **Web App** [baseballflightsim.com](https://baseballflightsim.com)

## What it does

Two core functions, in both languages: one returns where a batted ball
lands, the other returns its full flight path. Both take exit velocity,
launch angle, spray angle, and environmental conditions (temperature,
elevation, humidity, wind) as input.

```
simulate_endpoint(exit_velo = 105, launch_angle = 28)
# Returns: distance, bearing, hang time, landing spot, and more

simulate_trajectory(exit_velo = 105, launch_angle = 28)
# Returns: position and velocity at every 0.01s timestep
```

Full parameter reference and examples: [R](r-pkg/) · [Python](py-pkg/)

## Implementation

Both language packages share a single C++ physics core
([`core/`](core/)), implementing Alan Nathan's trajectory equations — so the
physics behaves identically whether you're working in R or Python.

## References

Nathan, A.M. (2007). *The effect of spin on the flight of a baseball.*
<https://baseball.physics.illinois.edu/AJPFeb08.pdf>

Nathan, A.M. (2017). *Trajectory Calculator 3D Version.*
<https://baseball.physics.illinois.edu/trajectory-calculator-new3D.html>

## License

MIT © Kevin Brown