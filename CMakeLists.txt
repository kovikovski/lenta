cmake_minimum_required(VERSION 3.22)
project(Lenta VERSION 1.0.0 LANGUAGES C CXX)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
  set(CMAKE_BUILD_TYPE Release)
endif()
if(MSVC)
  add_compile_options(/utf-8)
endif()

find_package(Qt6 6.8 REQUIRED COMPONENTS Quick QuickControls2 Multimedia Network ShaderTools Concurrent)
qt_standard_project_setup(REQUIRES 6.8)

include(FetchContent)
set(BUILD_SHARED_LIBS OFF)
set(BUILD_TESTING OFF)
set(BUILD_BINDINGS OFF)
set(WITH_ZLIB OFF)
FetchContent_Declare(taglib GIT_REPOSITORY https://github.com/taglib/taglib.git GIT_TAG v2.3.2 GIT_SHALLOW TRUE EXCLUDE_FROM_ALL)
FetchContent_MakeAvailable(taglib)

qt_add_executable(Lenta
  src/main.cpp src/sys.h src/sys.cpp src/library.h src/library.cpp src/lyrics.h src/lyrics.cpp
  src/spectrum.h src/spectrum.cpp src/mic.h src/mic.cpp src/pad.h src/pad.cpp)
if(WIN32)
  target_sources(Lenta PRIVATE installer/lenta.rc)
  target_link_libraries(Lenta PRIVATE user32 ole32)
  target_compile_definitions(Lenta PRIVATE NOMINMAX WIN32_LEAN_AND_MEAN)
endif()
set_target_properties(Lenta PROPERTIES WIN32_EXECUTABLE ON RUNTIME_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/bin)
target_compile_definitions(Lenta PRIVATE LENTA_VERSION="${PROJECT_VERSION}" TAGLIB_STATIC)
target_include_directories(Lenta PRIVATE src ${taglib_SOURCE_DIR}/taglib ${taglib_SOURCE_DIR}/taglib/toolkit ${taglib_BINARY_DIR})
target_link_libraries(Lenta PRIVATE Qt6::Quick Qt6::Multimedia Qt6::Network Qt6::Concurrent tag)

qt_add_qml_module(Lenta URI Lenta VERSION 1.0
  QML_FILES qml/Main.qml qml/Feed.qml qml/Lyrics.qml qml/Cover.qml qml/Icon.qml qml/Visualizer.qml
            qml/PadPage.qml qml/Soundboard.qml qml/Shot.qml
  RESOURCES fonts/LentaSans-Regular.ttf fonts/LentaSans-Bold.ttf fonts/LentaSans-Black.ttf
            fonts/NotoSerifDisplay-Italic.ttf fonts/NotoSerifDisplay-BoldItalic.ttf installer/lenta.png)
qt_add_shaders(Lenta "shaders" PREFIX "/" GLSL "300es,330" HLSL 50 MSL 12 FILES shaders/light.frag shaders/bars.frag)
