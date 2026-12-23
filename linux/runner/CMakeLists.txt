cmake_minimum_required(VERSION 3.13)
project(runner LANGUAGES CXX)

# Define the application target. To change its name, change BINARY_NAME in the
# top-level CMakeLists.txt, not the value here, or `flutter run` will no longer
# work.
#
# Any new source files that you add to the application should be added here.
add_executable(${BINARY_NAME}
  "main.cc"
  "my_application.cc"
  "island_window.cc"
  "splash.cc"
  "glass.cc"
  "${FLUTTER_MANAGED_DIR}/generated_plugin_registrant.cc"
)

# Apply the standard set of build settings. This can be removed for applications
# that need different build settings.
apply_standard_settings(${BINARY_NAME})

# Add preprocessor definitions for the application ID.
add_definitions(-DAPPLICATION_ID="${APPLICATION_ID}")

# Add dependency libraries. Add any application-specific dependencies here.
# gtk-layer-shell (opcional): la isla de escritorio en Wayland (KDE, Sway, Hyprland…). Tiene que ir
# antes que GTK al enlazar: intercepta llamadas de libwayland. Sin él, la isla solo funciona en X11.
# Para tenerlo: sudo apt install libgtk-layer-shell-dev
pkg_check_modules(LAYER_SHELL IMPORTED_TARGET gtk-layer-shell-0)
if(LAYER_SHELL_FOUND)
  target_compile_definitions(${BINARY_NAME} PRIVATE HAVE_LAYER_SHELL)
  target_link_libraries(${BINARY_NAME} PRIVATE PkgConfig::LAYER_SHELL)
else()
  message(WARNING "gtk-layer-shell no encontrado: la isla de escritorio no se abrirá en Wayland.")
endif()

target_link_libraries(${BINARY_NAME} PRIVATE flutter)
target_link_libraries(${BINARY_NAME} PRIVATE PkgConfig::GTK ${CMAKE_DL_LIBS})

# Opcional: con él, KWin difumina lo que hay detrás de la ventana translúcida. Va después de gtk-layer-shell.
pkg_check_modules(WAYLAND_CLIENT IMPORTED_TARGET wayland-client)
if(WAYLAND_CLIENT_FOUND)
  target_compile_definitions(${BINARY_NAME} PRIVATE HAVE_WAYLAND_CLIENT)
  target_link_libraries(${BINARY_NAME} PRIVATE PkgConfig::WAYLAND_CLIENT)
endif()

target_include_directories(${BINARY_NAME} PRIVATE "${CMAKE_SOURCE_DIR}")
