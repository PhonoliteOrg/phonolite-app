cmake_minimum_required(VERSION 3.14)
project(phonolite_vibe_library LANGUAGES C)

get_filename_component(RUST_ROOT "${CMAKE_CURRENT_LIST_DIR}/../native/vibe_player" REALPATH)

if(CMAKE_BUILD_TYPE STREQUAL "Debug")
  set(CARGO_PROFILE "debug")
  set(CARGO_RELEASE_FLAG "")
else()
  set(CARGO_PROFILE "release")
  set(CARGO_RELEASE_FLAG "--release")
endif()

set(CARGO_TARGET_DIR "${CMAKE_CURRENT_BINARY_DIR}/cargo")
set(OUTPUT_SO "${CMAKE_CURRENT_BINARY_DIR}/libphonolite_vibe.so")
file(GLOB_RECURSE RUST_SOURCES CONFIGURE_DEPENDS "${RUST_ROOT}/src/*.rs")

add_custom_command(
  OUTPUT "${OUTPUT_SO}"
  COMMAND cargo build --locked ${CARGO_RELEASE_FLAG} --target-dir "${CARGO_TARGET_DIR}"
  WORKING_DIRECTORY "${RUST_ROOT}"
  COMMAND ${CMAKE_COMMAND} -E copy
    "${CARGO_TARGET_DIR}/${CARGO_PROFILE}/libphonolite_vibe.so"
    "${OUTPUT_SO}"
  COMMENT "Building phonolite_vibe (Rust)"
  DEPENDS ${RUST_SOURCES} "${RUST_ROOT}/Cargo.toml" "${RUST_ROOT}/Cargo.lock"
)

add_custom_target(phonolite_vibe_build ALL DEPENDS "${OUTPUT_SO}")

add_library(phonolite_vibe SHARED IMPORTED GLOBAL)
set_target_properties(phonolite_vibe PROPERTIES IMPORTED_LOCATION "${OUTPUT_SO}")
add_dependencies(phonolite_vibe phonolite_vibe_build)

set(phonolite_vibe_bundled_libraries
  "${OUTPUT_SO}"
  PARENT_SCOPE
)
