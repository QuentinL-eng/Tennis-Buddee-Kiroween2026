idf_component_register(SRCS "crashlog.c" "crashlog_esp.c" INCLUDE_DIRS "include"
                       REQUIRES kvstore tb_proto espcoredump esp_timer esp_system log)
target_compile_options(${COMPONENT_LIB} PRIVATE -Wall -Wextra -Werror -Wshadow -Wdouble-promotion -Wstrict-prototypes)
