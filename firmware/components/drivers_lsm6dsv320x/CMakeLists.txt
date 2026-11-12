# Device build: logic + ESP-IDF I2C bus. Only lsm6dsv320x.c is compiled by firmware/host (fake register file).
idf_component_register(SRCS "lsm6dsv320x.c" "lsm6dsv320x_esp.c" INCLUDE_DIRS "include"
                       REQUIRES esp_driver_i2c freertos core)
target_compile_options(${COMPONENT_LIB} PRIVATE -Wall -Wextra -Werror -Wshadow -Wdouble-promotion)
