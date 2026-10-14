qt_add_qml_module(collective_media
    URI Collective.Media
    VERSION 1.0
    OUTPUT_DIRECTORY "${QT_QML_OUTPUT_DIRECTORY}/Collective/Media"
    SOURCES
        mpvvideoitem.cpp
        mpvvideoitem.hpp
)

target_include_directories(collective_media PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}")

target_link_libraries(collective_media PRIVATE
    Qt6::Core
    Qt6::Qml
    Qt6::Quick
    MpvQt::MpvQt
)

target_compile_options(collective_media PRIVATE
    -Wall -Wextra -Wpedantic
)

qt_query_qml_module(collective_media
    PLUGIN_TARGET module_plugin_target
    QMLDIR module_qmldir
    TYPEINFO module_typeinfo
)

# From Collective/Media/lib*.so, ../lib resolves to Collective/lib.
set_property(TARGET "${module_plugin_target}" APPEND PROPERTY
    INSTALL_RPATH "$ORIGIN/../lib"
)

install(TARGETS collective_media
    LIBRARY DESTINATION Collective/lib
    RUNTIME DESTINATION Collective/lib
)
install(TARGETS "${module_plugin_target}"
    LIBRARY DESTINATION Collective/Media
    RUNTIME DESTINATION Collective/Media
)
install(FILES "${module_qmldir}" "${module_typeinfo}"
    DESTINATION Collective/Media
)
