#pragma once
#include <vector>
#include <stdexcept>

namespace baseball {

struct TrajectoryPoint {
    double t, x, y, z, dist, vx, vy, vz, speed;
};

struct SimResult {
    double distance, bearing, hangtime, max_height;
    double x_land, y_land, end_speed, descent_angle;
    std::vector<TrajectoryPoint> path;   // populated only when full_traj = true
};

SimResult simulate(double exit,
                   double launch_angle,
                   double spray_angle,
                   double temp_f,
                   int    elev_ft,
                   char   handedness,
                   double RH,
                   double vwind,
                   double phiwind,
                   double mass,
                   double circ,
                   bool   full_traj);

} // namespace baseball
