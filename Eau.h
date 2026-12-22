#import <AppKit/AppKit.h>
#import <Foundation/NSUserDefaults.h>
#import <GNUstepGUI/GSTheme.h>
#import "NSTableView+Eau.h"

// Menu item horizontal padding in pixels. This value is the total horizontal
// padding applied to a menu item and is split equally between the left and
// right sides (e.g. 10.0 => 5 px on the left, 5 px on the right). The
// default of 10.0 was chosen to visually match typical GNUstep menu metrics
// on FreeBSD; in normal use this should remain a small, non-negative even
// number of pixels, usually in the range [4.0, 16.0].
#define EAU_MENU_ITEM_PADDING 10.0

// Room between a key equivalent and each end of its column. On the right
// it keeps the key letters as far in from the menu's edge as the titles
// start on the left (the column itself ends where submenu arrows end); on
// the left it keeps the modifiers apart from the title.
#define EAU_MENU_KEY_EQUIVALENT_MARGIN 4.0

// Loads GershwinBehaviors.bundle when GSAppKitUserBundles did not.
extern void EauEnsureBehaviorsLoaded(void);

@interface Eau: GSTheme
{
    NSColorList *editableSystemColors;
}
+ (NSColor *) controlStrokeColor;
- (void) invalidateScaleFactorCache;
/* Scale factor of the window being drawn, for a process (the window manager)
 * that draws windows on monitors with different factors; 0 ends it and the
 * process-wide GSScaleFactor applies again. */
- (void) setDecorationScaleFactor: (CGFloat)factor;
- (CGFloat) decorationScaleFactor;
- (CGFloat) menuItemIconSize;
- (void) drawPathButton: (NSBezierPath*) path
                     in: (NSCell*)cell
			            state: (GSThemeControlState) state;

/* Safely convert colors to calibrated RGB. Use this where code previously used
   colorUsingColorSpaceName: NSCalibratedRGBColorSpace to avoid exceptions when
   colors are in non-RGB color spaces (pattern, device, etc.). */
NSColor *EauSafeCalibratedRGB(NSColor *c);

@end

/* The bundle's code cannot be unloaded once the theme has been loaded, and the
 * +load swizzles in the Eau categories stay installed for the life of the
 * process.  Every swizzled method therefore asks this before doing anything
 * Eau-specific and otherwise chains straight to the implementation it
 * replaced, so another theme can take over without Eau's behaviour leaking
 * into it.  Set by -[Eau activate], cleared by -[Eau deactivate].
 * Swizzles in GershwinBehaviors.bundle (Behaviors/) are theme-independent and
 * deliberately do not ask. */
BOOL EauThemeIsActive(void);

/* Set by -[Eau activate] and -[Eau deactivate]; nothing else has any business
 * calling it. */
void EauSetThemeActive(BOOL flag);

/* Put the implementations GSTheme's -_override<Class>Method_<selector>
 * mechanism replaced back as they were before any theme ran.  See
 * EauThemeSwitch.m for why GSTheme's own bookkeeping is not enough. */
void EauRestoreOverriddenMethods(void);

/* Take the snapshot the above restores from.  Must run before the first
 * GSTheme instance of this bundle is built; -[Eau initWithBundle:] does it. */
void EauRecordOriginalOverriddenMethods(void);

/* Take Eau's focus-ring overlay out of a window (Eau+FocusFrame.m). */
void EauRemoveFocusOverlayFromWindow(NSWindow *win);
void EauRaiseFocusOverlayInWindow(NSWindow *win);

/* Button shadows (Eau+ButtonShadow.m): a button registers the frame its bezel
 * covers when it draws; the overlay paints the shadow outside it. */
void EauRegisterButtonShadow(NSView *button, NSRect frameInButton, CGFloat radius);
void EauRemoveShadowOverlayFromWindow(NSWindow *window);

/* Segmented controls (Eau+Segmented.m): the radius of the outer corners,
 * of the border and of the end segments' fills alike. */
#define EauSegmentedCornerRadius 4.0

/* The frame a segment is drawn in: the last one reaches right, the
 * control's right edge, so a control wider than its segments shows no gap
 * between its last segment and its border. */
NSRect EauSegmentFrameToEdge(NSSegmentedCell *cell, NSInteger segment, NSRect frame,
                             CGFloat right);

/* Whether a window's toolbar is drawn as the one being worked in: the key
 * window's, and the main window's while a panel takes the keys
 * (Eau+Toolbar.m). */
BOOL EauToolbarWindowIsActive(NSWindow *window);

/* Fade a control just drawn in frame toward the flat toolbar behind it when
 * the control is in the toolbar of a window that is not active, so the
 * toolbar of the window being worked in stands out (Eau+Toolbar.m). */
void EauFadeControlInInactiveToolbar(NSView *control, NSRect frame);

/* Drawing helpers — declared in Eau+Drawings.h category interface,
   implemented in Eau+Drawings.m and Eau+Button.m */
#import "Eau+Drawings.h"

