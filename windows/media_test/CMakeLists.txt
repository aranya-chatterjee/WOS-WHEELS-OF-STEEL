# Checks SystemMedia against a stand-in music player, without Flutter.
cmake_minimum_required(VERSION 3.14)
project(media_test LANGUAGES CXX)
add_definitions(-DUNICODE -D_UNICODE -DNOMINMAX)
add_executable(media_test "media_test.cpp" "../runner/system_media.cpp" "../runner/system_beat.cpp")
target_compile_features(media_test PRIVATE cxx_std_20)
target_compile_options(media_test PRIVATE /W4 /WX /EHsc /utf-8)
target_include_directories(media_test PRIVATE "../runner")
target_link_libraries(media_test PRIVATE "windowsapp.lib" "user32.lib" "shell32.lib" "shlwapi.lib" "ole32.lib")
