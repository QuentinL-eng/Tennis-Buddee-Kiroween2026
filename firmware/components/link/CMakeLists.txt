# link_sm.c is the protocol state machine and link_ext.c the raw extension delivery (both host-tested); link_ble.c is the NimBLE glue (device only).
idf_component_register(SRCS "link_sm.c" "link_ext.c" "link_ble.c" INCLUDE_DIRS "include"
                       REQUIRES backlog extension core tb_proto events bt freertos log)
target_compile_options(${COMPONENT_LIB} PRIVATE -Wall -Wextra -Werror -Wshadow -Wdouble-promotion)
