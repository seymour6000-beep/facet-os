# Vertex Prism frame for Qt apps on Niri (3.0). Niri draws no title bars, so Qt
# apps draw their own with a "Wayland decoration" plugin; this one draws the same
# frame as the KDE plugin in ../vertex-prism. Built in its own image stage (no
# compilers end up in Vertex OS). Picked with QT_WAYLAND_DECORATION=vertex.
cmake_minimum_required(VERSION 3.16)
project(vertexqtdeco LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_INCLUDE_CURRENT_DIR ON)
find_package(Qt6 REQUIRED COMPONENTS Core Gui WaylandClient)
# Qt 6.9+ ships private modules as their own packages
find_package(Qt6 QUIET COMPONENTS WaylandClientPrivate GuiPrivate)
add_library(vertex MODULE vertexdeco.cpp)
set_target_properties(vertex PROPERTIES PREFIX "")
target_link_libraries(vertex PRIVATE Qt6::Core Qt6::Gui Qt6::WaylandClient Qt6::WaylandClientPrivate Qt6::GuiPrivate)
