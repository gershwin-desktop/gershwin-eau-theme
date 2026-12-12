// The purpose of this code is to draw command key equivalents in the menu using the Command key symbol

#import <AppKit/NSMenuItemCell.h>

@interface NSMenuItemCell (EauTheme)
- (void) EAUdrawKeyEquivalentWithFrame: (NSRect)cellFrame inView: (NSView*)controlView;
- (NSString*) EAUconvertKeyEquivalentToMacStyle: (NSString*)keyEquivalent withModifiers: (NSUInteger)modifierMask;
@end

/* The gray a disabled menu item title is drawn in; arrows next to it match. */
NSColor *EauDisabledMenuTextColor(void);

/* A copy of an icon in that gray, for a disabled item. */
NSImage *EauDisabledIconCopy(NSImage *image);
