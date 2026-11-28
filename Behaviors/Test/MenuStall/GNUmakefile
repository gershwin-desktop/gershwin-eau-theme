include $(GNUSTEP_MAKEFILES)/common.make

# Measures how long window changes hold up the main thread through the
# Menu.app client; run-sigstop-proof.sh runs it against a stopped Menu.app.
# Load the bundle under test with
#   -GSAppKitUserBundles '("<path>/GershwinBehaviors.bundle")'
APP_NAME = MenuStall
MenuStall_OBJC_FILES = main.m

ADDITIONAL_OBJCFLAGS += -fobjc-arc -fobjc-arc-exceptions

include $(GNUSTEP_MAKEFILES)/application.make
