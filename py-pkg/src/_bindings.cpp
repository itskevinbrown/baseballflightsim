#include <pybind11/pybind11.h>
#include <pybind11/stl.h>
#include "core/baseball_trajectory.h"

namespace py = pybind11;

PYBIND11_MODULE(_core, m) {
    m.doc() = "pybind11 bindings for the baseball trajectory physics core";

    m.def(
        "simulate",
        [](double             exit_velo,
           double             launch_angle,
           double             spray_angle,
           double             temp_f,
           int                elev_ft,
           const std::string& handedness,
           double             RH,
           double             vwind,
           double             phiwind,
           double             mass,
           double             circ,
           bool               full_traj) -> py::dict
        {
            if (handedness.empty()) {
                throw std::invalid_argument("handedness must be 'R' or 'L'");
            }
            baseball::SimResult r = baseball::simulate(
                exit_velo, launch_angle, spray_angle, temp_f, elev_ft,
                static_cast<char>(handedness[0]),
                RH, vwind, phiwind, mass, circ, full_traj
            );

            py::dict out;
            out["distance"]      = r.distance;
            out["bearing"]       = r.bearing;
            out["hangtime"]      = r.hangtime;
            out["max_height"]    = r.max_height;
            out["x_land"]        = r.x_land;
            out["y_land"]        = r.y_land;
            out["end_speed"]     = r.end_speed;
            out["descent_angle"] = r.descent_angle;

            if (full_traj) {
                const std::size_t n = r.path.size();
                std::vector<double> t(n), x(n), y(n), z(n),
                                    dist(n), vx(n), vy(n), vz(n), speed(n);
                for (std::size_t j = 0; j < n; ++j) {
                    const auto& pt = r.path[j];
                    t[j]     = pt.t;
                    x[j]     = pt.x;
                    y[j]     = pt.y;
                    z[j]     = pt.z;
                    dist[j]  = pt.dist;
                    vx[j]    = pt.vx;
                    vy[j]    = pt.vy;
                    vz[j]    = pt.vz;
                    speed[j] = pt.speed;
                }
                py::dict path;
                path["t"]     = t;
                path["x"]     = x;
                path["y"]     = y;
                path["z"]     = z;
                path["dist"]  = dist;
                path["vx"]    = vx;
                path["vy"]    = vy;
                path["vz"]    = vz;
                path["speed"] = speed;
                out["path"] = path;
            }

            return out;
        },
        py::arg("exit_velo"),
        py::arg("launch_angle"),
        py::arg("spray_angle"),
        py::arg("temp_f"),
        py::arg("elev_ft"),
        py::arg("handedness"),
        py::arg("RH"),
        py::arg("vwind"),
        py::arg("phiwind"),
        py::arg("mass"),
        py::arg("circ"),
        py::arg("full_traj"),
        "Run the trajectory integrator for a single batted ball.\n\n"
        "Returns a dict with endpoint scalars (distance, bearing, hangtime, "
        "max_height, x_land, y_land, end_speed, descent_angle). When "
        "full_traj=True also adds key 'path', a dict of equal-length lists "
        "(t, x, y, z, dist, vx, vy, vz, speed)."
    );
}
