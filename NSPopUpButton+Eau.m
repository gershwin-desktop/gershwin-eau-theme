#import "Eau.h"
#import "NSMenuItemCell+Eau.h"
#import <AppKit/NSPopUpButton.h>

@interface NSPopUpButton (EauTheme)
- (void) EAUmouseDown: (NSEvent*)theEvent;
@end

@implementation Eau (NSPopUpButton)
- (void) _overrideNSPopUpButtonMethod_mouseDown: (NSEvent*)theEvent {
  NSDebugLog(@"_overrideNSPopUpButtonMethod_mouseDown:");
  NSPopUpButton *xself = (NSPopUpButton*)self;
  [xself EAUmouseDown:theEvent];
}
@end

@implementation NSPopUpButton (EauTheme)

- (void) EAUmouseDown: (NSEvent*)theEvent
{ 
  [_cell trackMouse: theEvent 
	     inRect: [self bounds] 
	     ofView: self 
       untilMouseUp: NO];
}

@end


/* A list pop-up keeps its up/down pair; a pull-down shows a single down arrow.
   libs-gui picks the pull-down's arrow from the preferred edge, and the menu
   opens toward NSMinYEdge, which selects the up arrow; the cell also draws the
   image upside down, so EauPullDownArrow is stored flipped.
   TODO: Upstream to GNUstep - NSPopUpButtonCell -_currentArrowImage should
   point down when the menu opens downward. */
#import <objc/runtime.h>

@interface NSPopUpButtonCell (EauArrow)
- (NSImage *) EAU_currentArrowImage;
- (NSSize) EAU_popUpCellSize;
- (void) EAU_drawInteriorWithFrame: (NSRect)cellFrame inView: (NSView *)controlView;
@end

@implementation NSPopUpButtonCell (EauArrow)

+ (void) load
{
  Class cls = objc_getClass("NSPopUpButtonCell");
  Method orig = class_getInstanceMethod(cls, sel_registerName("_currentArrowImage"));
  Method swiz = class_getInstanceMethod(cls, @selector(EAU_currentArrowImage));

  if (orig != NULL && swiz != NULL)
    {
      method_exchangeImplementations(orig, swiz);
    }
  orig = class_getInstanceMethod(cls, @selector(cellSize));
  swiz = class_getInstanceMethod(cls, @selector(EAU_popUpCellSize));
  if (orig != NULL && swiz != NULL)
    {
      method_exchangeImplementations(orig, swiz);
    }
  orig = class_getInstanceMethod(cls, @selector(drawInteriorWithFrame:inView:));
  swiz = class_getInstanceMethod(cls, @selector(EAU_drawInteriorWithFrame:inView:));
  if (orig != NULL && swiz != NULL)
    {
      method_exchangeImplementations(orig, swiz);
    }
}

/* libs-gui sizes the button for its titles and the arrow only. */
- (NSSize) EAU_popUpCellSize
{
  NSSize size = [self EAU_popUpCellSize];

  if (EauThemeIsActive())
    {
      size.width += EauPopUpWidestImageColumn(self);
    }
  return size;
}

/* A pop-up button draws its own interior rather than the button cell's,
 * so it is faded here in the toolbar of a background window, as the
 * buttons beside it are; the interior is drawn over the bezel, so this
 * fades both. */
- (void) EAU_drawInteriorWithFrame: (NSRect)cellFrame inView: (NSView *)controlView
{
  if (!EauThemeIsActive())
    {
      [self EAU_drawInteriorWithFrame: cellFrame inView: controlView];
      return;
    }
  [self EAU_drawInteriorWithFrame: cellFrame inView: controlView];
  if ([self isBordered])
    {
      EauFadeControlInInactiveToolbar(controlView, cellFrame);
    }
}

- (NSImage *) EAU_currentArrowImage
{
  if (EauThemeIsActive() && [self pullsDown] && [self arrowPosition] != NSPopUpNoArrow
      && ([self preferredEdge] == NSMinYEdge || [self preferredEdge] == NSMaxYEdge))
    {
      return [NSImage imageNamed: @"EauPullDownArrow"];
    }
  return [self EAU_currentArrowImage];
}

@end
