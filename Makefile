PREFIX ?= /usr/local
DATADIR = $(DESTDIR)$(PREFIX)/share/swift-audio
BINDIR = $(DESTDIR)$(PREFIX)/bin
JOBS ?= 4

.PHONY: build test install
build:
	swift build -c release --force-resolved-versions -j $(JOBS)

test:
	SWIFT_AUDIO_RESOURCE_DIR="$(CURDIR)" swift test -c release --force-resolved-versions -j $(JOBS)

install: build
	install -d "$(BINDIR)" "$(DATADIR)"
	install -m755 .build/release/swift-audio .build/release/swift-audio-gui "$(BINDIR)"
	cp -R data presets headset-presets kick-fix "$(DATADIR)"
	install -m644 *.txt "$(DATADIR)"
	install -d "$(DESTDIR)$(PREFIX)/share/applications"
	sed 's|^Exec=swift-audio-gui$$|Exec="$(PREFIX)/bin/swift-audio-gui"|' packaging/io.github.novesce.SwiftAudio.desktop > "$(DESTDIR)$(PREFIX)/share/applications/io.github.novesce.SwiftAudio.desktop"
	install -Dm644 -t "$(DESTDIR)$(PREFIX)/share/licenses/swift-audio" LICENSE THIRD_PARTY.md
	install -Dm644 -t "$(DESTDIR)$(PREFIX)/share/licenses/swift-audio/LICENSES" LICENSES/*
	install -Dm644 -t "$(DESTDIR)$(PREFIX)/share/doc/swift-audio" README.md
