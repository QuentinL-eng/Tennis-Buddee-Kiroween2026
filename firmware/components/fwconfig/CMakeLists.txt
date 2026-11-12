idf_component_register(SRCS "fwconfig.c" INCLUDE_DIRS "include" REQUIRES kvstore core tb_proto)
target_compile_options(${COMPONENT_LIB} PRIVATE -Wall -Wextra -Werror -Wshadow -Wdouble-promotion)
