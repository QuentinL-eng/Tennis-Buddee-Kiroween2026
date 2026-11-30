idf_component_register(SRCS "extension.c" INCLUDE_DIRS "include" REQUIRES core)
target_compile_options(${COMPONENT_LIB} PRIVATE -Wall -Wextra -Werror -Wshadow -Wdouble-promotion)
