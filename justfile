export PATH := env("HOME") / ".blood/bin:" + env("PATH")

bundle := "build/Bloodsmith.app"
# "-" is ad hoc signing. macOS then forgets Accessibility access on each rebuild.
identity := env("BLOODSMITH_IDENTITY", "-")

# List the recipes
default:
    @just --list

# Check, lint and test the Blood core
test:
    cd core && blood test && blood check && blood lint

# Build the Blood core as a static library
core:
    mkdir -p build
    cd core && blood build bloodsmith_core --emit staticlib --target macos-arm64 --emit-header ../build/bloodsmith_core.h -o ../build/libbloodsmith_core.a

# Build and sign the app
build: core
    mkdir -p {{ bundle }}/Contents/MacOS {{ bundle }}/Contents/Resources
    cp config.default.toml {{ bundle }}/Contents/Resources/
    cp app/Info.plist {{ bundle }}/Contents/Info.plist
    swiftc -O -swift-version 5 -target arm64-apple-macos15.0 -import-objc-header build/bloodsmith_core.h app/*.swift build/libbloodsmith_core.a -framework AppKit -framework ApplicationServices -framework Carbon -o {{ bundle }}/Contents/MacOS/Bloodsmith
    codesign --force --sign "{{ identity }}" {{ bundle }}

# Check a config file
check-config file="config.default.toml": build
    {{ bundle }}/Contents/MacOS/Bloodsmith --check {{ quote(file) }}

# Print where each hotkey would put a window, without moving anything
plan: build
    {{ bundle }}/Contents/MacOS/Bloodsmith --plan

# Report missing permissions and conflicts. Does not build: a rebuild can drop Accessibility access.
doctor app=bundle:
    #!/usr/bin/env bash
    set -euo pipefail
    out=$(mktemp)
    trap 'rm -f "$out"' EXIT
    # Not `open -W`: it complains when the app exits before it starts waiting.
    open -n -g --stdout "$out" --stderr "$out" {{ quote(app) }} --args --doctor
    for _ in {1..50}; do grep -q '^app: ' "$out" && break; sleep 0.1; done
    cat "$out"
    grep -q '^app: ' "$out" && ! grep -q '^PROBLEM' "$out"

# Build and start the app
run: build
    open {{ bundle }}

# Build, copy to ~/Applications on another Mac over ssh, and start it there
deploy host: build
    ssh {{ host }} 'mkdir -p ~/Applications; pkill -x Bloodsmith; true'
    rsync -a --delete {{ bundle }}/ {{ host }}:Applications/Bloodsmith.app/
    ssh {{ host }} 'open ~/Applications/Bloodsmith.app'

# Remove build output
clean:
    rm -rf build
