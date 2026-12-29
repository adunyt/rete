.PHONY: build run clean lint
.DEFAULT_GOAL := build

ifeq ($(OS),Windows_NT)
.PHONY: icon

icon:
	windres -F pe-x86-64 -O coff -I assets/icon -i assets/icon/rete.rc -o cmd/rsrc_windows_amd64.syso

build: icon
	go build -o bin/rete.exe ./cmd

clean:
	@if exist bin rmdir /s /q bin
	@if exist cmd\rsrc_windows_amd64.syso del cmd\rsrc_windows_amd64.syso
else
.PHONY: appimage

APP_ID := io.github.nanorele.Rete
ARCH := $(shell uname -m)
APPDIR := build/AppDir
APPIMAGETOOL := build/appimagetool-$(ARCH)

build:
	go build -o bin/rete ./cmd

# app.ID must match the .desktop file name: Wayland compositors look up the icon by it.
appimage: $(APPIMAGETOOL)
	rm -rf $(APPDIR)
	go build -trimpath -ldflags "-s -w -X github.com/nanorele/gio/app.ID=$(APP_ID)" -o $(APPDIR)/usr/bin/rete ./cmd
	install -Dm644 assets/linux/$(APP_ID).desktop $(APPDIR)/usr/share/applications/$(APP_ID).desktop
	ln -s usr/share/applications/$(APP_ID).desktop $(APPDIR)/$(APP_ID).desktop
	install -Dm644 assets/icon/rete.png $(APPDIR)/$(APP_ID).png
	ln -s usr/bin/rete $(APPDIR)/AppRun
	mkdir -p bin
	APPIMAGE_EXTRACT_AND_RUN=1 ARCH=$(ARCH) $(APPIMAGETOOL) --no-appstream $(APPDIR) bin/Rete-$(ARCH).AppImage

$(APPIMAGETOOL):
	mkdir -p build
	curl -fL -o $@ https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-$(ARCH).AppImage
	chmod +x $@

clean:
	rm -rf bin build
	rm -f cmd/rsrc_windows_amd64.syso
endif

run:
	go run ./cmd

lint:
	golangci-lint run ./...
