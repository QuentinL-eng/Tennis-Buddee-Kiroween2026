# ESP-IDF component that compiles the generated protocol C bindings in place (principle 2: never hand-written).
set(PROTO_DIR "${CMAKE_CURRENT_LIST_DIR}/../../../protocol/generated/c")
idf_component_register(SRCS "${PROTO_DIR}/src/tb_proto.c" INCLUDE_DIRS "${PROTO_DIR}/include")
target_compile_options(${COMPONENT_LIB} PRIVATE -Wall -Wextra -Werror -Wdouble-promotion)
