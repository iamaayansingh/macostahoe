cmake_minimum_required(VERSION 3.20)
project(mactahoemenubar LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 REQUIRED COMPONENTS Quick Qml DBus Gui)
find_package(KF6WindowSystem REQUIRED)
find_package(KF6Config REQUIRED)

if(NOT DEFINED OVERRIDES_DIR OR OVERRIDES_DIR STREQUAL "")
    set(OVERRIDES_DIR "$ENV{HOME}/.local/share/mac-tahoe-liquid-kde/qml-overrides")
endif()

qt_add_qml_module(mactahoemenubar
    URI org.kde.mac.tahoe.menubar
    VERSION 1.0
    PLUGIN_TARGET mactahoemenubar
    OUTPUT_DIRECTORY "${OVERRIDES_DIR}/org/kde/mac/tahoe/menubar"
    SOURCES
        menubarcontroller.h
        menubarcontroller.cpp
)
target_link_libraries(mactahoemenubar PRIVATE
    Qt6::Quick
    Qt6::Qml
    Qt6::DBus
    Qt6::Gui
    KF6::WindowSystem
    KF6::ConfigCore
    KF6::ConfigGui
)
set_target_properties(mactahoemenubar PROPERTIES
    PREFIX "lib"
    BUILD_WITH_INSTALL_RPATH TRUE
)

qt_add_qml_module(panelcolorizerplugin
    URI org.kde.plasma.panelcolorizer
    VERSION 1.0
    PLUGIN_TARGET panelcolorizerplugin
    OUTPUT_DIRECTORY "${OVERRIDES_DIR}/org/kde/plasma/panelcolorizer"
    SOURCES
        panelcolorizer.h
        panelcolorizer.cpp
)
target_link_libraries(panelcolorizerplugin PRIVATE
    Qt6::Quick
    Qt6::Qml
    Qt6::Gui
)
set_target_properties(panelcolorizerplugin PROPERTIES
    PREFIX "lib"
    BUILD_WITH_INSTALL_RPATH TRUE
)
