export PATH := env("HOME") / ".blood/bin:" + env("PATH")

bundle := "build/Bloodsmith.app"
certificate := "Bloodsmith Local Signing"
# Uses the certificate from `just certificate` when this Mac has it. Otherwise "-",
# ad hoc signing, and macOS forgets Accessibility access on each rebuild.
identity := env("BLOODSMITH_IDENTITY", `security find-certificate -c "Bloodsmith Local Signing" >/dev/null 2>&1 && echo "Bloodsmith Local Signing" || echo "-"`)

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
    cp config.default.toml app/AppIcon.icns {{ bundle }}/Contents/Resources/
    cp app/Info.plist {{ bundle }}/Contents/Info.plist
    swiftc -O -swift-version 5 -target arm64-apple-macos15.0 -import-objc-header build/bloodsmith_core.h app/*.swift build/libbloodsmith_core.a -framework AppKit -framework ApplicationServices -framework Carbon -o {{ bundle }}/Contents/MacOS/Bloodsmith
    # Local symbols are a third of the size. The full copy is for reading crash reports, with atos.
    cp {{ bundle }}/Contents/MacOS/Bloodsmith build/Bloodsmith.unstripped
    strip -x {{ bundle }}/Contents/MacOS/Bloodsmith
    codesign --force --sign "{{ identity }}" {{ bundle }}

# Redraw app/AppIcon.icns from tools/icon.swift
icon:
    rm -rf build/AppIcon.iconset
    mkdir -p build/AppIcon.iconset
    swift tools/icon.swift build/AppIcon.iconset
    iconutil -c icns build/AppIcon.iconset -o app/AppIcon.icns

# Check a config file
check-config file="config.default.toml": build
    {{ bundle }}/Contents/MacOS/Bloodsmith --check {{ quote(file) }}

# Print where each hotkey would put a window, without moving anything
plan: build
    {{ bundle }}/Contents/MacOS/Bloodsmith --plan

# Print where the windows are now, as a layout for the config. The terminal needs Accessibility access.
layout: build
    @{{ bundle }}/Contents/MacOS/Bloodsmith --layout

# Move a test window through every shortcut in the default config, and tools/selftest.toml, and check where it lands.
# The terminal needs Accessibility access.
selftest: build
    #!/usr/bin/env bash
    set -euo pipefail
    swiftc -swift-version 5 tools/testwindow.swift -o build/testwindow
    window=
    trap 'kill "$window" 2>/dev/null || true' EXIT
    # The extra shortcuts belong in [hotkeys], so put them right below its heading.
    sed '/^\[hotkeys\]/r tools/selftest.toml' config.default.toml > build/selftest.toml
    cat tools/selftest-layouts.toml >> build/selftest.toml
    # An ordinary window, one that refuses to be smaller than 800x600, and one that is always 900x400.
    for size in "" "800 600" "900 400 fixed"; do
        build/testwindow $size &
        window=$!
        BLOODSMITH_CONFIG=build/selftest.toml {{ bundle }}/Contents/MacOS/Bloodsmith --selftest "$window"
        kill "$window"
    done

# Move the focus between three test windows. Takes the keyboard for a few seconds.
selftest-focus: build
    #!/usr/bin/env bash
    set -euo pipefail
    swiftc -swift-version 5 tools/testwindow.swift -o build/testwindow
    windows=()
    trap 'kill "${windows[@]}" 2>/dev/null || true' EXIT
    for _ in 1 2 3; do build/testwindow & windows+=($!); done
    {{ bundle }}/Contents/MacOS/Bloodsmith --selftest-focus "${windows[@]}"

# Create a self-signed certificate in the login keychain, so rebuilds keep Accessibility access
certificate:
    #!/usr/bin/env bash
    set -euo pipefail
    keychain="$HOME/Library/Keychains/login.keychain-db"
    # Without this, codesign can fail with errSecInternalComponent. Only this key is changed.
    allow_codesign() {
        echo "Enter this Mac's login password, so codesign can use the key."
        security set-key-partition-list -S apple-tool:,apple: -s -l {{ quote(certificate) }} "$keychain" >/dev/null
    }
    if security find-certificate -c {{ quote(certificate) }} >/dev/null 2>&1; then
        echo "This Mac already has the certificate {{ certificate }}."
        allow_codesign
        exit 0
    fi
    umask 077
    dir=$(mktemp -d)
    trap 'rm -rf "$dir"' EXIT
    printf '%s\n' '[req]' 'distinguished_name = dn' 'x509_extensions = ext' 'prompt = no' \
        '[dn]' 'CN = {{ certificate }}' \
        '[ext]' 'basicConstraints = critical,CA:false' 'keyUsage = critical,digitalSignature' \
        'extendedKeyUsage = critical,codeSigning' > "$dir/cert.conf"
    /usr/bin/openssl rand -hex 24 > "$dir/pass"
    /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$dir/cert.conf" \
        -keyout "$dir/key.pem" -out "$dir/cert.pem" 2>/dev/null
    /usr/bin/openssl pkcs12 -export -inkey "$dir/key.pem" -in "$dir/cert.pem" \
        -name {{ quote(certificate) }} -out "$dir/cert.p12" -passout "file:$dir/pass"
    # Only codesign may use the key without asking.
    security import "$dir/cert.p12" -k "$keychain" \
        -P "$(cat "$dir/pass")" -T /usr/bin/codesign
    allow_codesign
    echo "Created {{ certificate }}. Run: just run"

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

# Quit any running copy
quit:
    #!/usr/bin/env bash
    pkill -x Bloodsmith || exit 0
    for _ in {1..40}; do pgrep -x Bloodsmith >/dev/null || exit 0; sleep 0.1; done
    echo "Bloodsmith did not quit"; exit 1

# Build and start the app from build/, in place of any running copy
run: build quit
    open {{ bundle }}

# Build, copy to ~/Applications, and start it there
install: build quit
    mkdir -p ~/Applications
    rsync -a --delete {{ bundle }}/ ~/Applications/Bloodsmith.app/
    open ~/Applications/Bloodsmith.app

# Build, copy to ~/Applications on another Mac over ssh, and start it there
deploy host: build
    ssh {{ host }} 'mkdir -p ~/Applications; pkill -x Bloodsmith; true'
    rsync -a --delete {{ bundle }}/ {{ host }}:Applications/Bloodsmith.app/
    ssh {{ host }} 'open ~/Applications/Bloodsmith.app'

# Move to the next version, YYYY.MM.N, with a commit and a tag. Does not push.
bump *args:
    uvx bumpver update {{ args }}

# Show what `just bump` would change
bump-dry *args:
    @just bump --dry {{ args }}

# Remove build output
clean:
    rm -rf build
