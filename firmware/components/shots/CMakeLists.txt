idf_component_register(SRCS "shots.c" INCLUDE_DIRS "include" REQUIRES pipeline link core tb_proto)
target_compile_options(${COMPONENT_LIB} PRIVATE -Wall -Wextra -Werror -Wshadow -Wdouble-promotion -Wstrict-prototypes)
