include $(GNUSTEP_MAKEFILES)/common.make

GNUSTEP_INSTALLATION_DOMAIN = SYSTEM

PACKAGE_NAME = Eau
BUNDLE_NAME = Eau
BUNDLE_EXTENSION = .theme
VERSION = 1

Eau_INSTALL_DIR=$(GNUSTEP_LIBRARY)/Themes
Eau_PRINCIPAL_CLASS = Eau

# Wildcard so moving code between Eau and Behaviors/ needs no list edit.
Eau_OBJC_FILES = $(sort $(wildcard *.m))

ADDITIONAL_TOOL_LIBS =
ADDITIONAL_OBJCFLAGS += -fobjc-arc -fobjc-arc-exceptions
ifeq ($(GNUSTEP_TARGET_OS),mingw32)
  # The compiler names the weak type info of a caught NSException after the
  # first symbol a file exports. Files with only categories all share that one,
  # and the linker takes their identical copies for a conflict.
  ADDITIONAL_LDFLAGS += -Wl,--allow-multiple-definition
else
  ADDITIONAL_LDFLAGS += -lX11
endif
$(BUNDLE_NAME)_RESOURCE_FILES = \
	./Resources/ThemeIcon.png\
	./Resources/ThemePreview.png\
	./Resources/ThemeImages\
	./Resources/ThemeTiles\
	./Resources/*.clr
include $(GNUSTEP_MAKEFILES)/bundle.make

-include GNUmakefile.postamble

