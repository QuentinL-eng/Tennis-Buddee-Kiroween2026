# ESP-IDF project for the racket. Components under components/ wrap core/ and protocol/generated/c in place
# (no copied sources, principle 1); firmware modules are added there as their tasks land.
cmake_minimum_required(VERSION 3.16)

# The app version comes from main/fw_version.h (one copy), not from `git describe`.
file(STRINGS "${CMAKE_CURRENT_LIST_DIR}/main/fw_version.h" _fw REGEX "#define FW_VERSION_(MAJOR|MINOR|PATCH) ")
string(REGEX REPLACE ".*MAJOR ([0-9]+).*MINOR ([0-9]+).*PATCH ([0-9]+).*" "\\1.\\2.\\3" PROJECT_VER "${_fw}")

set(EXTRA_COMPONENT_DIRS components)
include($ENV{IDF_PATH}/tools/cmake/project.cmake)
project(tennis_buddee_racket)
