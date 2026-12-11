cmake_minimum_required(VERSION 3.5.0)
project(stockfish_napi LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 11)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

set(NATIVERENDER_ROOT_PATH ${CMAKE_CURRENT_SOURCE_DIR})
set(STOCKFISH_DIR ${CMAKE_CURRENT_SOURCE_DIR}/stockfish)

include_directories(
    ${NATIVERENDER_ROOT_PATH}
    ${STOCKFISH_DIR}
    ${STOCKFISH_DIR}/syzygy
)

# Stockfish 11 核心源码（排除独立可执行入口 main.cpp）
set(STOCKFISH_SOURCES
    ${STOCKFISH_DIR}/benchmark.cpp
    ${STOCKFISH_DIR}/bitbase.cpp
    ${STOCKFISH_DIR}/bitboard.cpp
    ${STOCKFISH_DIR}/endgame.cpp
    ${STOCKFISH_DIR}/evaluate.cpp
    ${STOCKFISH_DIR}/material.cpp
    ${STOCKFISH_DIR}/misc.cpp
    ${STOCKFISH_DIR}/movegen.cpp
    ${STOCKFISH_DIR}/movepick.cpp
    ${STOCKFISH_DIR}/pawns.cpp
    ${STOCKFISH_DIR}/position.cpp
    ${STOCKFISH_DIR}/psqt.cpp
    ${STOCKFISH_DIR}/search.cpp
    ${STOCKFISH_DIR}/thread.cpp
    ${STOCKFISH_DIR}/timeman.cpp
    ${STOCKFISH_DIR}/tt.cpp
    ${STOCKFISH_DIR}/uci.cpp
    ${STOCKFISH_DIR}/ucioption.cpp
    ${STOCKFISH_DIR}/syzygy/tbprobe.cpp
)

add_library(stockfish_napi SHARED
    ${CMAKE_CURRENT_SOURCE_DIR}/stockfish_napi.cpp
    ${STOCKFISH_SOURCES}
)

target_compile_definitions(stockfish_napi PRIVATE
    NDEBUG
    IS_64BIT
    NO_PREFETCH
)

target_compile_options(stockfish_napi PRIVATE
    -O3
    -fno-exceptions
    -Wno-deprecated-declarations
    -Wno-unused-parameter
    -Wno-sign-compare
)

target_link_libraries(stockfish_napi PUBLIC
    libace_napi.z.so
    libhilog_ndk.z.so
)
