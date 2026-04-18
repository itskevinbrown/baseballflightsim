#include <Rcpp.h>
#include <iostream>
#include <cmath>
#include <vector>
// #include <fstream> // maybe delete
#include <string>
#include <algorithm>

using namespace Rcpp;

// This is a simple example of exporting a C++ function to R. You can
// source this function into an R session using the Rcpp::sourceCpp
// function (or via the Source button on the editor toolbar). Learn
// more about Rcpp at:
//
//   http://www.rcpp.org/
//   http://adv-r.had.co.nz/Rcpp.html
//   http://gallery.rcpp.org/
//

// Function to return first n elements of a vector
static std::vector<double> getFirstN(const std::vector<double>& vec, int n) {
  if (n > vec.size()) n = vec.size();
  return std::vector<double>(vec.begin(), vec.begin() + n + 1);
}

// Square function instead of using pow(value, 2), which is slower
static double square(double value) {
  return value * value;
}

// Function to dist where z (height) is zero
// z1 is second from last z, z2 is last z. d1 is second to last dist, d2 is last dist
static double get_endpoint_dist(double z1, double z2, double d1, double d2) {
  double z_tot { z1 - z2 };
  double z_zero_fraction { z1 / z_tot};
  double dist_diff { d2 - d1 };
  double dist_add { dist_diff * z_zero_fraction };
  double final_dist { d1 + dist_add };
  return final_dist;
}

// Function to dist where z (height) is zero
// z1 is second from last z, z2 is last z. d1 is second to last dist, d2 is last dist

// [[Rcpp::export]]
List simulate_trajectory_cpp(double exit,
                             double launch_angle,
                             double spray_angle,
                             double temp_f,
                             int elev_ft,
                             char handedness,
                             double RH,
                             double vwind,
                             double phiwind,
                             double mass,
                             double circ,
                             bool full_traj) {

  double sign {};

  // Check for both uppercase and lowercase versions
  if (handedness == 'R' || handedness == 'r') {
    sign = 1.0;
  }
  else if (handedness == 'L' || handedness == 'l') {
    sign = -1.0;
  }
  else {
    stop("Error: Invalid character. Expected 'R' or 'L'.");
  }

  // Pre-compute constants
  constexpr double dt { 0.01 };
  constexpr double dt_squared = dt * dt;
  constexpr double half_dt_squared = 0.5 * dt_squared;
  constexpr double pi_over_30 = M_PI / 30.0;
  constexpr double rad_to_deg = 180.0 / M_PI;
  constexpr double deg_to_rad = M_PI / 180.0;

  // Smart vector sizing based on exit velocity
  const int tSteps = static_cast<int>(std::min(1200.0, exit * 6.0 + 300.0));

  // const double mass { 5.125 };
  // const double circ { 9.125 };

  const double temp = (5.0 / 9.0) * (temp_f - 32);
  const double elev = elev_ft / 3.2808;
  const double phi = spray_angle;

  const double backspin = -763.0 + (120.0 * launch_angle) + (21.0 * phi * sign);
  const double sidespin = -sign * 849.0 - 94.0 * phi;

  constexpr double g { 32.174 };
  constexpr double beta { 0.0001217 };
  constexpr double pressure_hg { 29.92 };
  constexpr double wg { 0 };
  constexpr double tau { 10000.0 };
  constexpr double tau_factor = tau * 146.7;

  const double pressure = pressure_hg * 1000 / 39.37;

  const double SVP = 4.5841 * exp((18.687 - temp / 234.5) * temp / (257.14 + temp));
  const double rho_kg = 1.2929 * (273.0 / (temp + 273.0) * (pressure * exp(-beta * elev) - 0.3783 * RH * SVP / 100.0) / 760.0);
  const double rho_lb = rho_kg * 0.06261;

  const double c0 = 0.07182 * rho_lb * (5.125 / mass) * square(circ / 9.125);
  const double K = c0;

  const double spin = sqrt(square(backspin) + square(sidespin));
  const double spin_over_1000 = spin / 1000.0;

  const double v0 = exit * 1.467;

  // Pre-compute trigonometric values
  const double cos_launch = cos(launch_angle * deg_to_rad);
  const double sin_launch = sin(launch_angle * deg_to_rad);
  const double cos_phi = cos(phi * deg_to_rad);
  const double sin_phi = sin(phi * deg_to_rad);
  const double cos_phiwind = cos(phiwind * deg_to_rad);
  const double sin_phiwind = sin(phiwind * deg_to_rad);

  const double v0x = exit * 1.467 * cos_launch * sin_phi;
  const double v0y = exit * 1.467 * cos_launch * cos_phi;
  const double v0z = exit * 1.467 * sin_launch;

  const double vxw = vwind * 1.467 * sin_phiwind;
  const double vyw = vwind * 1.467 * cos_phiwind;

  double vx = v0x;
  double vy = v0y;
  double vz = v0z;

  // Starting xyz in feet
  double z = 3.0;
  double y = 2.0;
  double x = 0.0;

  const double wx = (backspin * cos_phi - sidespin * sin_launch * sin_phi + wg * v0x / v0) * pi_over_30;
  const double wy = (-backspin * sin_phi - sidespin * sin_launch * cos_phi + wg * v0y / v0) * pi_over_30;
  const double wz = (sidespin * cos_launch + wg * v0z / v0) * pi_over_30;

  const double omega = sqrt(square(backspin) + square(sidespin)) * pi_over_30;
  const double romega = (circ / 2.0 / M_PI) * omega / 12.0;

  const double v0x_rel = v0x - vxw;
  const double v0y_rel = v0y - vyw;
  const double vw0 = sqrt(square(v0x_rel) + square(v0y_rel) + square(v0z));

  double S = romega / vw0;

  constexpr double cl0 = 0.583;
  constexpr double cl1 = 2.333;
  constexpr double cl2 = 1.120;
  constexpr double cd0 = 0.3008;
  constexpr double cdspin = 0.0292;

  double cd = cd0 + cdspin * spin_over_1000;
  double cl = cl2 * S / (cl0 + cl1 * S);

  // Create vectors - only allocate what we need
  std::vector<double> xArray, yArray, zArray;
  std::vector<double> vxArray, vyArray, vzArray;
  std::vector<double> vwArray, secArray, SArray;
  std::vector<double> distArray, bearingArray;

  if (full_traj) {
    // Only allocate full arrays if we need the trajectory
    xArray.reserve(tSteps);
    yArray.reserve(tSteps);
    zArray.reserve(tSteps);
    vxArray.reserve(tSteps);
    vyArray.reserve(tSteps);
    vzArray.reserve(tSteps);
    vwArray.reserve(tSteps);
    secArray.reserve(tSteps);
    SArray.reserve(tSteps);
    distArray.reserve(tSteps);
    bearingArray.reserve(tSteps);
  } else {
    // Minimal allocation for endpoint-only calculation
    xArray.reserve(50);
    yArray.reserve(50);
    zArray.reserve(50);
    vxArray.reserve(50);
    vyArray.reserve(50);
    vzArray.reserve(50);
    vwArray.reserve(50);
    secArray.reserve(50);
    SArray.reserve(50);
  }

  // Initialize first values
  xArray.push_back(x);
  yArray.push_back(y);
  zArray.push_back(z);
  vxArray.push_back(vx);
  vyArray.push_back(vy);
  vzArray.push_back(vz);
  vwArray.push_back(vw0);
  secArray.push_back(0.0);
  SArray.push_back(S);

  if (full_traj) {
    distArray.push_back(sqrt(square(x) + square(y)));
    bearingArray.push_back(0.0);
  }

  double adragx = -K * cd * vw0 * v0x_rel;
  double adragy = -K * cd * vw0 * v0y_rel;
  double adragz = -K * cd * vw0 * vz;

  const double K_cl_over_omega = K * cl / omega;
  double aMagx = K_cl_over_omega * vw0 * (wy * vz - wz * v0y_rel);
  double aMagy = K_cl_over_omega * vw0 * (wz * v0x_rel - wx * vz);
  double aMagz = K_cl_over_omega * vw0 * (wx * v0y_rel - wy * v0x_rel);

  double ax = adragx + aMagx;
  double ay = adragy + aMagy;
  double az = adragz + aMagz - g;

  int i = 0;
  double max_height = z;

  // Main integration loop
  while (z >= 0 && i < tSteps - 1) {
    // Cache frequently used values
    const double vw_current = vwArray[i];
    const double sec_current = secArray[i];
    const double vx_current = vxArray[i];
    const double vy_current = vyArray[i];
    const double vz_current = vzArray[i];
    const double vx_rel = vx_current - vxw;
    const double vy_rel = vy_current - vyw;

    // Cache expensive exponential calculations
    const double exp_time_tau = exp(-sec_current / tau);
    const double exp_time_tau_factor = exp(-sec_current / (tau_factor / vw_current));

    cd = cd0 + cdspin * spin_over_1000 * exp_time_tau_factor;
    cl = cl2 * SArray[i] / (cl0 + cl1 * SArray[i]);

    const double K_cd_vw = K * cd * vw_current;
    adragx = -K_cd_vw * vx_rel;
    adragy = -K_cd_vw * vy_rel;
    adragz = -K_cd_vw * vz_current;

    const double K_cl_over_omega_vw = K * cl / omega * vw_current;
    aMagx = K_cl_over_omega_vw * (wy * vz_current - wz * vy_rel);
    aMagy = K_cl_over_omega_vw * (wz * vx_rel - wx * vz_current);
    aMagz = K_cl_over_omega_vw * (wx * vy_rel - wy * vx_rel);

    ax = adragx + aMagx;
    ay = adragy + aMagy;
    az = adragz + aMagz - g;

    // Update positions
    x += vx_current * dt + ax * half_dt_squared;
    y += vy_current * dt + ay * half_dt_squared;
    z += vz_current * dt + az * half_dt_squared;

    // Update velocities
    vx = vx_current + ax * dt;
    vy = vy_current + ay * dt;
    vz = vz_current + az * dt;

    // Store values
    xArray.push_back(x);
    yArray.push_back(y);
    zArray.push_back(z);
    vxArray.push_back(vx);
    vyArray.push_back(vy);
    vzArray.push_back(vz);

    const double vx_rel_new = vx - vxw;
    const double vy_rel_new = vy - vyw;
    const double vw_new = sqrt(square(vx_rel_new) + square(vy_rel_new) + square(vz));
    vwArray.push_back(vw_new);

    const double sec_new = sec_current + dt;
    secArray.push_back(sec_new);

    SArray.push_back((romega / vw_new) * exp(-sec_new / (tau_factor / vw_new)));

    if (full_traj) {
      distArray.push_back(sqrt(square(x) + square(y)));
      bearingArray.push_back(atan2(x, y) * rad_to_deg);
    }

    // Track max height
    if (z > max_height) {
      max_height = z;
    }

    i++;
  }

  const int end = i;

  // Calculate endpoint distance using interpolation
  const double distFeet = get_endpoint_dist(zArray[end - 1], zArray[end],
                                            sqrt(square(xArray[end - 1]) + square(yArray[end - 1])),
                                            sqrt(square(xArray[end]) + square(yArray[end])));

  const double finalBearing = full_traj ? bearingArray[end] : atan2(xArray[end], yArray[end]) * rad_to_deg;
  const double hangTime = secArray[end];
  const double end_x = (xArray[end] + xArray[end - 1]) / 2.0;
  const double end_y = (yArray[end] + yArray[end - 1]) / 2.0;

  if (full_traj) {
    // Only create vectors for trajectory if needed
    std::vector<double> xVector(xArray.begin(), xArray.begin() + end + 1);
    std::vector<double> yVector(yArray.begin(), yArray.begin() + end + 1);
    std::vector<double> zVector(zArray.begin(), zArray.begin() + end + 1);
    std::vector<double> tVector(secArray.begin(), secArray.begin() + end + 1);
    std::vector<double> distVector(distArray.begin(), distArray.begin() + end + 1);

    DataFrame trajectory = DataFrame::create(
      _["t"] = tVector,
      _["x"] = xVector,
      _["y"] = yVector,
      _["z"] = zVector,
      _["dist"] = distVector
    );

    return List::create(
      Named("distance") = distFeet,
      Named("bearing") = finalBearing,
      Named("hangtime") = hangTime,
      Named("max_height") = max_height,
      Named("x") = end_x,
      Named("y") = end_y,
      Named("trajectory") = trajectory
    );
  } else {
    return List::create(
      Named("distance") = distFeet,
      Named("bearing") = finalBearing,
      Named("hangtime") = hangTime,
      Named("max_height") = max_height,
      Named("x") = end_x,
      Named("y") = end_y
    );
  }
}



