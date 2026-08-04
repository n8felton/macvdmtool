CXXFLAGS := -std=c++14
LDFLAGS := -framework CoreFoundation -framework IOKit

OBJS := main.o

PREFIX ?= /usr/local
DESTDIR ?=

INSTALL := /usr/bin/install

VERSION ?= 1.0.0
PKG_ID ?= org.asahilinux.pkg.macvdmtool
# The build is native, so uname -m reports what the payload actually contains.
ARCH ?= $(shell uname -m)
PKG := macvdmtool-$(ARCH)-$(VERSION).pkg
PKGROOT := build/pkgroot
# Set to a "Developer ID Installer" identity to sign the package.
PKG_SIGN ?=
# Notarization rejects an unsigned binary, so the same team's "Developer ID
# Application" identity signs macvdmtool. Override to use another identity.
CODE_SIGN ?= $(subst Developer ID Installer,Developer ID Application,$(PKG_SIGN))
# The notarytool keychain profile is named for the team ID, which is the
# parenthesized suffix of the signing identity. Override to use another name.
NOTARY_PROFILE ?= $(shell echo '$(PKG_SIGN)' | sed -n 's/.*(\(.*\)).*/\1/p')

all: macvdmtool

macvdmtool: $(OBJS)
	$(CXX) -o $@ $(OBJS) $(LDFLAGS)

.PHONY: install
install: macvdmtool
	$(INSTALL) -d "$(DESTDIR)$(PREFIX)/bin"
	$(INSTALL) -m 755 "$(<)" "$(DESTDIR)$(PREFIX)/bin"

.PHONY: pkg
pkg: $(PKG)

# The distribution wrapper refuses to install on Intel. pkgbuild alone cannot
# express that check, so the component package is built first, then wrapped.
$(PKG): macvdmtool distribution.xml
	rm -rf "$(PKGROOT)" build/component
	$(MAKE) install DESTDIR="$(PKGROOT)" PREFIX=/usr/local
	$(if $(CODE_SIGN),codesign --force --timestamp --options=runtime \
		--sign "$(CODE_SIGN)" "$(PKGROOT)/usr/local/bin/macvdmtool",)
	mkdir -p build/component
	pkgbuild --root "$(PKGROOT)" --identifier $(PKG_ID) --version $(VERSION) \
		--install-location / --ownership recommended \
		build/component/macvdmtool-component.pkg
	sed -e 's/__PKG_ID__/$(PKG_ID)/g' -e 's/__VERSION__/$(VERSION)/g' \
		distribution.xml > build/distribution.xml
	productbuild --distribution build/distribution.xml \
		--package-path build/component \
		$(if $(PKG_SIGN),--sign "$(PKG_SIGN)",) "$@"
	openssl dgst -r -sha256 "$@" > "$@.sha256"

# Notarization needs a signed package, and stapling needs the ticket, so both
# steps run in order against the same file.
.PHONY: notarize
notarize:
	@test -n "$(PKG_SIGN)" || { echo "set PKG_SIGN; notarization needs a signed package" >&2; exit 1; }
	@test -n "$(NOTARY_PROFILE)" || { echo "no team ID in PKG_SIGN; set NOTARY_PROFILE" >&2; exit 1; }
	@test -n "$(CODE_SIGN)" || { echo "set CODE_SIGN; notarization needs a signed binary" >&2; exit 1; }
	rm -f "$(PKG)"
	$(MAKE) $(PKG) PKG_SIGN="$(PKG_SIGN)"
	xcrun notarytool submit "$(PKG)" --keychain-profile "$(NOTARY_PROFILE)" --wait
	xcrun stapler staple "$(PKG)"
	xcrun stapler validate "$(PKG)"
	# Stapling rewrites the package, so the checksum from `pkg` is now stale.
	openssl dgst -r -sha256 "$(PKG)" > "$(PKG).sha256"

.PHONY: clean
clean:
	rm -f $(OBJS) macvdmtool macvdmtool-*.pkg macvdmtool-*.pkg.sha256
	rm -rf build
