# Device build: NVS backend. kvstore_fake.c is only compiled by firmware/host.
idf_component_register(SRCS "kvstore_nvs.c" INCLUDE_DIRS "include" REQUIRES nvs_flash)
target_compile_options(${COMPONENT_LIB} PRIVATE -Wall -Wextra -Werror -Wshadow -Wdouble-promotion)
