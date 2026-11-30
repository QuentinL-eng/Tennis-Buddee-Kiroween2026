# Every firmware module is listed so the racket build compiles it with -Werror even before main wires it up.
idf_component_register(SRCS "main.c" "pipeline_task.c" "link_task.c" "console.c" "bench_gyro_fs.c" INCLUDE_DIRS "."
                       REQUIRES core tb_proto ringbuf events pipeline sampling audio drivers_inmp441 crashlog shots
                                commands storage backlog extension kvstore fwconfig link drivers_battery diag drivers_lsm6dsv320x
                                esp_timer esp_driver_usb_serial_jtag esp_system log)
target_compile_options(${COMPONENT_LIB} PRIVATE -Wall -Wextra -Werror -Wshadow -Wdouble-promotion)
