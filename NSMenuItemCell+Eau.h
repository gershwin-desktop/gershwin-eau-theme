// The purpose of this code is to draw command key equivalents in the menu using the Command key symbol

#import <AppKit/NSMenuItemCell.h>
#import <AppKit/NSPopUpButtonCell.h>

@interface NSMenuItemCell (EauTheme)
- (void) EAUdrawKeyEquivalentWithFrame: (NSRect)cellFrame inView: (NSView*)controlView;
- (NSString*) EAUconvertKeyEquivalentToMacStyle: (NSString*)keyEquivalent withModifiers: (NSUInteger)modifierMask;
@end

/* The gray a disabled menu item title is drawn in; arrows next to it match. */
NSColor *EauDisabledMenuTextColor(void);

/* YES for an item of a list pop-up's menu (not a pull-down's). */
BOOL EauCellIsInPopUpList(NSMenuItemCell *cell);

/* How far a list pop-up's titles stand right of where they would without
   the check column; 0 for any other menu view. */
CGFloat EauPopUpCheckColumnWidth(NSMenuView *view);

/* The room the widest image an item of the pop-up button brings along takes
   before its title; 0 when none has one. */
CGFloat EauPopUpWidestImageColumn(NSPopUpButtonCell *cell);

/* A copy of an icon in that gray, for a disabled item. */
NSImage *EauDisabledIconCopy(NSImage *image);
