# Project Rete

### Launch

```
make run
```

### Build

```
make build
```

The binary is placed in `bin/rete` (`bin\rete.exe` on Windows).

`make clean` removes `bin` and the icon `.syso`. `make lint` runs golangci-lint.

### Windows

Requires `mingw32-make` (run it from cmd.exe or PowerShell) and `windres` (MinGW binutils) for the icon.

### Linux

Requires cgo: `gcc`, `pkg-config` and the dev packages for Gio. The pkg-config packages Gio needs:

```
wayland-client wayland-cursor wayland-egl egl x11 x11-xcb xcursor xfixes xkbcommon xkbcommon-x11
```

For Debian/Ubuntu see the `apt-get install` list in the "Install dependencies" step of [.github/workflows/ci.yml](.github/workflows/ci.yml).

### Linux AppImage

```
make appimage
```

Produces `bin/Rete-<arch>.AppImage` with Wayland and X11 support. On the first run it downloads [appimagetool](https://github.com/AppImage/appimagetool) into `build/`, so `curl` is required. The AppImage runs on systems with a glibc not older than the one on the build machine; build on the oldest distribution you want to support.

### Windows release build

```
set GOAMD64=v3 && go build -gcflags="-B" -trimpath -ldflags="-s -w -H=windowsgui" -o bin\rete.exe cmd\main.go
```
