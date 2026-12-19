# Vertex Prism (2.0.2): the Vertex 2 window frame for KDE apps (Files, Konsole,
# Settings...). A KDecoration3 plugin, built in its own image stage so no
# compilers end up in Vertex OS. Installed as org.kde.kdecoration3/org.vertex.prism.so.
cmake_minimum_required(VERSION 3.16)
project(vertexprism LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_INCLUDE_CURRENT_DIR ON)
find_package(Qt6 REQUIRED COMPONENTS Core Gui)
find_package(KF6CoreAddons REQUIRED)
find_package(KDecoration3 REQUIRED)
add_library(org.vertex.prism MODULE vertexprism.cpp)
set_target_properties(org.vertex.prism PROPERTIES PREFIX "")
target_link_libraries(org.vertex.prism PRIVATE Qt6::Core Qt6::Gui KF6::CoreAddons KDecoration3::KDecoration)
