idf_component_register(SRCS "backlog.c" INCLUDE_DIRS "include" REQUIRES storage core)
target_compile_options(${COMPONENT_LIB} PRIVATE -Wall -Wextra -Werror -Wshadow -Wdouble-promotion)
