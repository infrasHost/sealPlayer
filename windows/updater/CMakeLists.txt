cmake_minimum_required(VERSION 3.14)
project(SealPlayerUpdater LANGUAGES CXX RC)

add_executable(SealPlayerUpdater WIN32 updater.cpp updater.rc)
target_compile_features(SealPlayerUpdater PRIVATE cxx_std_17)
target_compile_definitions(SealPlayerUpdater PRIVATE UNICODE _UNICODE NOMINMAX WIN32_LEAN_AND_MEAN _WIN32_WINNT=0x0A00)
target_include_directories(SealPlayerUpdater PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}/../../tool")
target_link_libraries(SealPlayerUpdater PRIVATE KtmW32 Version Shell32 Ole32)
# Flutter's CMake project enables CXX before CMP0091. Replace its global /MD
# flags locally too, so both the standalone and bundled builds use /MT.
foreach(config DEBUG PROFILE RELEASE RELWITHDEBINFO MINSIZEREL)
  string(REPLACE "/MD" "/MT" CMAKE_CXX_FLAGS_${config} "${CMAKE_CXX_FLAGS_${config}}")
endforeach()
set_property(TARGET SealPlayerUpdater PROPERTY MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")
target_compile_options(SealPlayerUpdater PRIVATE /W4 /WX /EHsc /utf-8)
target_link_options(SealPlayerUpdater PRIVATE /ENTRY:wmainCRTStartup)
