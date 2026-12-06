cmake_minimum_required(VERSION 3.12)
project(AuroraAdblock LANGUAGES CXX)

if(CMAKE_INSTALL_PREFIX_INITIALIZED_TO_DEFAULT)
    set(CMAKE_INSTALL_PREFIX /usr CACHE PATH "Install prefix" FORCE)
endif()

set(APP_ID ru.arpolend.adblock)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)

find_package(Qt5 REQUIRED COMPONENTS Core Gui Network Qml Quick)
find_package(PkgConfig REQUIRED)
pkg_check_modules(AURORA REQUIRED auroraapp)

add_executable(${APP_ID} main.cpp rulesstore.cpp rulesstore.h adblock.qrc)
target_include_directories(${APP_ID} PRIVATE ${AURORA_INCLUDE_DIRS})
target_link_libraries(${APP_ID} PRIVATE Qt5::Quick Qt5::Network ${AURORA_LDFLAGS})

install(TARGETS ${APP_ID} RUNTIME DESTINATION bin)
install(FILES ${APP_ID}.desktop DESTINATION share/applications)
install(FILES ${APP_ID}.svg DESTINATION share/icons/hicolor/scalable/apps)
install(FILES LICENSE README.md DESTINATION share/${APP_ID})
foreach(size 86 108 128 172)
    install(FILES icons/${size}x${size}/apps/${APP_ID}.png
        DESTINATION share/icons/hicolor/${size}x${size}/apps)
endforeach()

add_custom_target(project_files SOURCES
    ${APP_ID}.desktop ${APP_ID}.svg rpm/${APP_ID}.spec
    qml/Main.qml qml/AdblockCover.qml qml/FilterMenu.qml qml/rules.js README.md)

file(WRITE "${CMAKE_BINARY_DIR}/QtCreatorDeployment.txt"
    "${CMAKE_INSTALL_PREFIX}\n${CMAKE_BINARY_DIR}/${APP_ID}:bin\n"
    "${CMAKE_SOURCE_DIR}/${APP_ID}.desktop:share/applications\n"
    "${CMAKE_SOURCE_DIR}/${APP_ID}.svg:share/icons/hicolor/scalable/apps\n")
foreach(size 86 108 128 172)
    file(APPEND "${CMAKE_BINARY_DIR}/QtCreatorDeployment.txt"
        "${CMAKE_SOURCE_DIR}/icons/${size}x${size}/apps/${APP_ID}.png:share/icons/hicolor/${size}x${size}/apps\n")
endforeach()
