cmake_minimum_required(VERSION 3.14)
project(AccountsUiPlugin LANGUAGES CXX)

if(DEFINED ENV{LOGOS_MODULE_BUILDER_ROOT})
    include($ENV{LOGOS_MODULE_BUILDER_ROOT}/cmake/LogosModule.cmake)
else()
    message(FATAL_ERROR "LogosModule.cmake not found. Set LOGOS_MODULE_BUILDER_ROOT.")
endif()

# SOURCES must be listed explicitly -- the macro does not glob.
file(READ "${CMAKE_CURRENT_SOURCE_DIR}/metadata.json" METADATA_JSON)
string(JSON MODULE_NAME GET ${METADATA_JSON} name)

logos_module(
    NAME ${MODULE_NAME}
    REP_FILE src/AccountsBackend.rep
    SOURCES
        src/AccountsBackend.h
        src/AccountsBackend.cpp
    # The account write path, linked in. A static archive, deliberately: the
    # builder copies every shared library an external library ships into the
    # plugin's lib/, where ui-host then tries to load each one as a Qt plugin.
    EXTERNAL_LIBS
        logos_account_core
    INCLUDE_DIRS
        src
)

# Windows imports Rust's std leaves to the final link of a staticlib (same
# list LogosModule.cmake uses for codegen.rust modules).
if(WIN32)
    target_link_libraries(${MODULE_NAME}_module_plugin PRIVATE
        ws2_32 bcrypt ntdll userenv synchronization advapi32)
endif()
