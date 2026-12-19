# Vertex Browser host: a small program that starts Qt WebEngine (Chromium)
# and loads the browser's QML from /usr/share/vertex/browser. Built in its own
# image stage like Vertex Prism, so no compilers end up in Vertex OS.
cmake_minimum_required(VERSION 3.16)
project(vertexbrowser LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_INCLUDE_CURRENT_DIR ON)
find_package(Qt6 REQUIRED COMPONENTS Core Gui Network Qml Quick WebEngineCore WebEngineQuick)
add_executable(vertex-browser-host main.cpp)
target_link_libraries(vertex-browser-host PRIVATE Qt6::Core Qt6::Gui Qt6::Network Qt6::Qml Qt6::Quick
                      Qt6::WebEngineCore Qt6::WebEngineQuick)
