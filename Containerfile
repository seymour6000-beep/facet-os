# Facet OS — a custom Bazzite image with the Facet desktop shell.
#
# BASE_IMAGE picks the GPU driver flavour:
#   ghcr.io/ublue-os/bazzite-nvidia-open:stable  -> Nvidia GTX 16xx and every RTX card (default)
#   ghcr.io/ublue-os/bazzite-nvidia:stable       -> Nvidia GTX 9xx / 10xx (older cards)
#   ghcr.io/ublue-os/bazzite:stable              -> AMD or Intel graphics
ARG BASE_IMAGE=ghcr.io/ublue-os/bazzite-nvidia-open:stable

# Build context stage: these files are only visible during the build,
# they never end up in the final image except where build.sh copies them.
FROM scratch AS ctx
COPY build_files /build_files
COPY system_files /system_files
COPY keys /keys
COPY tests/gear /tests/gear
COPY VERSION /VERSION
COPY CHANGELOG.md /CHANGELOG.md
COPY Containerfile /Containerfile

# 2.0.2: Vertex Prism window frames (a small KDE plugin), compiled against the
# exact KDE version of the base image in a throwaway stage: no compilers or
# -devel packages end up in Vertex OS, only the finished plugin.
FROM ${BASE_IMAGE} AS prism
COPY build_files/vertex-prism /src
RUN --mount=type=cache,dst=/var/cache \
    dnf5 -y install --setopt=install_weak_deps=False cmake gcc-c++ \
        kdecoration-devel kf6-kcoreaddons-devel qt6-qtbase-devel && \
    cmake -S /src -B /tmp/prism -DCMAKE_BUILD_TYPE=Release && \
    cmake --build /tmp/prism -j"$(nproc)" && \
    install -D -m 0755 /tmp/prism/org.vertex.prism.so /out/org.vertex.prism.so

# 3.0: the Vertex Prism frame for Qt apps on Niri (a Qt Wayland decoration plugin).
FROM ${BASE_IMAGE} AS qtdeco
COPY build_files/vertex-qtdeco /src
RUN --mount=type=cache,dst=/var/cache \
    dnf5 -y install --setopt=install_weak_deps=False cmake gcc-c++ \
        qt6-qtbase-devel qt6-qtwayland-devel && \
    dnf5 -y install --setopt=install_weak_deps=False --skip-unavailable qt6-qtbase-private-devel qt6-qtwayland-private-devel && \
    cmake -S /src -B /tmp/qtdeco -DCMAKE_BUILD_TYPE=Release && \
    cmake --build /tmp/qtdeco -j"$(nproc)" && \
    install -D -m 0755 /tmp/qtdeco/vertex.so /out/vertex.so

# Vertex Browser: the small program that starts Qt WebEngine (Chromium) and loads
# the browser's QML. Built the same way, so no compilers end up in Vertex OS.
FROM ${BASE_IMAGE} AS browser
COPY build_files/vertex-browser /src
RUN --mount=type=cache,dst=/var/cache \
    dnf5 -y install --setopt=install_weak_deps=False cmake gcc-c++ \
        qt6-qtbase-devel qt6-qtdeclarative-devel qt6-qtwebengine-devel && \
    cmake -S /src -B /tmp/browser -DCMAKE_BUILD_TYPE=Release && \
    cmake --build /tmp/browser -j"$(nproc)" && \
    install -D -m 0755 /tmp/browser/vertex-browser-host /out/vertex-browser-host

# 3.6.1: Niri with a working "minimise". Niri ignores the minimise request apps
# send from their own title bar buttons (Chrome, Steam, Vertex Browser), and
# those apps then froze. The same Niri version Fedora ships, rebuilt from its
# source tag with build_files/niri-minimize.patch, in a throwaway stage: no
# compilers end up in Vertex OS, only the finished niri program. Alloy 2.4: niri-snap.patch,
# so vertex-snap knows where a window is being dragged.
FROM ${BASE_IMAGE} AS niri
COPY build_files/niri-minimize.patch build_files/niri-snap.patch /src/
# Bazzite blocks Fedora's graphics packages (it ships its own Mesa); this stage
# only compiles, so it lifts that block to get the headers. The finished niri
# uses Bazzite's own libraries.
RUN --mount=type=cache,dst=/var/cache \
    sed -i -E '/^[[:space:]]*(exclude|excludepkgs)[[:space:]]*=/d' /etc/yum.repos.d/*.repo /etc/dnf/dnf.conf 2>/dev/null; \
    (dnf5 versionlock clear || rm -f /etc/dnf/versionlock.toml) >/dev/null 2>&1; \
    dnf5 -y install --allowerasing --setopt=disable_excludes='*' --setopt=install_weak_deps=False niri git cargo rust clang gcc pkgconf-pkg-config \
        libxkbcommon-devel libinput-devel libseat-devel mesa-libgbm-devel libdrm-devel \
        pipewire-devel pango-devel cairo-gobject-devel systemd-devel libdisplay-info-devel \
        wayland-devel dbus-devel && \
    v="$(niri --version | grep -oE '[0-9]+\.[0-9]+(\.[0-9]+)?' | head -1)" && echo "niri $v" && \
    git clone -q --depth 1 --branch "v$v" https://github.com/YaLTeR/niri /tmp/niri && \
    git -C /tmp/niri apply /src/niri-minimize.patch /src/niri-snap.patch && \
    cd /tmp/niri && CARGO_HOME=/var/cache/cargo cargo build --release --locked && \
    install -D -m 0755 /tmp/niri/target/release/niri /out/niri && \
    /out/niri --version

# 6.0: Alloy Core, the engine behind Alloy (Rust). Its own tests run here too.
FROM ${BASE_IMAGE} AS core
COPY build_files/alloy-core /src
RUN --mount=type=cache,dst=/var/cache \
    dnf5 -y install --setopt=install_weak_deps=False cargo rust gcc && \
    cp -r /src /tmp/core && cd /tmp/core && \
    CARGO_HOME=/var/cache/cargo cargo test --release --locked && \
    CARGO_HOME=/var/cache/cargo cargo build --release --locked && \
    install -D -m 0755 target/release/alloy-core /out/alloy-core

# 6.2: OpenLinkHub, which talks to the Corsair mouse and keyboard (Settings > Corsair).
# Built from its source at one exact commit with build_files/vertex-gear/openlinkhub.patch:
# no web page, a private socket instead of the network, and only the devices Vertex has
# settings for. A second copy with pretend devices runs the whole thing before it's used.
FROM ${BASE_IMAGE} AS gear
COPY build_files/vertex-gear /src
COPY tests/gear /t
COPY system_files/usr/libexec/facet/gear.py /src/gear.py
RUN --mount=type=cache,dst=/var/cache \
    sed -i -E '/^[[:space:]]*(exclude|excludepkgs)[[:space:]]*=/d' /etc/yum.repos.d/*.repo /etc/dnf/dnf.conf 2>/dev/null; \
    (dnf5 versionlock clear || rm -f /etc/dnf/versionlock.toml) >/dev/null 2>&1; \
    dnf5 -y install --allowerasing --setopt=disable_excludes='*' --setopt=install_weak_deps=False \
        git golang gcc pkgconf-pkg-config pipewire-devel systemd-devel procps-ng curl python3 && \
    git clone -q https://github.com/jurkovic-nikola/OpenLinkHub /tmp/olh && cd /tmp/olh && \
    git checkout -q 4bf0a064de6a4540d3480e85c2b7d1e39951d601 && git apply /src/openlinkhub.patch && \
    export GOTOOLCHAIN=auto CGO_CFLAGS_ALLOW=-fno-strict-overflow GOFLAGS=-buildvcs=false GOMODCACHE=/var/cache/gomod GOCACHE=/var/cache/gobuild && \
    mkdir -p /out/vertex-gear && go build -trimpath -ldflags "-s -w" -o /out/vertex-gear/OpenLinkHub . && \
    find database/keyboard -type f ! -name 'k70core.json' ! -name 'k70core-fr.json' -delete && \
    cp -r database LICENSE /out/vertex-gear/ && \
    printf '%s\n' "OpenLinkHub by Nikola Jurkovic (GPL-3.0), https://github.com/jurkovic-nikola/OpenLinkHub" "commit 4bf0a064de6a4540d3480e85c2b7d1e39951d601, changed for Vertex OS by build_files/vertex-gear/openlinkhub.patch" > /out/vertex-gear/SOURCE && \
    cp -r /tmp/olh /tmp/test && bash /t/prepare.sh /tmp/test /tmp/test/go.mod && cd /tmp/test && \
    mkdir -p /tmp/home && cp -r /out/vertex-gear/database /tmp/home/ && go build -mod=mod -o /tmp/home/OpenLinkHub . && \
    python3 -B /t/hub_test.py /src/gear.py /tmp/home

# 6.3: touch. "vertextouch" makes a held finger a right-click in Vertex's own programs (its
# test taps, holds and drags for real), and vertex-osk types for the on-screen keyboard.
FROM ${BASE_IMAGE} AS touch
COPY build_files/vertex-touch /src/touch
COPY build_files/vertex-osk /src/osk
RUN --mount=type=cache,dst=/var/cache \
    dnf5 -y install --setopt=install_weak_deps=False cmake gcc-c++ make pkgconf-pkg-config \
        qt6-qtbase-devel qt6-qtdeclarative-devel wayland-devel libxkbcommon-devel && \
    cmake -S /src/touch -B /tmp/touch -DCMAKE_BUILD_TYPE=Release && cmake --build /tmp/touch -j"$(nproc)" && \
    install -D -m 0755 /tmp/touch/vertextouch.so /out/generic/vertextouch.so && \
    mkdir -p -m 700 /tmp/xr && XDG_RUNTIME_DIR=/tmp/xr QT_PLUGIN_PATH=/out QT_QPA_PLATFORM=offscreen timeout 120 /tmp/touch/vertextouch-test && \
    make -C /src/osk OUT=/out/osk

# 3.1: the truck logbook's add-on for the game, for Linux and (under Proton) Windows. The
# stand-in game loads the Linux one and makes five deliveries with it.
FROM ${BASE_IMAGE} AS truck
COPY build_files/alloy-truck /src
COPY tests/fake_truck.py /t/fake_truck.py
RUN --mount=type=cache,dst=/var/cache \
    dnf5 -y install --setopt=install_weak_deps=False gcc gcc-c++ mingw64-gcc-c++ python3 && \
    NEED_DLL=1 bash /src/build.sh /out && \
    mkdir -p /tmp/h && HOME=/tmp/h python3 /t/fake_truck.py /out/alloy-logbook.so && \
    test "$(wc -l < /tmp/h/.local/share/alloy/truck/trips.jsonl)" = 5 && \
    x86_64-w64-mingw32-objdump -p /out/alloy-logbook.dll | grep -q scs_telemetry_init

FROM ${BASE_IMAGE}

ARG IMAGE_REF=ghcr.io/example/alloy-os:stable
ARG SOURCE_URL=https://github.com/example/facet-os
ARG ENABLE_PLYMOUTH=1
ARG FACET_VERSION=0.0.0
# 1.7.1: "true" when this update should install itself and restart the PC (see RESTART_AFTER)
ARG FACET_RESTART=false

LABEL org.facet.restart-after="${FACET_RESTART}"
LABEL org.opencontainers.image.title="Vertex OS" \
      org.opencontainers.image.description="Bazzite with the Vertex glass desktop shell" \
      org.opencontainers.image.source="${SOURCE_URL}" \
      org.opencontainers.image.version="${FACET_VERSION}" \
      containers.bootc=1

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    IMAGE_REF="${IMAGE_REF}" ENABLE_PLYMOUTH="${ENABLE_PLYMOUTH}" \
    bash /ctx/build_files/build.sh

# 2.0.2: the Vertex Prism window frame plugin (built in the "prism" stage above)
COPY --from=prism /out/org.vertex.prism.so /usr/lib64/qt6/plugins/org.kde.kdecoration3/org.vertex.prism.so

# 3.0: Vertex Prism frame for Qt apps on Niri (built in the "qtdeco" stage above)
COPY --from=qtdeco /out/vertex.so /usr/lib64/qt6/plugins/wayland-decoration-client/vertex.so

# Vertex Browser host (built in the "browser" stage above)
COPY --from=browser /out/vertex-browser-host /usr/libexec/vertex-browser-host

# 3.6.1: Niri with minimise (built in the "niri" stage above), in place of the
# packaged one. Same version; it must still start and accept Vertex's settings.
COPY --from=niri /out/niri /usr/bin/niri
RUN niri --version && niri validate -c /usr/share/vertex/niri/config.kdl && niri validate -c /usr/share/vertex/greeter/niri.kdl

# 6.0: Alloy Core (built in the "core" stage above)
COPY --from=core /out/alloy-core /usr/bin/alloy-core
# The buttons on a paired phone keep the old name until the next sign-in rewrites them.
RUN ln -s alloy-core /usr/bin/vertex-core
RUN alloy-core 2>/dev/null; test $? = 2
RUN mkdir -p /tmp/xr && XDG_RUNTIME_DIR=/tmp/xr systemd-analyze verify --user --man=no /usr/lib/systemd/user/alloy-core.service /usr/lib/systemd/user/alloy-core-fallback.service > /tmp/verify.txt 2>&1; \
    cat /tmp/verify.txt; ! grep -E "alloy-core.*(Unknown|Failed|Invalid|not executable|[Bb]ad)" /tmp/verify.txt; r=$?; rm -rf /tmp/xr /tmp/verify.txt; exit $r

# 6.2: what talks to the Corsair mouse and keyboard (built and tried in the "gear" stage above)
COPY --from=gear /out/vertex-gear /usr/lib/vertex-gear
RUN ! ldd /usr/lib/vertex-gear/OpenLinkHub | grep "not found" && udevadm verify /usr/lib/udev/rules.d/70-vertex-corsair.rules && \
    grep -rlE 'KERNEL=="uinput".*uaccess' /usr/lib/udev/rules.d

# 6.3: touch and the on-screen keyboard (built and tried in the "touch" stage above). A
# tablet's own copy of Niri's settings must be right too, not only the usual one.
COPY --from=touch /out/generic/vertextouch.so /usr/lib64/qt6/plugins/generic/vertextouch.so
COPY --from=touch /out/osk/vertex-osk /usr/libexec/vertex-osk

# 3.1: the truck logbook's add-on (built in the "truck" stage above)
COPY --from=truck /out /usr/lib64/alloy-truck
RUN command -v monitor-sensor && ! ldd /usr/libexec/vertex-osk | grep "not found" && mkdir -p /tmp/th && \
    echo '{"touch": true, "tablet": true, "screen": "eDP-1"}' > /tmp/th/vertex-tablet.json && \
    HOME=/tmp/th XDG_RUNTIME_DIR=/tmp/th /usr/libexec/facet/niri-config && grep -q 'map-to-output "eDP-1"' /tmp/th/.config/vertex/niri.kdl && \
    ! grep -q '^    open-floating true' /tmp/th/.config/vertex/niri.kdl && niri validate -c /tmp/th/.config/vertex/niri.kdl && rm -rf /tmp/th

# 1.7.1: this update asks to be installed with a restart (true/false)
RUN printf '%s\n' "${FACET_RESTART}" > /usr/share/facet/restart-after

RUN bootc container lint
