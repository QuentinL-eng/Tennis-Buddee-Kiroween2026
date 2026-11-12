# Device build: pure helpers + ESP-IDF I2S. Only inmp441.c is compiled by firmware/host.
idf_component_register(SRCS "inmp441.c" "inmp441_esp.c" INCLUDE_DIRS "include" REQUIRES esp_driver_i2s core)
target_compile_options(${COMPONENT_LIB} PRIVATE -Wall -Wextra -Werror -Wshadow -Wdouble-promotion)
