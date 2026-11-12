# Device build uses the FreeRTOS implementation; events_host.c is only compiled by firmware/host.
idf_component_register(SRCS "events_freertos.c" INCLUDE_DIRS "include" REQUIRES freertos)
target_compile_options(${COMPONENT_LIB} PRIVATE -Wall -Wextra -Werror -Wshadow -Wdouble-promotion)
