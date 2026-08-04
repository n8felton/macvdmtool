CXXFLAGS := -std=c++14
LDFLAGS := -framework CoreFoundation -framework IOKit

OBJS := main.o

PREFIX ?= /usr/local
DESTDIR ?=

INSTALL := /usr/bin/install

VERSION ?= 1.0
PKG_ID ?= org.asahilinux.macvdmtool
PKG := macvdmtool-$(VERSION).pkg
PKGROOT := build/pkgroot
# Set to a "Developer ID Installer" identity to sign the package.
PKG_SIGN ?=

all: macvdmtool

macvdmtool: $(OBJS)
	$(CXX) -o $@ $(OBJS) $(LDFLAGS)

.PHONY: install
install: macvdmtool
	$(INSTALL) -d "$(DESTDIR)$(PREFIX)/bin"
	$(INSTALL) -m 755 "$(<)" "$(DESTDIR)$(PREFIX)/bin"

.PHONY: pkg
pkg: $(PKG)

$(PKG): macvdmtool
	rm -rf "$(PKGROOT)"
	$(MAKE) install DESTDIR="$(PKGROOT)" PREFIX=/usr/local
	pkgbuild --root "$(PKGROOT)" --identifier $(PKG_ID) --version $(VERSION) \
		--install-location / --ownership recommended \
		$(if $(PKG_SIGN),--sign "$(PKG_SIGN)",) "$@"

.PHONY: clean
clean:
	rm -f $(OBJS) macvdmtool macvdmtool-*.pkg
	rm -rf build
