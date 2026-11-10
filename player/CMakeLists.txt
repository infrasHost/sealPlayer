cmake_minimum_required(VERSION 3.21)

project(sealPlayerPlayer LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)

# ---------------------------------------------------------------------------
# Dependencies
# ---------------------------------------------------------------------------
# Qt6 — point CMAKE_PREFIX_PATH at your Qt install, e.g.
#   -DCMAKE_PREFIX_PATH="C:/Qt/6.11.3/msvc2022_64"
# Widgets + PrintSupport are not used by our own code; they are runtime
# dependencies of the vendored FluentUI plugin (fluentuiplugin.dll imports
# Qt6Widgets). windeployqt only analyses our exe, not the FluentUI module we
# stage by hand, so it never pulls these — we find them here and copy their
# DLLs explicitly in a POST_BUILD step below.
find_package(Qt6 REQUIRED COMPONENTS Core Gui Quick Qml Network Widgets PrintSupport LinguistTools Test)

qt_standard_project_setup(REQUIRES 6.5)

# OpenSSL — kept bundled and linked on purpose (supported 3.5 LTS).
# The startup payload is a plaintext JSON frame over the inherited stdin pipe,
# so OpenSSL is no longer used to decrypt it; the find_package / link /
# POST_BUILD wiring below is retained so the release carries a supported
# runtime. Qt ships its own; if not found, set OPENSSL_ROOT_DIR.
find_package(OpenSSL REQUIRED)

# QWindowKit — frameless-window support (custom title bar). Vendored + built
# under third_party/qwindowkit/install (see that dir; built with the Quick
# component). Provides QWindowKit::Core and QWindowKit::Quick.
set(QWK_INSTALL "${CMAKE_CURRENT_SOURCE_DIR}/third_party/qwindowkit/install")
list(PREPEND CMAKE_PREFIX_PATH "${QWK_INSTALL}")
find_package(QWindowKit COMPONENTS Quick REQUIRED)

# FluentUI — Fluent-design QML component set. Vendored + built under
# third_party/fluentui/install/FluentUI (a QML module: qmldir + fluentuiplugin
# .dll + Controls/). It is loaded at runtime via the QML import path, not linked
# — we only need to stage its module tree next to the executable.
set(FLUENTUI_MODULE_DIR
    "${CMAKE_CURRENT_SOURCE_DIR}/third_party/fluentui/install/FluentUI")

# libmpv — vendored under third_party/mpv (see third_party/mpv/README.md).
set(MPV_DIR "${CMAKE_CURRENT_SOURCE_DIR}/third_party/mpv")
find_path(MPV_INCLUDE_DIR
    NAMES mpv/client.h
    PATHS "${MPV_DIR}/include"
    NO_DEFAULT_PATH)
find_library(MPV_LIBRARY
    NAMES mpv libmpv mpv.dll.a libmpv.dll.a
    PATHS "${MPV_DIR}/lib" "${MPV_DIR}"
    NO_DEFAULT_PATH)

if(NOT MPV_INCLUDE_DIR OR NOT MPV_LIBRARY)
    message(FATAL_ERROR
        "libmpv not found under ${MPV_DIR}. "
        "See player/third_party/mpv/README.md for how to fetch the shinchiro dev package.")
endif()

# ---------------------------------------------------------------------------
# Target
# ---------------------------------------------------------------------------
# Sources (and the tests' UTF-8 literals) are UTF-8 without a BOM.
if(MSVC)
    add_compile_options(/utf-8)
endif()

qt_add_executable(sealPlayer-player
    src/main.cpp
    src/startup_data.cpp
    src/startup_data.h
    src/mpv_player.cpp
    src/mpv_player.h
    src/child_window_guard.cpp
    src/child_window_guard.h
    src/emby_stream.cpp
    src/emby_stream.h
    src/track_controller.cpp
    src/track_controller.h
    src/playback_session.cpp
    src/playback_session.h
    src/playback_contract.cpp
    src/playback_contract.h
    src/shell_reporter.cpp
    src/shell_reporter.h
    src/playlist_model.cpp
    src/playlist_model.h
    src/emby_api.cpp
    src/emby_api.h
    src/subtitle_style_controller.cpp
    src/subtitle_style_controller.h
    src/skip_controller.cpp
    src/skip_controller.h
    src/online_subtitle_contract.cpp
    src/online_subtitle_contract.h
    src/online_subtitle_manager.cpp
    src/online_subtitle_manager.h
    src/danmaku_contract.cpp
    src/danmaku_contract.h
    src/danmaku_manager.cpp
    src/danmaku_manager.h
    src/render_contract.cpp
    src/render_contract.h
)

# Every qml/*.qml must be listed here. qt_add_qml_module only compiles the
# files in QML_FILES into the qrc; a QML file that exists on disk but is not
# listed is invisible to the runtime engine and fails with "<Type> is not a
# type" when another QML tries to instantiate it. DesignTokens.qml was missed
# this way once, which prevented the player from loading its QML root at all.
set(SEALPLAYER_QML_FILES
        qml/Main.qml
        qml/DesignTokens.qml
        qml/ControlBar.qml
        qml/TopBar.qml
        qml/SettingsPanel.qml
        qml/BusyOverlay.qml
        qml/IconButton.qml
        qml/PlaylistPanel.qml
        qml/SeekBar.qml
        qml/ContextMenu.qml
        qml/ShortcutGuide.qml
        qml/SubtitleStylePanel.qml
        qml/SkipButton.qml
        qml/SkipSettingsPanel.qml
        qml/OnlineSubtitlePanel.qml
        qml/DanmakuOverlay.qml
        qml/DanmakuItem.qml
        qml/DanmakuPanel.qml
        qml/DanmakuSearchPanel.qml
)
file(GLOB _sealplayer_qml_on_disk CONFIGURE_DEPENDS
    "${CMAKE_CURRENT_SOURCE_DIR}/qml/*.qml")
foreach(_src IN LISTS _sealplayer_qml_on_disk)
    file(RELATIVE_PATH _rel "${CMAKE_CURRENT_SOURCE_DIR}" "${_src}")
    list(FIND SEALPLAYER_QML_FILES "${_rel}" _idx)
    if(_idx EQUAL -1)
        message(FATAL_ERROR
            "QML file ${_rel} is not listed in SEALPLAYER_QML_FILES; "
            "it would be missing from the qrc at runtime.")
    endif()
    # Guard against the panel-flash regression: visibility must be an explicit
    # state, never derived from panel.x. The x Behaviour animates from a stale
    # position on startup / resize, so `visible: open || panel.x < ...` painted
    # every closed panel for ~220 ms (the z=47 search panel was on top).
    file(STRINGS "${_src}" _flash_lines
        REGEX "^[ \t]*visible: open .*panel[.]x")
    if(_flash_lines)
        message(FATAL_ERROR
            "QML file ${_rel} derives panel visibility from panel.x; "
            "use `visible: open || closing` with a closeTimer instead.")
    endif()
endforeach()

# --- QML textFormat guard -------------------------------------------------
# Qt 6 defaults Text / FluText to Text.AutoText, which treats external
# strings as HTML (<img> can trigger a remote request). Every first-party
# Text/FluText must opt out with textFormat: Text.PlainText. Fail configure
# if any block is missing it; tool/package.sh enforces the same check so a
# configure without Python here is still covered downstream.
find_package(Python3 COMPONENTS Interpreter QUIET)
if(Python3_Interpreter_FOUND)
    execute_process(
        COMMAND "${Python3_EXECUTABLE}"
            "${CMAKE_CURRENT_SOURCE_DIR}/../tool/check_qml_textformat.py"
            "${CMAKE_CURRENT_SOURCE_DIR}/qml"
        RESULT_VARIABLE _rc)
    if(NOT _rc EQUAL 0)
        message(FATAL_ERROR
            "player/qml has a Text/FluText without textFormat: Text.PlainText; "
            "run tool/check_qml_textformat.py for details.")
    endif()
else()
    message(WARNING
        "Python3 interpreter not found; skipping the QML textFormat guard "
        "(tool/package.sh still enforces it).")
endif()

qt_add_qml_module(sealPlayer-player
    URI SealPlayer
    VERSION 1.0
    QML_FILES ${SEALPLAYER_QML_FILES}
)

qt_add_lrelease(
    TS_FILES
        i18n/sealplayer_en_US.ts
        i18n/sealplayer_zh_CN.ts
    QM_FILES_OUTPUT_VARIABLE SEALPLAYER_QM_FILES)
# Building only the player target must still refresh the .qm files.
add_dependencies(sealPlayer-player sealPlayerPlayer_lrelease)

foreach(_qm ${SEALPLAYER_QM_FILES})
    add_custom_command(TARGET sealPlayer-player POST_BUILD
        COMMAND ${CMAKE_COMMAND} -E make_directory
            "$<TARGET_FILE_DIR:sealPlayer-player>/i18n"
        COMMAND ${CMAKE_COMMAND} -E copy_if_different
            "${_qm}" "$<TARGET_FILE_DIR:sealPlayer-player>/i18n/"
        COMMENT "Staging SealPlayer Qt translations")
endforeach()

target_include_directories(sealPlayer-player PRIVATE
    "${MPV_INCLUDE_DIR}"
    "${CMAKE_CURRENT_SOURCE_DIR}/src")

target_link_libraries(sealPlayer-player PRIVATE
    Qt6::Core
    Qt6::Gui
    Qt6::Quick
    Qt6::Qml
    Qt6::Network
    OpenSSL::Crypto
    QWindowKit::Quick
    # SetWindowSubclass (src/child_window_guard.cpp)
    comctl32
    # CoInitializeEx (src/main.cpp)
    ole32
    "${MPV_LIBRARY}")

# libmpv-2.dll must sit beside the exe at runtime.
file(GLOB MPV_RUNTIME_DLLS "${MPV_DIR}/*.dll" "${MPV_DIR}/bin/*.dll")
foreach(_dll ${MPV_RUNTIME_DLLS})
    add_custom_command(TARGET sealPlayer-player POST_BUILD
        COMMAND ${CMAKE_COMMAND} -E copy_if_different
            "${_dll}" "$<TARGET_FILE_DIR:sealPlayer-player>/")
endforeach()

# Bundled runtime DLLs: Vulkan Loader + SwiftShader + VC++ CRT. libmpv-2.dll
# has a load-time (ordinary) import of vulkan-1.dll and both exes import the
# VC CRT, so these must sit next to the player exe in dist/player/. The shell
# exe in dist/ starts its DLL search in its OWN directory and does NOT fall
# back here, so the three base CRT DLLs are installed separately next to it
# by app/windows/CMakeLists.txt. See tool/runtime/LICENSES.txt.
file(GLOB SEALPLAYER_RUNTIME_DLLS
    "${CMAKE_CURRENT_SOURCE_DIR}/../tool/runtime/*.dll")
foreach(_dll ${SEALPLAYER_RUNTIME_DLLS})
    add_custom_command(TARGET sealPlayer-player POST_BUILD
        COMMAND ${CMAKE_COMMAND} -E copy_if_different
            "${_dll}" "$<TARGET_FILE_DIR:sealPlayer-player>/")
endforeach()

# OpenSSL runtime DLLs (libcrypto/libssl) must sit beside the exe: the
# OpenSSL::Crypto link is retained even though the startup payload is now a
# plaintext stdin frame. OpenSSL_ROOT_DIR/bin holds the DLLs (e.g. Qt's
# C:/Qt/Tools/OpenSSLv3_5/Win_x64/bin/libcrypto-3-x64.dll).
get_filename_component(_openssl_lib_dir "${OPENSSL_CRYPTO_LIBRARY}" DIRECTORY)
file(GLOB OPENSSL_RUNTIME_DLLS
    "${_openssl_lib_dir}/../bin/libcrypto*.dll"
    "${_openssl_lib_dir}/../bin/libssl*.dll")
foreach(_dll ${OPENSSL_RUNTIME_DLLS})
    add_custom_command(TARGET sealPlayer-player POST_BUILD
        COMMAND ${CMAKE_COMMAND} -E copy_if_different
            "${_dll}" "$<TARGET_FILE_DIR:sealPlayer-player>/")
endforeach()

# QWindowKit runtime DLLs (QWKCore, QWKQuick) must sit beside the exe.
file(GLOB QWK_RUNTIME_DLLS "${QWK_INSTALL}/bin/*.dll")
foreach(_dll ${QWK_RUNTIME_DLLS})
    add_custom_command(TARGET sealPlayer-player POST_BUILD
        COMMAND ${CMAKE_COMMAND} -E copy_if_different
            "${_dll}" "$<TARGET_FILE_DIR:sealPlayer-player>/")
endforeach()

# FluentUI QML module: stage the whole module tree under <exe>/qml/FluentUI so
# the QML engine finds it via the default import path (applicationDirPath/qml).
# The module ships fluentuiplugin.dll + qmldir + Controls/Font/Image/JS/i18n.
add_custom_command(TARGET sealPlayer-player POST_BUILD
    COMMAND ${CMAKE_COMMAND} -E copy_directory
        "${FLUENTUI_MODULE_DIR}"
        "$<TARGET_FILE_DIR:sealPlayer-player>/qml/FluentUI"
    COMMENT "Staging FluentUI QML module next to the player executable")

# FluentUI imports the unversioned `QtQuick.Controls` module. windeployqt only
# sees our first-party QML at scan time (the vendored FluentUI tree is staged
# afterwards), so it deploys the Basic style submodule but can miss the root
# plugin and qmldir. Stage those three root files explicitly.
get_filename_component(QT6_PREFIX_FROM_CMAKE "${Qt6_DIR}/../../.." ABSOLUTE)
set(QT_QUICK_CONTROLS_ROOT
    "${QT6_PREFIX_FROM_CMAKE}/qml/QtQuick/Controls")
foreach(_controls_file qmldir plugins.qmltypes qtquickcontrols2plugin.dll)
    add_custom_command(TARGET sealPlayer-player POST_BUILD
        COMMAND ${CMAKE_COMMAND} -E make_directory
            "$<TARGET_FILE_DIR:sealPlayer-player>/qml/QtQuick/Controls"
        COMMAND ${CMAKE_COMMAND} -E copy_if_different
            "${QT_QUICK_CONTROLS_ROOT}/${_controls_file}"
            "$<TARGET_FILE_DIR:sealPlayer-player>/qml/QtQuick/Controls/"
        COMMENT "Staging QtQuick.Controls root plugin for FluentUI")
endforeach()

# FluentUI plugin runtime deps (Widgets, PrintSupport) that windeployqt cannot
# discover — copy the imported targets' DLLs next to the exe.
foreach(_qtdll Qt6::Widgets Qt6::PrintSupport)
    add_custom_command(TARGET sealPlayer-player POST_BUILD
        COMMAND ${CMAKE_COMMAND} -E copy_if_different
            "$<TARGET_FILE:${_qtdll}>" "$<TARGET_FILE_DIR:sealPlayer-player>/")
endforeach()

# ---------------------------------------------------------------------------
# Native contract tests
# ---------------------------------------------------------------------------
include(CTest)
if(BUILD_TESTING)
    qt_add_executable(sealPlayer-player-tests
        tests/playback_contract_test.cpp
        src/startup_data.cpp
        src/startup_data.h
        src/emby_stream.cpp
        src/emby_stream.h
        src/playback_contract.cpp
        src/playback_contract.h
        src/shell_reporter.cpp
        src/shell_reporter.h
        src/playlist_model.cpp
        src/playlist_model.h
        src/online_subtitle_contract.cpp
        src/online_subtitle_contract.h
        src/danmaku_contract.cpp
        src/danmaku_contract.h
        src/render_contract.cpp
        src/render_contract.h
    )
    target_include_directories(sealPlayer-player-tests PRIVATE
        "${CMAKE_CURRENT_SOURCE_DIR}/src")
    target_link_libraries(sealPlayer-player-tests PRIVATE
        Qt6::Core
        Qt6::Test
        OpenSSL::Crypto)

    foreach(_qtdll Qt6::Core Qt6::Test)
        add_custom_command(TARGET sealPlayer-player-tests POST_BUILD
            COMMAND ${CMAKE_COMMAND} -E copy_if_different
                "$<TARGET_FILE:${_qtdll}>"
                "$<TARGET_FILE_DIR:sealPlayer-player-tests>/")
    endforeach()
    foreach(_dll ${OPENSSL_RUNTIME_DLLS})
        add_custom_command(TARGET sealPlayer-player-tests POST_BUILD
            COMMAND ${CMAKE_COMMAND} -E copy_if_different
                "${_dll}" "$<TARGET_FILE_DIR:sealPlayer-player-tests>/")
    endforeach()
    # Golden lines recorded from the retired Lua reporter before the C++ writer
    # replaced it (tool/record_lua_baseline.py). Staged next to the test exe
    # because the CTest WORKING_DIRECTORY is that directory.
    add_custom_command(TARGET sealPlayer-player-tests POST_BUILD
        COMMAND ${CMAKE_COMMAND} -E copy_if_different
            "${CMAKE_CURRENT_SOURCE_DIR}/../app/tool/parity/unit_baseline.json"
            "$<TARGET_FILE_DIR:sealPlayer-player-tests>/unit_baseline.json"
        COMMENT "Staging Lua stdout golden baseline for contract tests")

    add_test(NAME sealPlayer-player-contract
        COMMAND $<TARGET_FILE:sealPlayer-player-tests>)
    set_tests_properties(sealPlayer-player-contract PROPERTIES
        WORKING_DIRECTORY "$<TARGET_FILE_DIR:sealPlayer-player-tests>")

    # The user mpv.conf (reference: 自定义 mpv.conf) is injected into a real
    # mpv core, so this suite links libmpv and drives the core directly.
    qt_add_executable(sealPlayer-player-mpv-tests
        tests/mpv_config_include_test.cpp
    )
    target_include_directories(sealPlayer-player-mpv-tests PRIVATE
        "${MPV_INCLUDE_DIR}"
        "${CMAKE_CURRENT_SOURCE_DIR}/src")
    target_link_libraries(sealPlayer-player-mpv-tests PRIVATE
        Qt6::Core
        Qt6::Test
        "${MPV_LIBRARY}")
    foreach(_dll ${MPV_RUNTIME_DLLS})
        add_custom_command(TARGET sealPlayer-player-mpv-tests POST_BUILD
            COMMAND ${CMAKE_COMMAND} -E copy_if_different
                "${_dll}" "$<TARGET_FILE_DIR:sealPlayer-player-mpv-tests>/")
    endforeach()

    add_test(NAME sealPlayer-player-mpv-config
        COMMAND $<TARGET_FILE:sealPlayer-player-mpv-tests>)
    set_tests_properties(sealPlayer-player-mpv-config PROPERTIES
        WORKING_DIRECTORY "$<TARGET_FILE_DIR:sealPlayer-player-mpv-tests>")
endif()
