#include "baseball_trajectory.h"
#include <cmath>
#include <vector>
#include <algorithm>

static double square(double v) { return v * v; }

namespace baseball {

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
                   bool   full_traj) {

  double sign {};
  if      (handedness == 'R' || handedness == 'r') sign =  1.0;
  else if (handedness == 'L' || handedness == 'l') sign = -1.0;
  else throw std::invalid_argument("Invalid handedness: expected 'R' or 'L'.");

  // ── Fixed integration step (not a public argument) ─────────────────────────
  constexpr double dt              = 0.01;
  constexpr double half_dt_sq      = 0.5 * dt * dt;

  // ── Constants ───────────────────────────────────────────────────────────────
  constexpr double pi_over_30  = M_PI / 30.0;
  constexpr double rad_to_deg  = 180.0 / M_PI;
  constexpr double deg_to_rad  = M_PI / 180.0;
  constexpr double fps_per_mph = 1.467;          // ft/s per mph

  constexpr double g           = 32.174;
  constexpr double beta        = 0.0001217;
  constexpr double pressure_hg = 29.92;
  constexpr double wg          = 0.0;
  constexpr double tau         = 10000.0;
  constexpr double tau_factor  = tau * 146.7;

  constexpr double cl0    = 0.583;
  constexpr double cl1    = 2.333;
  constexpr double cl2    = 1.120;
  constexpr double cd0    = 0.3008;
  constexpr double cdspin = 0.0292;

  // ── Air density ─────────────────────────────────────────────────────────────
  const double temp     = (5.0 / 9.0) * (temp_f - 32.0);
  const double elev     = elev_ft / 3.2808;
  const double pressure = pressure_hg * 1000.0 / 39.37;
  const double SVP      = 4.5841 * exp((18.687 - temp / 234.5) * temp / (257.14 + temp));
  const double rho_kg   = 1.2929 * (273.0 / (temp + 273.0) *
                           (pressure * exp(-beta * elev) - 0.3783 * RH * SVP / 100.0) / 760.0);
  const double K        = 0.07182 * rho_kg * 0.06261 * (5.125 / mass) * square(circ / 9.125);

  // ── Spin ────────────────────────────────────────────────────────────────────
  const double phi      = spray_angle;
  const double backspin = -763.0 + 120.0 * launch_angle + 21.0 * phi * sign;
  const double sidespin = -sign * 849.0 - 94.0 * phi;
  const double spin     = sqrt(square(backspin) + square(sidespin));
  const double spin_k   = spin / 1000.0;
  const double omega    = spin * pi_over_30;
  const double romega   = (circ / (2.0 * M_PI)) * omega / 12.0;

  // ── Initial velocity ────────────────────────────────────────────────────────
  const double cos_la  = cos(launch_angle * deg_to_rad);
  const double sin_la  = sin(launch_angle * deg_to_rad);
  const double cos_phi = cos(phi * deg_to_rad);
  const double sin_phi = sin(phi * deg_to_rad);

  const double v0  = exit * fps_per_mph;
  const double v0x = v0 * cos_la * sin_phi;
  const double v0y = v0 * cos_la * cos_phi;
  const double v0z = v0 * sin_la;

  // ── Wind ────────────────────────────────────────────────────────────────────
  const double vxw = vwind * fps_per_mph * sin(phiwind * deg_to_rad);
  const double vyw = vwind * fps_per_mph * cos(phiwind * deg_to_rad);

  // ── Spin-axis components ─────────────────────────────────────────────────────
  const double wx = (backspin * cos_phi - sidespin * sin_la * sin_phi + wg * v0x / v0) * pi_over_30;
  const double wy = (-backspin * sin_phi - sidespin * sin_la * cos_phi + wg * v0y / v0) * pi_over_30;
  const double wz = (sidespin * cos_la + wg * v0z / v0) * pi_over_30;

  // ── Contact point (t = 0 position) ──────────────────────────────────────────
  constexpr double x0 = 0.0;
  constexpr double y0 = 2.0;
  constexpr double z0 = 3.0;

  double x = x0, y = y0, z = z0;
  double vx = v0x, vy = v0y, vz = v0z;

  // ── Storage ─────────────────────────────────────────────────────────────────
  // tSteps: physics-based upper bound used by BOTH paths — must be identical so
  // full_traj=false and full_traj=true produce the same endpoint metrics.
  const int tSteps    = static_cast<int>(std::min(1200.0, exit * 6.0 + 300.0));
  const int reserve_n = full_traj ? tSteps : 50;

  std::vector<double> xA, yA, zA, tA, vxA, vyA, vzA, distA, vwA, SA;
  xA.reserve(reserve_n); yA.reserve(reserve_n); zA.reserve(reserve_n);
  tA.reserve(reserve_n);
  vxA.reserve(reserve_n); vyA.reserve(reserve_n); vzA.reserve(reserve_n);
  distA.reserve(reserve_n); vwA.reserve(reserve_n); SA.reserve(reserve_n);

  const double v0xr = v0x - vxw;
  const double v0yr = v0y - vyw;
  const double vw0  = sqrt(square(v0xr) + square(v0yr) + square(v0z));
  const double S0   = romega / vw0;

  xA.push_back(x);  yA.push_back(y);  zA.push_back(z);
  tA.push_back(0.0);
  vxA.push_back(vx); vyA.push_back(vy); vzA.push_back(vz);
  distA.push_back(sqrt(square(x0) + square(y0)));  // distance from home plate to contact point
  vwA.push_back(vw0); SA.push_back(S0);

  // ── Integration loop ─────────────────────────────────────────────────────────
  double max_height = z;
  double cd = cd0 + cdspin * spin_k;
  double cl = cl2 * S0 / (cl0 + cl1 * S0);
  int i = 0;
  while (z >= 0.0 && i < tSteps - 1) {
    const double vw_i  = vwA[i];
    const double t_i   = tA[i];
    const double vx_i  = vxA[i];
    const double vy_i  = vyA[i];
    const double vz_i  = vzA[i];
    const double vxr   = vx_i - vxw;
    const double vyr   = vy_i - vyw;

    cd = cd0 + cdspin * spin_k * exp(-t_i / (tau_factor / vw_i));
    cl = cl2 * SA[i] / (cl0 + cl1 * SA[i]);

    const double K_cd_vw         = K * cd * vw_i;
    const double K_cl_omega_vw   = K * cl / omega * vw_i;

    const double ax = -K_cd_vw * vxr + K_cl_omega_vw * (wy * vz_i - wz * vyr);
    const double ay = -K_cd_vw * vyr + K_cl_omega_vw * (wz * vxr  - wx * vz_i);
    const double az = -K_cd_vw * vz_i + K_cl_omega_vw * (wx * vyr  - wy * vxr) - g;

    x  += vx_i * dt + ax * half_dt_sq;
    y  += vy_i * dt + ay * half_dt_sq;
    z  += vz_i * dt + az * half_dt_sq;
    vx  = vx_i + ax * dt;
    vy  = vy_i + ay * dt;
    vz  = vz_i + az * dt;

    xA.push_back(x);  yA.push_back(y);  zA.push_back(z);
    vxA.push_back(vx); vyA.push_back(vy); vzA.push_back(vz);
    distA.push_back(sqrt(square(x) + square(y)));

    const double t_new  = t_i + dt;
    tA.push_back(t_new);

    const double vxr_new = vx - vxw;
    const double vyr_new = vy - vyw;
    const double vw_new  = sqrt(square(vxr_new) + square(vyr_new) + square(vz));
    vwA.push_back(vw_new);
    SA.push_back((romega / vw_new) * exp(-t_new / (tau_factor / vw_new)));

    if (z > max_height) max_height = z;
    i++;
  }

  const int end = i;

  // ── Interpolate to exact z = 0 crossing ─────────────────────────────────────
  const double z1   = zA[end - 1];
  const double z2   = zA[end];
  const double frac = z1 / (z1 - z2);

  const double x_land  = xA[end-1]  + frac * (xA[end]  - xA[end-1]);
  const double y_land  = yA[end-1]  + frac * (yA[end]  - yA[end-1]);
  const double t_land  = tA[end-1]  + frac * (tA[end]  - tA[end-1]);
  const double vx_land = vxA[end-1] + frac * (vxA[end] - vxA[end-1]);
  const double vy_land = vyA[end-1] + frac * (vyA[end] - vyA[end-1]);
  const double vz_land = vzA[end-1] + frac * (vzA[end] - vzA[end-1]);
  const double d_land  = sqrt(square(x_land) + square(y_land));

  const double bearing     = atan2(x_land, y_land) * rad_to_deg;
  const double speed_land  = sqrt(square(vx_land) + square(vy_land) + square(vz_land));
  const double end_speed   = speed_land / fps_per_mph;
  const double desc_angle  = atan2(-vz_land, sqrt(square(vx_land) + square(vy_land))) * rad_to_deg;

  // ── Build result ────────────────────────────────────────────────────────────
  SimResult result;
  result.distance      = d_land;
  result.bearing       = bearing;
  result.hangtime      = t_land;
  result.max_height    = max_height;
  result.x_land        = x_land;
  result.y_land        = y_land;
  result.end_speed     = end_speed;
  result.descent_angle = desc_angle;

  if (full_traj) {
    const int n_sim = end;   // rows 0 .. end-1, then the interpolated landing row
    result.path.reserve(n_sim + 1);

    for (int j = 0; j < n_sim; ++j) {
      TrajectoryPoint pt;
      pt.t     = tA[j];
      pt.x     = xA[j];
      pt.y     = yA[j];
      pt.z     = zA[j];
      pt.dist  = distA[j];
      pt.vx    = vxA[j]  / fps_per_mph;
      pt.vy    = vyA[j]  / fps_per_mph;
      pt.vz    = vzA[j]  / fps_per_mph;
      pt.speed = sqrt(square(vxA[j]) + square(vyA[j]) + square(vzA[j])) / fps_per_mph;
      result.path.push_back(pt);
    }

    // Interpolated landing row
    TrajectoryPoint landing;
    landing.t     = t_land;
    landing.x     = x_land;
    landing.y     = y_land;
    landing.z     = 0.0;
    landing.dist  = d_land;
    landing.vx    = vx_land  / fps_per_mph;
    landing.vy    = vy_land  / fps_per_mph;
    landing.vz    = vz_land  / fps_per_mph;
    landing.speed = speed_land / fps_per_mph;
    result.path.push_back(landing);
  }

  return result;
}

} // namespace baseball
