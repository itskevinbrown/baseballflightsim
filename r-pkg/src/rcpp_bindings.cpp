#include <Rcpp.h>
#include "core/baseball_trajectory.h"

using namespace Rcpp;

// [[Rcpp::export]]
List simulate_trajectory_cpp(double exit,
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
                             bool   full_traj) {

  baseball::SimResult r;
  try {
    r = baseball::simulate(exit, launch_angle, spray_angle, temp_f, elev_ft,
                           handedness, RH, vwind, phiwind, mass, circ, full_traj);
  } catch (const std::invalid_argument& e) {
    stop(e.what());
  }

  if (full_traj) {
    size_t n = r.path.size();
    NumericVector tV(n), xV(n), yV(n), zV(n), dV(n), vxV(n), vyV(n), vzV(n), spV(n);
    for (size_t j = 0; j < n; ++j) {
      const baseball::TrajectoryPoint& pt = r.path[j];
      tV[j]  = pt.t;    xV[j]  = pt.x;    yV[j]  = pt.y;
      zV[j]  = pt.z;    dV[j]  = pt.dist;
      vxV[j] = pt.vx;   vyV[j] = pt.vy;   vzV[j] = pt.vz;
      spV[j] = pt.speed;
    }
    DataFrame traj = DataFrame::create(
      _["t"]     = tV,
      _["x"]     = xV,
      _["y"]     = yV,
      _["z"]     = zV,
      _["dist"]  = dV,
      _["vx"]    = vxV,
      _["vy"]    = vyV,
      _["vz"]    = vzV,
      _["speed"] = spV
    );
    return List::create(
      Named("distance")      = r.distance,
      Named("bearing")       = r.bearing,
      Named("hangtime")      = r.hangtime,
      Named("max_height")    = r.max_height,
      Named("x")             = r.x_land,
      Named("y")             = r.y_land,
      Named("end_speed")     = r.end_speed,
      Named("descent_angle") = r.descent_angle,
      Named("trajectory")    = traj
    );
  }

  return List::create(
    Named("distance")      = r.distance,
    Named("bearing")       = r.bearing,
    Named("hangtime")      = r.hangtime,
    Named("max_height")    = r.max_height,
    Named("x")             = r.x_land,
    Named("y")             = r.y_land,
    Named("end_speed")     = r.end_speed,
    Named("descent_angle") = r.descent_angle
  );
}
