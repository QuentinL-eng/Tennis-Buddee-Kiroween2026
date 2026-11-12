idf_component_register(SRCS "pipeline.c" INCLUDE_DIRS "include" REQUIRES core ringbuf events)
# -ffp-contract=off: ADR 0006 (the same float results as the golden replays).
target_compile_options(${COMPONENT_LIB} PRIVATE -ffp-contract=off -Wall -Wextra -Werror -Wshadow -Wdouble-promotion
                       -Wstrict-prototypes)
