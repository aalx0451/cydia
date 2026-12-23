.DELETE_ON_ERROR:
.SECONDARY:

ARCH       ?= armv7
IOS_MIN    ?= 6.0
PREFIX     ?= /usr
SDK        ?=
APT_PREFIX ?= $(SDK)$(PREFIX)
SYSROOT    ?= $(SDK)

CC         ?= $(ARCH)-apple-ios$(IOS_MIN)-clang
CXX        ?= $(ARCH)-apple-ios$(IOS_MIN)-clang++
STRIP      ?= strip
LDID       ?= ldid
DPKG_DEB   ?= dpkg-deb
DEB_FLAGS  ?= -Zxz --root-owner-group

version := $(shell ./version.sh)

common_flags := -arch $(ARCH) -miphoneos-version-min=$(IOS_MIN)
ifneq ($(strip $(SDK)),)
common_flags += -isysroot $(SDK) -F$(SDK)/System/Library/PrivateFrameworks
endif

cycc  := $(CC) $(common_flags) -fmessage-length=0 -O2 -fvisibility=hidden
cycxx := $(CXX) $(common_flags) -fmessage-length=0 -O2 -fvisibility=hidden

flag := -I.
flag += -I$(APT_PREFIX)/include
# -isysroot already searches usr/include after clang builtins
flag += -idirafter icu/icuSources/common
flag += -idirafter icu/icuSources/i18n
flag += -DAPT_PKG_EXPOSE_STRING_VIEW
flag += -Dsighandler_t=sig_t

flag += -Wall
flag += -Wno-dangling-else
flag += -Wno-deprecated-declarations
flag += -Wno-objc-protocol-method-implementation
flag += -Wno-logical-op-parentheses
flag += -Wno-shift-op-parentheses
flag += -Wno-unknown-pragmas
flag += -Wno-unknown-warning-option

plus := -std=gnu++17 -D_LIBCPP_ENABLE_CXX17_REMOVED_UNARY_BINARY_FUNCTION -fobjc-call-cxx-cdtors -fvisibility-inlines-hidden

link := $(LDFLAGS) -Wl,-dead_strip -Wl,-no_dead_strip_inits_and_terms
link += -L$(APT_PREFIX)/lib
ifneq ($(strip $(SYSROOT)),)
link += -L$(SYSROOT)/usr/lib
endif

libs := -framework CoreFoundation
libs += -framework CoreGraphics
libs += -framework Foundation
libs += -framework GraphicsServices
libs += -framework IOKit
libs += -framework QuartzCore
libs += -framework SpringBoardServices
libs += -framework SystemConfiguration
libs += -framework WebCore
libs += -framework WebKit
libs += -framework UIKit
libs += -lapt-pkg -lbz2 -lcrypto -llz4 -llzma -lxxhash -lzstd
libs += -licucore -lz -liconv

dirs := Menes CyteKit Cydia SDURLCache

code := $(foreach dir,$(dirs),$(wildcard $(foreach ext,h hpp c cpp m mm,$(dir)/*.$(ext))))
code := $(filter-out SDURLCache/SDURLCacheTests.m,$(code))
code += MobileCydia.mm Version.mm iPhonePrivate.h Cytore.hpp lookup3.c Sources.h Sources.mm DiskUsage.cpp

source := $(filter %.m %.mm %.c %.cpp,$(code))
header := $(filter %.h %.hpp,$(code))

object := $(source)
object := $(object:.c=.o)
object := $(object:.cpp=.o)
object := $(object:.m=.o)
object := $(object:.mm=.o)
object := $(object:%=Objects/%)

images := $(shell find MobileCydia.app/ -type f -name '*.png')
images := $(images:%=Images/%)

deb_main  := debs/cydia_$(version)_iphoneos-arm.deb
deb_lproj := debs/cydia-lproj_$(version)_iphoneos-arm.deb

.PHONY: all clean package helpers

all: MobileCydia helpers

helpers: cfversion setnsfpn cydo postinst

clean:
	rm -f MobileCydia cfversion setnsfpn cydo postinst Version.h
	rm -rf Objects/ Images/ _ __

Objects/%.o: %.c $(header)
	@mkdir -p $(dir $@)
	@echo "[cc]   $<"
	@$(cycc) -c -o $@ -x c $< $(flag)

Objects/%.o: %.cpp $(header)
	@mkdir -p $(dir $@)
	@echo "[cxx]  $<"
	@$(cycxx) $(plus) -c -o $@ $< $(flag)

Objects/%.o: %.m $(header)
	@mkdir -p $(dir $@)
	@echo "[objc] $<"
	@$(cycc) -c -o $@ $< $(flag)

Objects/%.o: %.mm $(header)
	@mkdir -p $(dir $@)
	@echo "[obxx] $<"
	@$(cycxx) $(plus) -c -o $@ $< $(flag)

Objects/Version.o: Version.h

Images/%.png: %.png
	@mkdir -p $(dir $@)
	@if command -v pngcrush >/dev/null 2>&1; then \
		./pngcrush.sh $< $@; \
	else \
		cp -f $< $@; \
	fi

MobileCydia: $(object) entitlements.xml
	@echo "[link] $@"
	@$(cycxx) -o $@ $(filter %.o,$^) $(link) $(libs)
	@echo "[strp] $@"
	@grep -q '~' <<<"$(version)" || $(STRIP) -x $@
	@echo "[uikt] $@"
	@./uikit.sh $@
	@echo "[sign] $@"
	@$(LDID) -Sentitlements.xml $@

cfversion: cfversion.mm
	$(cycxx) $(plus) -o $@ $^ $(flag) $(link) -framework CoreFoundation
	@$(LDID) -Sgenent.xml $@

setnsfpn: setnsfpn.cpp
	$(cycxx) $(plus) -o $@ $^ $(flag) $(link)
	@$(LDID) -Sgenent.xml $@

cydo: cydo.cpp
	$(cycxx) $(plus) -o $@ $^ $(flag) $(link) -Wno-deprecated-writable-strings
	@$(LDID) -Sgenent.xml $@

postinst: postinst.mm CyteKit/stringWithUTF8Bytes.mm CyteKit/stringWithUTF8Bytes.h CyteKit/UCPlatform.h
	$(cycxx) $(plus) -o $@ $(filter %.mm,$^) $(flag) $(link) -framework CoreFoundation -framework Foundation -framework UIKit
	@$(LDID) -Sgenent.xml $@

$(deb_main): MobileCydia preinst postinst cfversion setnsfpn cydo $(images) cydia.control Library/firmware.sh Library/move.sh Library/startup
	rm -rf _
	mkdir -p _/var/lib/cydia _/etc/apt _/usr/libexec _/Library _/Applications _/DEBIAN
	cp -a Trusted.gpg _/etc/apt/trusted.gpg.d
	cp -a Sources.list _/etc/apt/sources.list.d
	cp -a Library _/usr/libexec/cydia
	cp -a cfversion setnsfpn cydo _/usr/libexec/cydia
	cp -a LaunchDaemons _/Library/LaunchDaemons
	cp -a MobileCydia.app _/Applications/Cydia.app
	rm -rf _/Applications/Cydia.app/*.lproj
	cp -a MobileCydia _/Applications/Cydia.app/Cydia
	ln -s Cydia _/Applications/Cydia.app/store
	cd MobileCydia.app && find . -name '*.png' -exec cp -af ../Images/MobileCydia.app/{} ../_/Applications/Cydia.app/{} ';'
	./control.sh cydia.control _ >_/DEBIAN/control
	cp -a preinst postinst _/DEBIAN/
	chmod 6755 _/usr/libexec/cydia/cydo
	mkdir -p debs
	$(DPKG_DEB) $(DEB_FLAGS) -b _ $@
	ln -sf $(notdir $@) debs/Cydia.deb

$(deb_lproj): $(shell find MobileCydia.app -name '*.strings') cydia-lproj.control
	rm -rf __
	mkdir -p __/Applications/Cydia.app __/DEBIAN
	cp -a MobileCydia.app/*.lproj __/Applications/Cydia.app
	./control.sh cydia-lproj.control __ >__/DEBIAN/control
	mkdir -p debs
	$(DPKG_DEB) $(DEB_FLAGS) -b __ $@
	ln -sf $(notdir $@) debs/Cydia_.deb

package: $(deb_main) $(deb_lproj)
