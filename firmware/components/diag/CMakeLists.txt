# Parser + dispatcher (host-tested). The serial reader task joins in firmware task 20's bench part.
idf_component_register(SRCS "diag.c" INCLUDE_DIRS "include")
target_compile_options(${COMPONENT_LIB} PRIVATE -Wall -Wextra -Werror -Wshadow -Wdouble-promotion)
