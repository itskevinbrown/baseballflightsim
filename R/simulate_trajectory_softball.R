#' Calculate softball flight trajectory
#'
#' @description
#' `simulate_trajectory_softball` simulates the full trajectory of a batted softball.
#' Returns all endpoints from [simulate_endpoint_softball()] as well
#' as the full trajectory.
#'
#' @param exit_velo Exit velocity in mph. The speed of the ball immediately after leaving the bat.
#' @param launch_angle Launch angle in degrees above the field.
#' @param spray_angle Spray angle/direction in degrees. Center field is 0, left field foul line is 45, right field foul line is -45.
#' @param temp_f Temperature, in degrees Fahrenheit.
#' @param elev_ft Feet above sea level.
#' @param handedness Batter handedness: "L" for left-handed, "R" for right-handed.
#' @param relative_humidity Relative humidity as a percentage (0-100).
#' @param wind_velo Wind velocity, in mph.
#' @param wind_direction Wind direction in degrees using same convention as `spray_angle`.
#' Value represents the direction the wind is blowing toward (0 = wind blowing out toward center field).
#' @param mass Mass of the ball, in ounces.
#' @param circumference Circumference of the ball, in inches.
#'
#' @details
#' This function implements the same physics-based trajectory simulation as
#' `simulate_trajectory()`, but with the circumference and mass of a fast-pitch softball.
#' The defaults are 12.0625 inches for circumference and 6.625 oz for mass.
#'
#' The simulation accounts for:
#' \itemize{
#'   \item Air density variations due to temperature, humidity, and elevation
#'   \item Drag coefficient changes with ball speed and spin
#'   \item Magnus force from backspin and sidespin
#'   \item Wind effects on trajectory
#' }
#'
#' @returns A list containing endpoint metrics from `simulate_endpoint()`: distance, bearing, hangtime, max_height,
#' x landing point, y landing point as well as a data frame with x, y, z, and distance at each 0.01 timestep.
#'
#' @references
#' Nathan, A.M. (2017). Analysis of Baseball Trajectories.
#' \url{https://baseball.physics.illinois.edu/TrajectoryAnalysis.pdf}
#'
#' Nathan, A.M. (2021). Trajectory Calculator 3D Version.
#' \url{https://baseball.physics.illinois.edu/trajectory-calculator-new3D.html}
#'
#' @examples
#' # Simple home run trajectory
#' simulate_trajectory_softball(exit_velo = 75, launch_angle = 30)
#'
#' # Line drive to left field
#' simulate_trajectory_softball(exit_velo = 100, launch_angle = 15,
#'                    spray_angle = 20, handedness = "R")
#'
#' # Effect of weather conditions (hot, humid day)
#' simulate_trajectory_softball(exit_velo = 100, launch_angle = 30,
#'                    temp_f = 95, relative_humidity = 80)
#'
#' # High altitude (Denver)
#' simulate_trajectory_softball(exit_velo = 100, launch_angle = 30, elev_ft = 5190)
#'
#' # Wind effects (10 mph wind blowing in from center field)
#' simulate_trajectory_softball(exit_velo = 100, launch_angle = 30,
#'                    wind_velo = 10, wind_direction = 180)
#'
#' # Batch processing with a data frame
#' \dontrun{
#' library(dplyr)
#'
#' batted_balls <- dplyr::tribble(
#'   ~launch_speed, ~launch_angle, ~spray_angle, ~stand,
#'             105,            28,            4,    "R",
#'              95,            15,           25,    "L",
#'              85,            45,          -10,    "R",
#'             100,             8,            5,    "R"
#' )
#'
#' batted_balls %>%
#'   rowwise() %>%
#'   mutate(trajectory = list(simulate_trajectory_softball(exit_velo = launch_speed,
#'                                              launch_angle = launch_angle,
#'                                              spray_angle = spray_angle,
#'                                              handedness = stand))) %>%
#'   unnest_wider(trajectory)
#' }
#'
#' @export
simulate_trajectory_softball <- function(exit_velo,
                                launch_angle,
                                spray_angle = 0,
                                handedness = "R",
                                temp_f = 70,
                                elev_ft = 15,
                                relative_humidity = 50,
                                wind_velo = 0,
                                wind_direction = 0,
                                mass = 6.625,
                                circumference = 12.0625) {
  simulate_trajectory_cpp(
    exit = exit_velo,
    launch_angle = launch_angle,
    spray_angle = spray_angle,
    temp_f = temp_f,
    elev_ft = elev_ft,
    handedness = handedness,
    RH = relative_humidity,
    vwind = wind_velo,
    phiwind = wind_direction,
    mass = mass,
    circ = circumference,
    full_traj = TRUE)
}
