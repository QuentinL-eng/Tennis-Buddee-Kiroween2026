idf_component_register(SRCS "commands.c" INCLUDE_DIRS "include"
                       REQUIRES link fwconfig crashlog shots kvstore tb_proto)
target_compile_options(${COMPONENT_LIB} PRIVATE -Wall -Wextra -Werror -Wshadow -Wdouble-promotion -Wstrict-prototypes)
