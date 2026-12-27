cmake_minimum_required(VERSION 3.22)
project(mac-tahoe-quicklook LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 REQUIRED COMPONENTS Core Gui Quick Qml Multimedia DBus)
find_package(KF6WindowSystem REQUIRED)

add_executable(mac-tahoe-quicklook
    src/main.cpp
    src/previewerservice.cpp
    src/previewerservice.h
)

target_link_libraries(mac-tahoe-quicklook PRIVATE
    Qt6::Core
    Qt6::Gui
    Qt6::Quick
    Qt6::Qml
    Qt6::Multimedia
    Qt6::DBus
    KF6::WindowSystem
)

install(TARGETS mac-tahoe-quicklook DESTINATION bin)
