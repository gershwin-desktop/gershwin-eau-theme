/* NSPopover+GB.m - popovers that point at what they belong to
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 *
 * libs-gui's NSPopover shows a dark square panel next to (not at) the
 * positioning rect, without an arrow, never closes by itself, loads a nib
 * for every content view controller, and crashes when it is shown a second
 * time (the panel releases itself when closed while the popover still
 * points at it).  This makes it behave like the popover users know:
 *
 *   - a body with rounded corners and an arrow (callout) at the anchor,
 *     drawn by the theme (GBThemeHooks+Popover.h) or plainly without one;
 *   - on the preferred edge when it fits, else flipped (GBPopoverGeometry);
 *   - moves with its window, closes with it;
 *   - Transient closes on any click or key outside it and when the
 *     application goes to the background, Semitransient when the user works
 *     in the window it belongs to, ApplicationDefined only when told;
 *   - Escape closes it; it takes the keyboard while shown, so its controls
 *     can be used with the keys;
 *   - one popover per control: showing one from a control that already has
 *     one shown closes that one instead, so clicking the button that opened
 *     a popover again closes it;
 *   - delegate methods and notifications as documented.
 *
 * The window is shaped to the outline (restrictWindow:toImage:), so the
 * corners and the arrow's sides show what is behind them.
 *
 * TODO: Upstream to GNUstep - NSPopover should place, shape and close its
 * panel itself, and not load a nib for a controller whose nibName is nil.
 */

#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSDisplayServer.h>
#import <objc/runtime.h>

#import "GBMenuClient.h"
#import "GBPopover.h"
#import "GBPopoverGeometry.h"
#import "GBPopoverOutline.h"
#import "GBTheme.h"
#import "GBThemeHooks+Popover.h"

/* libs-gui is built without ARC: an object stored into its ivars needs its
 * own reference. */
id objc_retain(id obj);
void objc_release(id obj);

/* Without a theme hook: the arrow and corners of a plain popover. */
static const NSSize kGBPopoverDefaultArrow = {18.0, 9.0};
static const CGFloat kGBPopoverDefaultRadius = 6.0;
static const CGFloat kGBPopoverDefaultInset = 6.0;

/* libs-back keeps a pixel in a window's shape above this alpha (of 255). */
static const unsigned kGBShapeAlphaThreshold = 158;

static char kGBPopoverStateKey;

/* One popover per control: showing another from a control that has one
 * shown closes that one instead, so a second click on the button that
 * opened a popover closes it. */
static NSMapTable *GBShownPopovers(void)
{
  static NSMapTable *shown;
  if (shown == nil) {
    shown = [NSMapTable weakToWeakObjectsMapTable];
  }
  return shown;
}

/* A transient popover closes on the mouse-down that goes back to its
 * window; when that click is on its own control, the control's action on
 * mouse-up must not open it again. */
static __weak NSView *gClosedByClickOn;
static NSTimeInterval gClosedByClickAt;
/* Longer than any click, shorter than two separate ones. */
static const NSTimeInterval kGBClickWindow = 2.0;

@class GBPopoverState;

static NSSize GBPopoverArrowSize(void)
{
  id theme = GBThemeIfResponds(@selector(popoverArrowSize));
  return theme ? [theme popoverArrowSize] : kGBPopoverDefaultArrow;
}

static CGFloat GBPopoverRadius(void)
{
  id theme = GBThemeIfResponds(@selector(popoverCornerRadius));
  return theme ? [theme popoverCornerRadius] : kGBPopoverDefaultRadius;
}

static CGFloat GBPopoverInset(void)
{
  id theme = GBThemeIfResponds(@selector(popoverContentInset));
  return theme ? [theme popoverContentInset] : kGBPopoverDefaultInset;
}

/* One 16.16 fixed-point number of the window manager's path format. */
static void GBAppendFixed(NSMutableData *data, double v)
{
  int32_t f = (int32_t)lround(v * 65536.0);
  [data appendBytes:&f length:sizeof(f)];
}

NSData *GBPopoverShapePath(NSSize size, NSRectEdge side, CGFloat arrowPosition, CGFloat scale)
{
  NSSize arrow = GBPopoverArrowSize();
  NSRect body = GBPopoverBodyRect(size, side, arrow);
  NSBezierPath *outline = GBPopoverOutlinePath(body, GBPopoverOppositeEdge(side), arrowPosition, arrow,
                                               GBPopoverRadius());
  NSMutableData *data = [NSMutableData data];
  int32_t version = 1;
  NSInteger i, n = [outline elementCount];

  [data appendBytes:&version length:sizeof(version)];
  for (i = 0; i < n; i++) {
    NSPoint pts[3];
    NSBezierPathElement e = [outline elementAtIndex:i associatedPoints:pts];
    int32_t command, count;
    switch (e) {
    case NSMoveToBezierPathElement: command = 0; count = 1; break;
    case NSLineToBezierPathElement: command = 1; count = 1; break;
    case NSCurveToBezierPathElement: command = 2; count = 3; break;
    default: command = 3; count = 0; break;
    }
    [data appendBytes:&command length:sizeof(command)];
    for (int32_t k = 0; k < count; k++) {
      /* Every point as an offset in pixels from the top left: the outline is only good for this size,
         and is written again whenever the size or the arrow changes. */
      GBAppendFixed(data, 0);
      GBAppendFixed(data, pts[k].x * scale);
      GBAppendFixed(data, 0);
      GBAppendFixed(data, (size.height - pts[k].y) * scale);
    }
  }
  return data;
}

/* ------------------------------------------------------------------ view -- */

/* The panel's root view: draws the body and arrow, holds the content view. */
@interface GBPopoverRootView : NSView
@property(nonatomic) NSRectEdge side;
@property(nonatomic) CGFloat arrowPosition;
- (NSRect)bodyRect;
- (void)drawOutline;
@end

@implementation GBPopoverRootView

- (BOOL)isOpaque
{
  return NO;
}

- (NSRect)bodyRect
{
  return GBPopoverBodyRect([self bounds].size, self.side, GBPopoverArrowSize());
}

- (void)drawOutline
{
  NSRectEdge arrowEdge = GBPopoverOppositeEdge(self.side);
  id theme = GBThemeIfResponds(@selector(drawPopoverInRect:body:arrowEdge:arrowPosition:));
  if (theme) {
    [theme drawPopoverInRect:[self bounds]
                        body:[self bodyRect]
                   arrowEdge:arrowEdge
               arrowPosition:self.arrowPosition];
    return;
  }
  NSBezierPath *path = GBPopoverOutlinePath(NSInsetRect([self bodyRect], 0.5, 0.5), arrowEdge,
                                            self.arrowPosition, GBPopoverArrowSize(),
                                            GBPopoverRadius());
  [[NSColor whiteColor] setFill];
  [path fill];
  [[NSColor grayColor] setStroke];
  [path stroke];
}

- (void)drawRect:(NSRect)dirtyRect
{
  [[NSColor clearColor] set];
  NSRectFillUsingOperation(dirtyRect, NSCompositeCopy);
  [self drawOutline];
}

@end

/* ----------------------------------------------------------------- panel -- */

@interface GBPopoverPanel : NSPanel
@property(nonatomic, weak) NSPopover *popover;
@end

@implementation GBPopoverPanel

/* It takes the keyboard, so the controls in it work with the keys and a
 * transient popover learns from losing it that the user went elsewhere. */
- (BOOL)canBecomeKeyWindow
{
  return YES;
}

- (BOOL)canBecomeMainWindow
{
  return NO;
}

- (void)cancelOperation:(id)sender
{
  [self.popover performClose:sender];
}

- (void)keyDown:(NSEvent *)event
{
  NSString *chars = [event charactersIgnoringModifiers];
  if ([chars length] == 1 && [chars characterAtIndex:0] == 0x1b) {
    [self.popover performClose:self];
    return;
  }
  [super keyDown:event];
}

@end

BOOL GBIsPopoverWindow(NSWindow *window)
{
  return [window isKindOfClass:[GBPopoverPanel class]];
}

NSData *GBPopoverShapePathOfWindow(NSWindow *window)
{
  if (!GBIsPopoverWindow(window)) {
    return nil;
  }
  GBPopoverRootView *root = (GBPopoverRootView *)[window contentView];
  /* The outline is drawn in the view's points; the frame is device pixels. */
  return GBPopoverShapePath([root bounds].size, root.side, root.arrowPosition, [window userSpaceScaleFactor]);
}

/* ----------------------------------------------------------------- state -- */

/* What a shown popover needs beyond libs-gui's ivars; hangs off the popover. */
@interface GBPopoverState : NSObject
@property(nonatomic, weak) NSPopover *popover;
@property(nonatomic, strong) GBPopoverPanel *panel;
@property(nonatomic, weak) NSView *positioningView;
@property(nonatomic) NSRect positioningRect;
@property(nonatomic) NSRectEdge preferredEdge;
@property(nonatomic, strong) NSView *contentView;
@property(nonatomic) BOOL closing;
- (void)place;
- (void)stopObserving;
@end

static GBPopoverState *GBPopoverStateOf(NSPopover *popover)
{
  return objc_getAssociatedObject(popover, &kGBPopoverStateKey);
}

/* A device-size bitmap of the outline with every pixel either in or out: the
 * window's shape.  Drawn at the window's scale so the shape fits the pixels
 * the window shows. */
static NSImage *GBPopoverShapeImage(GBPopoverRootView *view, CGFloat scale)
{
  NSSize size = [view bounds].size;
  NSInteger w = lrint(size.width * scale), h = lrint(size.height * scale);
  if (w <= 0 || h <= 0) {
    return nil;
  }
  NSImage *drawn = [[NSImage alloc] initWithSize:NSMakeSize(w, h)];
  [drawn lockFocus];
  [[NSColor clearColor] set];
  NSRectFillUsingOperation(NSMakeRect(0, 0, w, h), NSCompositeCopy);
  NSAffineTransform *t = [NSAffineTransform transform];
  [t scaleBy:scale];
  [t concat];
  [view drawOutline];
  NSBitmapImageRep *grabbed =
      [[NSBitmapImageRep alloc] initWithFocusedViewRect:NSMakeRect(0, 0, w, h)];
  [drawn unlockFocus];
  if (grabbed == nil || [grabbed bitsPerSample] != 8 || ![grabbed hasAlpha] || [grabbed isPlanar]) {
    return nil;
  }

  NSBitmapImageRep *shape = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
                                                                     pixelsWide:w
                                                                     pixelsHigh:h
                                                                  bitsPerSample:8
                                                                samplesPerPixel:4
                                                                       hasAlpha:YES
                                                                       isPlanar:NO
                                                                 colorSpaceName:NSDeviceRGBColorSpace
                                                                    bytesPerRow:w * 4
                                                                   bitsPerPixel:32];
  const unsigned char *src = [grabbed bitmapData];
  unsigned char *dst = [shape bitmapData];
  NSInteger sw = [grabbed pixelsWide], sh = [grabbed pixelsHigh], spp = [grabbed samplesPerPixel];
  NSInteger srow = [grabbed bytesPerRow];
  NSInteger x, y;
  for (y = 0; y < h; y++) {
    for (x = 0; x < w; x++) {
      /* Nearest pixel of what was grabbed, in case the image cache had another scale. */
      NSInteger gx = MIN(sw - 1, x * sw / w), gy = MIN(sh - 1, y * sh / h);
      unsigned alpha = src[gy * srow + gx * spp + spp - 1];
      unsigned char *d = dst + y * w * 4 + x * 4;
      /* Without a compositor a pixel is shown or not: no half-transparent edge. */
      unsigned char v = alpha > kGBShapeAlphaThreshold ? 255 : 0;
      d[0] = d[1] = d[2] = d[3] = v;
    }
  }
  [shape setSize:size];
  NSImage *image = [[NSImage alloc] initWithSize:size];
  [image addRepresentation:shape];
  return image;
}

@implementation GBPopoverState

- (void)dealloc
{
  [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (NSRectEdge)screenEdge
{
  /* The preferred edge is the positioning view's; a flipped view has its
   * top at MinY. */
  NSRectEdge e = self.preferredEdge;
  if ([self.positioningView isFlipped] && (e == NSMinYEdge || e == NSMaxYEdge)) {
    return GBPopoverOppositeEdge(e);
  }
  return e;
}

- (void)place
{
  NSView *view = self.positioningView;
  NSWindow *window = [view window];
  if (window == nil) {
    return;
  }
  NSRect inWindow = [view convertRect:self.positioningRect toView:nil];
  NSRect anchor = [window convertRectToScreen:inWindow];
  NSScreen *screen = [window screen] ? [window screen] : [NSScreen mainScreen];
  CGFloat inset = GBPopoverInset();
  /* Window frames are device pixels, views are points: at a scale of 1.5 a frame sized from the content
     in points cut the popover short. */
  CGFloat scale = [self.panel userSpaceScaleFactor];
  GBPopoverPlacement p = GBPopoverPlaceScaled(anchor, [self.contentView frame].size, inset, [self screenEdge],
                                              [screen visibleFrame], [window frame], GBPopoverArrowSize(),
                                              GBPopoverRadius(), scale);

  GBPopoverRootView *root = (GBPopoverRootView *)[self.panel contentView];
  BOOL reshape = root.side != p.side || root.arrowPosition != p.arrowPosition
                 || !NSEqualSizes([self.panel frame].size, p.frame.size);
  root.side = p.side;
  root.arrowPosition = p.arrowPosition;
  if (reshape && [self.panel isVisible]) {
    /* Before the new frame: the window manager reads the outline again with the configure request. */
    GBSetShapePathOfWindow(self.panel,
                           GBPopoverShapePath(NSMakeSize(NSWidth(p.frame) / scale, NSHeight(p.frame) / scale),
                                              p.side, p.arrowPosition, scale));
  }
  [self.panel setFrame:p.frame display:NO];
  NSRect bodyRect = [root bodyRect];
  [self.contentView setFrame:NSInsetRect(bodyRect, inset, inset)];
  if (reshape) {
    NSImage *shape = GBPopoverShapeImage(root, [self.panel userSpaceScaleFactor]);
    if (shape != nil) {
      [GSCurrentServer() restrictWindow:(int)[self.panel windowNumber] toImage:shape];
    }
  }
  [root setNeedsDisplay:YES];
}

- (void)positioningWindowMoved:(NSNotification *)note
{
  [self place];
}

- (void)positioningWindowWillClose:(NSNotification *)note
{
  [self.popover close];
}

- (void)noteClickClose
{
  NSEvent *e = [NSApp currentEvent];
  NSView *view = self.positioningView;
  NSEventType t = [e type];
  if ((t == NSLeftMouseDown || t == NSRightMouseDown) && [e window] == [view window]) {
    NSPoint p = [view convertPoint:[e locationInWindow] fromView:nil];
    if ([view mouse:p inRect:[view bounds]]) {
      gClosedByClickOn = view;
      gClosedByClickAt = [e timestamp];
    }
  }
}

- (void)positioningWindowBecameKey:(NSNotification *)note
{
  /* The user went back to the window the popover belongs to. */
  NSPopoverBehavior b = [self.popover behavior];
  if (b == NSPopoverBehaviorTransient || b == NSPopoverBehaviorSemitransient) {
    [self noteClickClose];
    [self.popover performClose:nil];
  }
}

- (void)panelResignedKey:(NSNotification *)note
{
  if ([self.popover behavior] != NSPopoverBehaviorTransient) {
    return;
  }
  /* A sheet or a menu of the popover's own takes the keyboard without the
   * user leaving it. */
  NSWindow *key = [NSApp keyWindow];
  if (key != nil && ([key parentWindow] == self.panel || [self.panel attachedSheet] == key)) {
    return;
  }
  [self noteClickClose];
  [self.popover performClose:nil];
}

- (void)applicationResignedActive:(NSNotification *)note
{
  if ([self.popover behavior] == NSPopoverBehaviorTransient) {
    [self.popover performClose:nil];
  }
}

/* A press in Menu.app's menu bar is an outside click this app never sees. */
- (void)menuBarBeganTracking:(NSNotification *)note
{
  if ([self.popover behavior] == NSPopoverBehaviorTransient) {
    [self.popover performClose:nil];
  }
}

- (void)startObserving
{
  NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
  NSWindow *window = [self.positioningView window];
  [nc addObserver:self
         selector:@selector(positioningWindowMoved:)
             name:NSWindowDidMoveNotification
           object:window];
  [nc addObserver:self
         selector:@selector(positioningWindowMoved:)
             name:NSWindowDidResizeNotification
           object:window];
  [nc addObserver:self
         selector:@selector(positioningWindowWillClose:)
             name:NSWindowWillCloseNotification
           object:window];
  [nc addObserver:self
         selector:@selector(positioningWindowBecameKey:)
             name:NSWindowDidBecomeKeyNotification
           object:window];
  [nc addObserver:self
         selector:@selector(panelResignedKey:)
             name:NSWindowDidResignKeyNotification
           object:self.panel];
  [nc addObserver:self
         selector:@selector(applicationResignedActive:)
             name:NSApplicationDidResignActiveNotification
           object:NSApp];
  [nc addObserver:self
         selector:@selector(menuBarBeganTracking:)
             name:GBMenuBarDidBeginTrackingNotification
           object:nil];
}

- (void)stopObserving
{
  [[NSNotificationCenter defaultCenter] removeObserver:self];
}

@end

/* ------------------------------------------------------------- swizzles -- */

@interface NSPopover (GB)
@end

static void GBSwizzle(Class cls, SEL original, SEL swizzled)
{
  Method origMethod = class_getInstanceMethod(cls, original);
  Method swizMethod = class_getInstanceMethod(cls, swizzled);
  if (!origMethod || !swizMethod) {
    return;
  }
  /* NSPopover implements all of these itself; adding first keeps an
   * inherited one from being swapped on the superclass. */
  if (class_addMethod(cls, original, method_getImplementation(swizMethod),
                      method_getTypeEncoding(swizMethod))) {
    class_replaceMethod(cls, swizzled, method_getImplementation(origMethod),
                        method_getTypeEncoding(origMethod));
  } else {
    method_exchangeImplementations(origMethod, swizMethod);
  }
}

static void GBPopoverSetIvar(NSPopover *popover, const char *name, id value)
{
  Ivar ivar = class_getInstanceVariable([NSPopover class], name);
  if (ivar == NULL) {
    return;
  }
  id old = object_getIvar(popover, ivar);
  if (value != nil) {
    objc_retain(value);
  }
  object_setIvar(popover, ivar, value);
  if (old != nil) {
    objc_release(old);
  }
}

static void GBPopoverSetShown(NSPopover *popover, BOOL shown)
{
  Ivar ivar = class_getInstanceVariable([NSPopover class], "_shown");
  if (ivar != NULL) {
    *(BOOL *)((char *)(__bridge void *)popover + ivar_getOffset(ivar)) = shown;
  }
}

static void GBPopoverTell(NSPopover *popover, NSString *name, SEL delegateSelector)
{
  NSNotification *note = [NSNotification notificationWithName:name object:popover];
  id delegate = [popover delegate];
  if ([delegate respondsToSelector:delegateSelector]) {
    IMP imp = [delegate methodForSelector:delegateSelector];
    ((void (*)(id, SEL, NSNotification *))imp)(delegate, delegateSelector, note);
  }
  [[NSNotificationCenter defaultCenter] postNotification:note];
}

@implementation NSPopover (GB)

+ (void)load
{
  Class cls = objc_getClass("NSPopover");
  GBSwizzle(cls, @selector(showRelativeToRect:ofView:preferredEdge:),
            @selector(gb_showRelativeToRect:ofView:preferredEdge:));
  GBSwizzle(cls, @selector(close), @selector(gb_close));
  GBSwizzle(cls, @selector(performClose:), @selector(gb_performClose:));
  GBSwizzle(cls, @selector(setContentViewController:), @selector(gb_setContentViewController:));
}

/* A controller that builds its view in code (no nibName) is taken as it is;
 * libs-gui would look for a nib named after its class and raise. */
- (void)gb_setContentViewController:(NSViewController *)controller
{
  if (controller != nil && [controller nibName] == nil) {
    GBPopoverSetIvar(self, "_contentViewController", controller);
    return;
  }
  [self gb_setContentViewController:controller];
}

/* Replaces libs-gui's show entirely: its panel is placed beside the anchor,
 * ordered in before it could be shaped, and released while still in use,
 * so none of it can be kept (see the file comment). */
- (void)gb_showRelativeToRect:(NSRect)positioningRect
                       ofView:(NSView *)positioningView
                preferredEdge:(NSRectEdge)preferredEdge
{
  NSViewController *controller = [self contentViewController];
  NSView *content = [controller view];
  if (content == nil || [positioningView window] == nil) {
    [NSException raise:NSInternalInconsistencyException
                format:@"NSPopover shown without a content view or outside a window"];
  }
  if (NSIsEmptyRect(positioningRect)) {
    positioningRect = [positioningView bounds];
  }
  NSPopover *shown = [GBShownPopovers() objectForKey:positioningView];
  if (shown != nil && [shown isShown]) {
    [shown performClose:self];
    return;
  }
  if (gClosedByClickOn == positioningView
      && [[NSApp currentEvent] timestamp] - gClosedByClickAt < kGBClickWindow) {
    gClosedByClickOn = nil;
    return;
  }
  gClosedByClickOn = nil;
  GBPopoverState *state = GBPopoverStateOf(self);
  BOOL fresh = state == nil;
  if (fresh) {
    state = [GBPopoverState new];
    state.popover = self;
    objc_setAssociatedObject(self, &kGBPopoverStateKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    GBPopoverTell(self, NSPopoverWillShowNotification, @selector(popoverWillShow:));

    GBPopoverPanel *panel = [[GBPopoverPanel alloc] initWithContentRect:NSMakeRect(0, 0, 10, 10)
                                                              styleMask:NSBorderlessWindowMask
                                                                backing:NSBackingStoreBuffered
                                                                  defer:NO];
    panel.popover = self;
    [panel setReleasedWhenClosed:NO];
    [panel setExcludedFromWindowsMenu:YES];
    [panel setHidesOnDeactivate:YES];
    [panel setLevel:NSFloatingWindowLevel];
    /* Under a compositor the corners and the sides of the arrow are see-through; without one the shape
       set in -place cuts them away. */
    [panel setOpaque:NO];
    [panel setBackgroundColor:[NSColor clearColor]];
    GBPopoverRootView *root = [[GBPopoverRootView alloc] initWithFrame:NSMakeRect(0, 0, 10, 10)];
    [panel setContentView:root];
    state.panel = panel;
  }
  NSSize wanted = [self contentSize];
  if (wanted.width > 0 && wanted.height > 0) {
    [content setFrameSize:wanted];
  }
  if (state.contentView != content) {
    [state.contentView removeFromSuperview];
    [[state.panel contentView] addSubview:content];
    state.contentView = content;
  }
  [state stopObserving];
  if (state.positioningView != nil) {
    [GBShownPopovers() removeObjectForKey:state.positioningView];
  }
  [GBShownPopovers() setObject:self forKey:positioningView];
  state.positioningView = positioningView;
  state.positioningRect = positioningRect;
  state.preferredEdge = preferredEdge;
  [self setPositioningRect:positioningRect];
  /* Shaped before it is first on screen: a window shown unshaped once keeps
   * showing what was under it. */
  [state place];
  /* WM_TRANSIENT_FOR: with the "popover" role the window manager moves it with this window, also while
     it wobbles, and keeps it above. */
  if ([state.panel parentWindow] != [positioningView window]) {
    [state.panel setParentWindow:[positioningView window]];
  }
  [state.panel makeKeyAndOrderFront:self];
  [state.panel makeFirstResponder:[content nextValidKeyView] ? [content nextValidKeyView] : content];
  [state startObserving];
  GBPopoverSetShown(self, YES);
  if (fresh) {
    GBPopoverTell(self, NSPopoverDidShowNotification, @selector(popoverDidShow:));
  }
}

- (void)gb_close
{
  GBPopoverState *state = GBPopoverStateOf(self);
  if (state != nil && !state.closing) {
    state.closing = YES;
    GBPopoverTell(self, NSPopoverWillCloseNotification, @selector(popoverWillClose:));
    [state stopObserving];
    if ([GBShownPopovers() objectForKey:state.positioningView] == self) {
      [GBShownPopovers() removeObjectForKey:state.positioningView];
    }
    NSWindow *parent = [state.positioningView window];
    [state.panel orderOut:self];
    [state.panel setParentWindow:nil];
    [state.contentView removeFromSuperview];
    objc_setAssociatedObject(self, &kGBPopoverStateKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    /* The keyboard goes back where it was before the popover took it. */
    if ([parent isVisible] && [NSApp isActive]) {
      [parent makeKeyWindow];
    }
    GBPopoverSetShown(self, NO);
    GBPopoverTell(self, NSPopoverDidCloseNotification, @selector(popoverDidClose:));
  }
  /* libs-gui's own: clears _shown and closes its panel, which this never made. */
  [self gb_close];
}

- (void)gb_performClose:(id)sender
{
  id delegate = [self delegate];
  if ([delegate respondsToSelector:@selector(popoverShouldClose:)] && ![delegate popoverShouldClose:self]) {
    return;
  }
  [self close];
  /* libs-gui's own: its panel's performClose:, of a panel this never made. */
  [self gb_performClose:sender];
}

@end
