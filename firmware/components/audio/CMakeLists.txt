idf_component_register(SRCS "audio.c" "audio_task.c" INCLUDE_DIRS "include"
                       REQUIRES core events drivers_inmp441 freertos esp_timer log)
target_compile_options(${COMPONENT_LIB} PRIVATE -Wall -Wextra -Werror -Wshadow -Wdouble-promotion -Wstrict-prototypes)
