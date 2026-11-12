# Device build: logic + ADC. Only battery.c is compiled by firmware/host.
idf_component_register(SRCS "battery.c" "battery_esp.c" INCLUDE_DIRS "include" REQUIRES esp_adc core tb_proto)
target_compile_options(${COMPONENT_LIB} PRIVATE -Wall -Wextra -Werror -Wshadow -Wdouble-promotion)
