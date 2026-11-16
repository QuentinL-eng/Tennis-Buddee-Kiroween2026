# Device build: interface + ESP-IDF partition backend. storage_fake.c is only compiled by firmware/host.
idf_component_register(SRCS "storage.c" "storage_esp.c" INCLUDE_DIRS "include" REQUIRES esp_partition esp_timer freertos)
target_compile_options(${COMPONENT_LIB} PRIVATE -Wall -Wextra -Werror -Wshadow -Wdouble-promotion)
