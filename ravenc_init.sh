#!/usr/bin/env bash
#
# init_raven_project.sh
# Scaffolds a Raven C project: CMakeLists.txt, src/main.c, ui/main.xml.
#
# Usage:
#   ./init_raven_project.sh [project_name] [--build]
#
# Examples:
#   ./init_raven_project.sh                   # scaffold "my-raven-app"
#   ./init_raven_project.sh notes-editor      # custom name
#   ./init_raven_project.sh notes-editor --build

set -euo pipefail

readonly DEFAULT_NAME="my-raven-app"
readonly SRC_DIR="src"
readonly UI_DIR="ui"
readonly BUILD_DIR="build"
readonly CMAKE_MIN="3.16"

log()  { printf '\033[1;34m[INFO]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[WARN]\033[0m %s\n' "$*"; }
err()  { printf '\033[1;31m[ERR ]\033[0m %s\n' "$*" >&2; }

# ---------- Files ----------

write_cmakelists() {
    local dir="$1" name="$2"
    cat > "$dir/CMakeLists.txt" <<EOF
cmake_minimum_required(VERSION ${CMAKE_MIN})
project(${name} C)

set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)

# Point CMake at an installed Raven package:
#   cmake -B build -DCMAKE_PREFIX_PATH=/path/to/raven/install
#
# Or embed Raven as a subdirectory instead of installing it:
#   add_subdirectory(Raven)
find_package(raven REQUIRED)

add_executable(${name}
    ${SRC_DIR}/main.c
)

target_link_libraries(${name} PRIVATE raven::raven)

# Make the ui/ folder available next to the binary so the XML can be loaded at run time.
add_custom_command(TARGET ${name} POST_BUILD
    COMMAND \${CMAKE_COMMAND} -E copy_directory
            "\${CMAKE_CURRENT_SOURCE_DIR}/${UI_DIR}"
            "\$<TARGET_FILE_DIR:${name}>/${UI_DIR}"
    COMMENT "Copying ui/ next to the executable"
)
EOF
    log "Wrote $dir/CMakeLists.txt"
}

write_main_c() {
    local dir="$1"
    cat > "$dir/$SRC_DIR/main.c" <<'EOF'
/*
 * main.c -- entry point of the Raven application.
 *
 * The interface lives in ui/main.xml. The program loads it, binds the
 * actions it names, and lets the window drive itself. Saving the XML
 * while the program runs reloads the interface (live reload).
 */

#include <Raven.h>
#include <stdio.h>
#include <string.h>

static Rid g_window = R_INVALID_ID;
static int g_clicks = 0;

static void on_quit(Rid sender, void* user_data)
{
    (void)sender;
    (void)user_data;
    Rquit(0);
}

/* Fired by OnClicked="app.clicked" on the button in ui/main.xml. */
static void on_clicked(Rid sender, const char* action, void* user_data)
{
    char text[64];
    Rid status;

    (void)sender;
    (void)action;
    (void)user_data;

    snprintf(text, sizeof(text), "%d click%s", ++g_clicks,
             g_clicks == 1 ? "" : "s");

    status = Rwidget_find(g_window, "status");
    if (status != R_INVALID_ID) {
        Rlabel_set_text(status, text);
    }
}

static void on_error(RError code, RSeverity severity, const char* detail)
{
    fprintf(stderr, "[%s] %s: %s\n",
            Rseverity_to_string(severity),
            Rerror_to_string(code),
            detail);
}

int main(void)
{
    Rerror_set_callback(on_error);

    if (!Rinit(R_BACKEND_VULKAN)) {
        fprintf(stderr, "Rinit failed\n");
        return 1;
    }

    /* Bind the actions the XML refers to before loading it. */
    Raction_bind("app.quit", (RActionCallback)on_quit, NULL);
    Raction_bind("app.clicked", on_clicked, NULL);

    g_window = Rwindow_create_from_xml_file("ui/main.xml");
    if (g_window == R_INVALID_ID) {
        fprintf(stderr, "Could not load ui/main.xml\n");
        Rshutdown();
        return 1;
    }

    while (Rwait_frame(-1.0)) { /* sleep until something happens */ }

    Rshutdown();
    return Rget_exit_code();
}
EOF
    log "Wrote $dir/$SRC_DIR/main.c"
}

write_main_xml() {
    local dir="$1"
    cat > "$dir/$UI_DIR/main.xml" <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<Window Title="Hello, Raven" Width="480" Height="260">
    <VBox Spacing="12" Slot.Padding="24" Slot.HAlign="Center" Slot.VAlign="Center">
        <Label TextSize="22">Hello from Raven</Label>
        <Label Name="status" Text="0 clicks" Slot.HAlign="Center"/>
        <HBox Spacing="8">
            <Button Text="Click me" Style="Primary" OnClicked="app.clicked"/>
            <Button Text="Quit" OnClicked="app.quit"/>
        </HBox>
    </VBox>
</Window>
EOF
    log "Wrote $dir/$UI_DIR/main.xml"
}

write_gitignore() {
    local dir="$1"
    cat > "$dir/.gitignore" <<'EOF'
/build/
/install/
*.spv
CMakeUserPresets.json
EOF
    log "Wrote $dir/.gitignore"
}

write_readme() {
    local dir="$1" name="$2"
    cat > "$dir/README.md" <<EOF
# ${name}

A C application built on [Raven](https://github.com/oscar-soirey/Raven).

## Build

Raven must be installed first (see the manual, section 2 "Building Raven"):

    cmake --install <path-to-raven>/build --prefix /opt/raven

Then:

    cmake -B build -DCMAKE_PREFIX_PATH=/opt/raven
    cmake --build build

## Run

    ./build/${name}

## Layout

- \`src/main.c\`  -- program entry point; binds actions and loads the XML
- \`ui/main.xml\` -- the interface (live-reloaded while the program runs)
- \`CMakeLists.txt\`

Edit \`ui/main.xml\`, save, and the open window changes with no rebuild.
EOF
    log "Wrote $dir/README.md"
}

# ---------- Orchestration ----------

main() {
    local name="$DEFAULT_NAME"
    local do_build=0

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --build) do_build=1; shift ;;
            -*) err "Unknown option: $1"; exit 1 ;;
            *) name="$1"; shift ;;
        esac
    done

    if [[ -d "$name" ]]; then
        warn "Directory '$name' already exists. Reusing it."
    fi

    mkdir -p "$name/$SRC_DIR" "$name/$UI_DIR"

    write_cmakelists "$name" "$name"
    write_main_c     "$name"
    write_main_xml   "$name"
    write_gitignore  "$name"
    write_readme     "$name" "$name"

    if [[ "$do_build" -eq 1 ]]; then
        command -v cmake >/dev/null || { err "cmake not in PATH"; exit 1; }
        log "Configuring and building..."
        cmake -S "$name" -B "$name/$BUILD_DIR"
        cmake --build "$name/$BUILD_DIR"
    else
        log "Run 'cmake -S $name -B $name/$BUILD_DIR && cmake --build $name/$BUILD_DIR' to build."
    fi

    log "Done. Project in '$name/'."
}

main "$@"
