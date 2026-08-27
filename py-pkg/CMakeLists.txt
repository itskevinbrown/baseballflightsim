cmake_minimum_required(VERSION 3.15)
project(baseballflightsim LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 14)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(pybind11 CONFIG REQUIRED)

pybind11_add_module(_core
    src/_bindings.cpp
    src/core/calc_trajectory.cpp
)

target_include_directories(_core PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/src)

install(TARGETS _core DESTINATION baseballflightsim)
