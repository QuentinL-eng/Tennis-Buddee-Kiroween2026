idf_component_register(SRCS "sampling.c" "sampling_task.c" INCLUDE_DIRS "include"
                       REQUIRES core ringbuf extension drivers_lsm6dsv320x freertos esp_timer esp_system log)
target_compile_options(${COMPONENT_LIB} PRIVATE -ffp-contract=off -Wall -Wextra -Werror -Wshadow -Wdouble-promotion
                       -Wstrict-prototypes)
