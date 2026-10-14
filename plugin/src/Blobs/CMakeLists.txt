qt_add_qml_module(collective_blobs
    URI Caelestia.Blobs
    VERSION 1.0
    OUTPUT_DIRECTORY "${QT_QML_OUTPUT_DIRECTORY}/Caelestia/Blobs"
    SOURCES
        blobgroup.cpp
        blobshape.cpp
        blobrect.cpp
        blobinvertedrect.cpp
        blobmaterial.cpp
)

# The generated qmltyperegistrations.cpp includes the QML_ELEMENT headers by
# basename. Make that lookup explicit instead of relying on directory side
# effects from CMake/Qt versions.
target_include_directories(collective_blobs PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}")

target_link_libraries(collective_blobs PRIVATE Qt6::Core Qt6::Qml Qt6::Quick)
target_compile_options(collective_blobs PRIVATE
    -Wall -Wextra -Wpedantic
    # Belt-and-suspenders guard for Qt qmltyperegistrar: even if a Qt/CMake
    # combination drops generated header includes, the registration unit still
    # has declarations for every exported caelestia::blobs type.
    -include "${CMAKE_CURRENT_SOURCE_DIR}/qmlregistrationtypes.hpp"
)

qt_add_shaders(collective_blobs "blob_shaders"
    BATCHABLE
    OPTIMIZED
    NOHLSL
    NOMSL
    GLSL "300es,330"
    PREFIX "/"
    FILES
        shaders/blob.frag
        shaders/blob.vert
)

qt_query_qml_module(collective_blobs
    PLUGIN_TARGET module_plugin_target
    QMLDIR module_qmldir
    TYPEINFO module_typeinfo
)

# Keep the backing library and generated QML plugin private to Collective.
# From Caelestia/Blobs/lib*.so, ../lib resolves to Caelestia/lib.
set_property(TARGET "${module_plugin_target}" APPEND PROPERTY
    INSTALL_RPATH "$ORIGIN/../lib"
)

install(TARGETS collective_blobs
    LIBRARY DESTINATION Caelestia/lib
    RUNTIME DESTINATION Caelestia/lib
)
install(TARGETS "${module_plugin_target}"
    LIBRARY DESTINATION Caelestia/Blobs
    RUNTIME DESTINATION Caelestia/Blobs
)
install(FILES "${module_qmldir}" "${module_typeinfo}"
    DESTINATION Caelestia/Blobs
)
