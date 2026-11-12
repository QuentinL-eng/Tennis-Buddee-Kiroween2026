# ESP-IDF component that compiles core/ in place for the racket (principle 1: the same sources as every binding).
set(CORE_DIR "${CMAKE_CURRENT_LIST_DIR}/../../../core")
file(GLOB CORE_SRCS "${CORE_DIR}/src/*.c")
idf_component_register(SRCS ${CORE_SRCS} INCLUDE_DIRS "${CORE_DIR}/include")
# -ffp-contract=off: ADR 0006. -Wdouble-promotion matters doubly here: the ESP32-C3 has no FPU.
target_compile_options(${COMPONENT_LIB} PRIVATE -ffp-contract=off -Wall -Wextra -Werror -Wshadow
                       -Wdouble-promotion -Wstrict-prototypes)
