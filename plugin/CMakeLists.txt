cmake_minimum_required(VERSION 3.21)

# Collective's native capability layer. UI domains such as Stage remain QML;
# only reusable rendering/backend capabilities belong in this build.
project(collective-native VERSION 1.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)

find_package(Qt6 6.9 REQUIRED COMPONENTS Core Qml Quick ShaderTools)
find_package(MpvQt 1.2 REQUIRED)
qt_standard_project_setup(REQUIRES 6.9)

# Keep sibling native QML modules in one private output tree consumed directly
# by the Collective Quickshell configuration.
set(QT_QML_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/qml")
add_subdirectory(src/Blobs)
add_subdirectory(src/Media)
