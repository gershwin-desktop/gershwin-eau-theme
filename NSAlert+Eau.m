//
// NSAlert+Eau.m
//
// Comprehensive NSAlert customization for Eau theme.
// Replaces GSAlertPanel with EauAlertPanel for full control over appearance.
//

#import <AppKit/AppKit.h>
#import <objc/runtime.h>
#import "NSAlert+Eau.h"
#import "Eau.h"
#import "AppearanceMetrics.h"

// Import centralized layout constants from AppearanceMetrics.h

#define useControl(control) ([control superview] != nil)

// Forward declarations
static void setControl(NSView *content, id control, NSString *title);
static void setButton(NSView *content, NSButton *control, NSButton *templateBtn);
static void setKeyEquivalent(NSButton *button);
static NSScrollView *makeScrollViewWithRect(NSRect rect);
static void rowButtonWidths(NSArray *buttons, CGFloat equalWidth, CGFloat *widths);
static void eau_addKeyViews(NSView *view, NSMutableArray *views);

/* Answered by GershwinBehaviors.bundle (GBAutoSheet.m) when present: a
 * synchronous alert about a window becomes a sheet on it, and must then not
 * first be shown centered.  Looked up at run time; Eau does not link it. */
@interface NSObject (EauAutoSheet)
+ (BOOL) willRunModalWindowAsSheet: (NSWindow *)window;
@end

static BOOL EauAlertWillRunAsSheet(NSWindow *panel)
{
  Class behaviors = NSClassFromString(@"GBBehaviors");
  if ([behaviors respondsToSelector: @selector(willRunModalWindowAsSheet:)])
    return [behaviors willRunModalWindowAsSheet: panel];
  return NO;
}

// Private category to declare swizzled selectors so the compiler knows about them
@interface EauAlertPanel (Swizzles)
- (id)eau_initWithoutGModel;
- (id)eau_initWithoutGModelHelper __attribute__((objc_method_family(init)));
- (NSArray *)eau_rowButtons;
@end

/* NSAlert's accessory view and suppression checkbox (libs-gui with the
 * alert-accessory-suppression patch); looked up at run time. */
@interface NSAlert (EauAccessory)
- (NSView *)accessoryView;
- (BOOL)showsSuppressionButton;
- (NSButton *)suppressionButton;
@end

#pragma mark - EauAlertPanel Implementation

// Re-entrant guard flag, stored as an associated object so EauAlertPanel
// method implementations are safe to swizzle onto any class (e.g., GSAlertPanel)
// that shares the same ivar layout but lacks a dedicated _isStoppingModal ivar.
static const void *kEAUAlertIsStoppingKey = &kEAUAlertIsStoppingKey;
static const void *kEAUAlertWindowRetainKey = &kEAUAlertWindowRetainKey;
// How often the panel was laid out again because the window manager's
// decoration turned out to differ from the one it was laid out with.
static const void *kEAUAlertRelayoutCountKey = &kEAUAlertRelayoutCountKey;
// The fourth and later buttons of an NSAlert, its accessory view and its
// suppression checkbox.  Associated objects rather than ivars: the ivar
// layout has to stay the one GSAlertPanel instances are morphed from.
static const void *kEAUAlertMoreButtonsKey = &kEAUAlertMoreButtonsKey;
static const void *kEAUAlertAccessoryKey = &kEAUAlertAccessoryKey;
static const void *kEAUAlertSuppressionKey = &kEAUAlertSuppressionKey;
// Where the last layout put the accessory view.
static const void *kEAUAlertAccessoryPlacedKey = &kEAUAlertAccessoryPlacedKey;
// Upper bound for such re-layouts, so a window manager that insists on its
// own size cannot make the panel and the window manager resize each other.
static const NSUInteger kEAUAlertMaxRelayouts = 3;

/* Manual retain/release for libs-gui's MRC-owned NSAlert _window ivar.
 * Tests/ also builds this file without ARC, hence both spellings. */
static inline id EauRetainUnmanaged(id obj)
{
#if __has_feature(objc_arc)
    return (__bridge id)(__bridge_retained void *)obj;
#else
    return [obj retain];
#endif
}

static inline void EauReleaseUnmanaged(id obj)
{
#if __has_feature(objc_arc)
    (void)(__bridge_transfer id)(__bridge void *)obj;
#else
    [obj release];
#endif
}

static BOOL eauAlertIsStopping(id panel)
{
    return [objc_getAssociatedObject(panel, kEAUAlertIsStoppingKey) boolValue];
}

static void eauAlertSetStopping(id panel, BOOL val)
{
    objc_setAssociatedObject(panel,
                             kEAUAlertIsStoppingKey,
                             @(val),
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

@implementation EauAlertPanel

+ (void) initialize
{
    if (self == [EauAlertPanel class])
    {
        [self setVersion: 1];
    }
}

- (id) initWithContentRect: (NSRect)rect
{
    // NSLog(@"Eau: EauAlertPanel initWithContentRect called");
    self = [super initWithContentRect: rect
                            styleMask: NSTitledWindowMask
                              backing: NSBackingStoreRetained
                                defer: YES];
    if (self == nil)
    {
        // NSLog(@"Eau: EauAlertPanel super init returned nil");
        return nil;
    }
    
    // NSLog(@"Eau: EauAlertPanel setting properties");
    [self setTitle: @" "];
    [self setLevel: NSModalPanelWindowLevel];
    [self setHidesOnDeactivate: NO];
    [self setBecomesKeyOnlyIfNeeded: NO];
    // One-shot: destroys the X11 back-end window when ordered out (during
    // alert dismissal).  This prevents a crash at dealloc time: NSWindow
    // dealloc calls _terminateBackendWindow, but if the X11 window was
    // already destroyed, _windowNum is 0 and _terminateBackendWindow is
    // safely skipped.  Without this, _terminateBackendWindow in dealloc
    // tries to destroy the X11 window and crashes (segfault).
    // TODO: Upstream to GNUstep - NSWindow dealloc (_terminateBackendWindow)
    // should tolerate a back-end window that is already gone.
    [self setOneShot: YES];
    
    NSView *content = [self contentView];
    NSFont *titleFont = METRICS_FONT_SYSTEM_BOLD_13;
    
    // Icon button - positioned at top left
    NSRect iconRect = NSMakeRect(METRICS_ICON_LEFT, 
                                  rect.size.height - METRICS_ICON_TOP - METRICS_ICON_SIDE,
                                  METRICS_ICON_SIDE, METRICS_ICON_SIDE);
    icoButton = [[NSButton alloc] initWithFrame: iconRect];
    [icoButton setAutoresizingMask: NSViewMaxXMargin | NSViewMinYMargin];
    [icoButton setBordered: NO];
    [icoButton setEnabled: NO];
    [icoButton setTitle: @""];   // Never show the default "Button" text
    [[icoButton cell] setImageDimsWhenDisabled: NO];
    [[icoButton cell] setImageScaling: NSImageScaleProportionallyUpOrDown];
    [icoButton setImagePosition: NSImageOnly];
    [icoButton setImage: [[NSApplication sharedApplication] applicationIconImage]];
    [content addSubview: icoButton];
    
    // Title field - positioned to the right of icon, top aligned
    NSRect titleRect = NSMakeRect(METRICS_TEXT_LEFT, 0, 0, 0);
    titleField = [[NSTextField alloc] initWithFrame: titleRect];
    [titleField setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
    [titleField setEditable: NO];
    [titleField setSelectable: NO];
    [titleField setBezeled: NO];
    [titleField setDrawsBackground: NO];
    [titleField setStringValue: @""];
    [titleField setFont: titleFont];
    [titleField setAlignment: NSLeftTextAlignment];
    
    // NO horizontal line - this is what we want to remove from the default appearance
    // The default GSAlertPanel adds an NSBox with NSGrooveBorder here
    // We intentionally omit it for the Eau theme
    
    // Message field - positioned below title, same left alignment
    messageField = [[NSTextField alloc] initWithFrame: NSZeroRect];
    [messageField setEditable: NO];
    [messageField setSelectable: YES];
    [messageField setBezeled: NO];
    [messageField setDrawsBackground: NO];
    [messageField setAlignment: NSLeftTextAlignment];
    [messageField setStringValue: @""];
    [messageField setFont: METRICS_FONT_SYSTEM_REGULAR_11];
    [[messageField cell] setWraps: YES];
    [[messageField cell] setLineBreakMode: NSLineBreakByWordWrapping];
    
    // Buttons
    defButton = [self _makeButtonWithRect: NSZeroRect tag: NSAlertDefaultReturn];
    [defButton setKeyEquivalent: @"\r"];
    // // NSLog(@"Eau: defButton key equivalent set to: '%@' - FORCED LOG", [defButton keyEquivalent]);
    [defButton setHighlightsBy: NSPushInCellMask | NSChangeGrayCellMask | NSContentsCellMask];
    @try {
        [defButton setImagePosition: NSImageRight];
        [defButton setImage: [NSImage imageNamed: @"common_ret"]];
        [defButton setAlternateImage: [NSImage imageNamed: @"common_retH"]];
    } @catch (NSException *e) {
        // NSLog(@"Eau: Exception loading button images: %@", e);
    }

    altButton = [self _makeButtonWithRect: NSZeroRect tag: NSAlertAlternateReturn];
    othButton = [self _makeButtonWithRect: NSZeroRect tag: NSAlertOtherReturn];
    
    // Scroll view for long messages
    scroll = makeScrollViewWithRect(NSMakeRect(0, 0, 80, 80));
    
    result = NSAlertErrorReturn;
    isGreen = YES;

    /* The window manager's decoration may become known only after the panel
       was laid out (see -eau_decorationMayHaveChanged:). */
    [[NSNotificationCenter defaultCenter]
        addObserver: self
           selector: @selector(eau_decorationMayHaveChanged:)
               name: NSWindowDidMoveNotification
             object: self];
    [[NSNotificationCenter defaultCenter]
        addObserver: self
           selector: @selector(eau_decorationMayHaveChanged:)
               name: NSWindowDidResizeNotification
             object: self];

    // NSLog(@"Eau: EauAlertPanel initWithContentRect completed successfully");
    return self;
}

- (id) init
{
    // NSLog(@"Eau: EauAlertPanel init called");

    // Compute a centered initial frame so the X window is never created at
    // (0,0) (bottom-left in OS coordinates).  This prevents a visual flash
    // where the alert appears near the bottom-left corner before -center
    // repositions it.  Use visibleFrame to stay within the usable screen area.
    NSScreen *screen = [NSScreen mainScreen];
    CGFloat winW = METRICS_ALERT_MIN_WIDTH;
    CGFloat winH = METRICS_ALERT_MIN_HEIGHT;
    CGFloat screenW = [screen visibleFrame].size.width;
    CGFloat screenH = [screen visibleFrame].size.height;
    CGFloat x = ([screen visibleFrame].origin.x
                 + (screenW - winW) / 2);
    CGFloat y = ([screen visibleFrame].origin.y
                 + (screenH - winH) / 2);

    return [self initWithContentRect: NSMakeRect(x, y, winW, winH)];
}

// Helper method injected into GSAlertPanel via swizzling.
// Instead of building a GSAlertPanel (the old look), morphs `self` into an
// EauAlertPanel at the ObjC runtime level so it renders with full Eau metrics.
//
// GSAlertPanel and EauAlertPanel have identical ivar layouts (same ivars, same
// types, same order), so object_setClass() is safe — every ivar access resolves
// to the correct offset regardless of which class's method table we dispatch
// through.  The only previous difference was a _isStoppingModal ivar on
// EauAlertPanel, which has been refactored into an associated object
// (eauAlertIsStopping / eauAlertSetStopping) so the instance sizes match.
- (id) eau_initWithoutGModelHelper
{
    /* This method is swizzled onto GSAlertPanel as -_initWithoutGModel, so
       under another theme it has to hand the panel back to GNUstep's own
       builder, which the swizzle parked under -eau_initWithoutGModel. */
    if (!EauThemeIsActive())
    {
        return [self eau_initWithoutGModel];
    }

    // Do NOT call the original GSAlertPanel _initWithoutGModel — we're building
    // an EauAlertPanel from scratch instead.

    // Morph this GSAlertPanel instance into an EauAlertPanel.
    // GSAlertPanel and EauAlertPanel have identical ivar layouts (the old
    // _isStoppingModal ivar was refactored into an associated object), so
    // object_setClass() is safe.
    object_setClass(self, [EauAlertPanel class]);

    // Call EauAlertPanel's initWithContentRect: directly (not init, to avoid ARC
    // self-assignment constraints in non-init-family helper methods).  This
    // initializes the NSPanel part and creates all subviews with Eau metrics
    // from AppearanceMetrics.h.
    //
    // Compute a centered initial frame the same way EauAlertPanel.init does.
    NSScreen *screen = [NSScreen mainScreen];
    CGFloat winW = METRICS_ALERT_MIN_WIDTH;
    CGFloat winH = METRICS_ALERT_MIN_HEIGHT;
    CGFloat screenW = [screen visibleFrame].size.width;
    CGFloat screenH = [screen visibleFrame].size.height;
    CGFloat x = ([screen visibleFrame].origin.x
                 + (screenW - winW) / 2);
    CGFloat y = ([screen visibleFrame].origin.y
                 + (screenH - winH) / 2);

    return [self initWithContentRect: NSMakeRect(x, y, winW, winH)];
}

- (void) dealloc
{
    // NSLog(@"Eau: EauAlertPanel dealloc called for panel: %p", self);
    
    @try {
        [[NSNotificationCenter defaultCenter] removeObserver: self];
        // Stop any pending animations or callbacks
        [self setDefaultButtonCell: nil];
        [self setDelegate: nil];
    } @catch (id ex) {}

    // In ARC, ivars are automatically released when the object is deallocated
    // We don't need to explicitly release them, but we can set them to nil for safety
#if !__has_feature(objc_arc)
    /* Non-ARC builds (the Tests/ unit-test tool links this file directly)
       own the controls through their alloc/init here, so they must be
       released and NSWindow's dealloc must run; under ARC both happen
       implicitly when the ivar is zeroed. */
    [defButton release];
    [altButton release];
    [othButton release];
    [icoButton release];
    [titleField release];
    [messageField release];
    [scroll release];
#endif
    defButton = nil;
    altButton = nil;
    othButton = nil;
    icoButton = nil;
    titleField = nil;
    messageField = nil;
    scroll = nil;
#if !__has_feature(objc_arc)
    [super dealloc];
#endif
    
    // NSLog(@"Eau: EauAlertPanel dealloc cleaning up completed");
    // In ARC, [super dealloc] is NOT called - it happens automatically
}

- (NSButton *) _makeButtonWithRect: (NSRect)rect tag: (NSInteger)tag
{
    NSButton *button = [[NSButton alloc] initWithFrame: rect];
    [button setAutoresizingMask: NSViewMinXMargin | NSViewMaxYMargin];
    [button setButtonType: NSMomentaryPushInButton];
    [button setTitle: @""];
    [button setTarget: self];
    [button setAction: @selector(buttonAction:)];
    [button setTag: tag];
    /* Only the headline is bold; every button, the default one included,
     * uses the same regular metrics font.  The default size (0) would follow
     * per-app font size defaults instead, and an NSUserFontSize of 3 left in
     * many apps' domains made the non-default buttons unreadable while the
     * default button, which named its size, still looked right. */
    [button setFont: METRICS_FONT_SYSTEM_REGULAR_13];
    NSDebugLog(@"Eau: Created button with tag %ld, target: %@, action: %@", tag, [button target], NSStringFromSelector([button action]));
    return button;
}

/* Scrolling copies the visible text by the scroll distance, and only a text
 * area whose edges sit on whole device pixels gets a whole-pixel copy; at a
 * fractional edge cairo resamples the text on every scroll step and it
 * blurs a little more each time.  Whole points are not enough: at a scale
 * factor such as 1.1 a point is not a whole number of pixels.  So the text
 * area is moved inward onto device pixels by shifting the scroll view. */
static void eauSnapScrollTextToDevicePixels(NSScrollView *scroll,
                                           NSView *content)
{
    NSRect frame = [scroll frame];

    /* Where the text area really lands: the border and the scroller are
       laid out by the scroll view itself. */
    NSClipView *clip = [scroll contentView];
    NSRect device = [clip convertRect: [clip bounds] toView: nil];
    NSRect snapped;
    snapped.origin.x = ceil(device.origin.x);
    snapped.origin.y = ceil(device.origin.y);
    snapped.size.width = floor(NSMaxX(device)) - snapped.origin.x;
    snapped.size.height = floor(NSMaxY(device)) - snapped.origin.y;

    /* Device pixels per point; convertSize: would drop the sign of a
       shrink, so the differences are divided by it instead. */
    NSSize scale = [content convertSize: NSMakeSize(1.0, 1.0) toView: nil];
    NSSize move = NSMakeSize((snapped.origin.x - device.origin.x) / scale.width,
                             (snapped.origin.y - device.origin.y) / scale.height);
    NSSize grow = NSMakeSize((snapped.size.width - device.size.width) / scale.width,
                             (snapped.size.height - device.size.height) / scale.height);
    frame.origin.x += move.width;
    frame.origin.y += move.height;
    frame.size.width += grow.width;
    frame.size.height += grow.height;
    [scroll setFrame: frame];
}

/* The frame-to-content conversion depends on the decoration the window
   manager draws.  An alert shown without a modal session at login (the low
   disk space warning of Workspace) can be laid out before the window manager
   has started: the panel is then sized as if it had no titlebar, and once
   the window manager frames the window the titlebar takes its height out of
   the panel, cutting off the bottom with the buttons.  The window reports
   being moved when it is framed, and by then the decoration is known, so the
   panel is laid out again against it.  A modal alert is laid out a second
   time just before it is shown, which hides this. */
- (void) eau_decorationMayHaveChanged: (NSNotification *)note
{
    NSUInteger count = [objc_getAssociatedObject(self, kEAUAlertRelayoutCountKey)
                        unsignedIntegerValue];
    NSRect wanted;

    if ([self contentView] == nil || count >= kEAUAlertMaxRelayouts)
    {
        return;
    }
    wanted = [NSWindow frameRectForContentRect: [[self contentView] frame]
                                     styleMask: [self styleMask]];
    if (fabs(wanted.size.height - [self frame].size.height) < 0.5
        && fabs(wanted.size.width - [self frame].size.width) < 0.5)
    {
        return;
    }
    objc_setAssociatedObject(self, kEAUAlertRelayoutCountKey, @(count + 1),
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [self sizePanelToFit];
}

- (void) sizePanelToFit
{
    // NSLog(@"Eau: sizePanelToFit called");
    @try {
    NSRect bounds;
    NSSize ssize;
    NSSize bsize;
    NSSize wsize = {0.0, 0.0};
    NSScreen *screen;
    NSView *content;
    NSArray *buttons = [self eau_rowButtons];
    NSButton *check = objc_getAssociatedObject(self, kEAUAlertSuppressionKey);
    NSView *accessory = objc_getAssociatedObject(self, kEAUAlertAccessoryKey);
    BOOL hasCheck = useControl(check);
    BOOL hasAccessory = useControl(accessory);
    NSSize csize = NSZeroSize;
    NSSize asize = hasAccessory ? [accessory frame].size : NSZeroSize;
    float rowHeight = 0.0;
    float checkRowHeight = 0.0;  // the checkbox on a row of its own
    float position = 0.0;
    NSUInteger numberOfButtons = [buttons count];
    NSUInteger i;
    BOOL needsScroll;
    BOOL couldNeedScroll;
    NSUInteger mask = [self styleMask];
    float textAreaWidth;
    float buttonRowWidth;
    float titleHeight = 0.0;
    float messageHeight = 0.0;
    
    screen = [self screen];
    if (screen == nil)
        screen = [NSScreen mainScreen];
    
    bounds = [screen frame];
    bounds = [NSWindow contentRectForFrameRect: bounds styleMask: mask];
    ssize = bounds.size;
    ssize.width = METRICS_SIZE_SCALE * ssize.width;
    ssize.height = METRICS_SIZE_SCALE_HEIGHT * ssize.height;
    
    // Count buttons and calculate button area size
    bsize.width = METRICS_BUTTON_MIN_WIDTH;
    bsize.height = METRICS_BUTTON_HEIGHT;
    for (i = 0; i < numberOfButtons; i++)
    {
        /* The fitted size, not the frame: a layout pass before this one
           may have widened a button with a long title. */
        NSSize fitted = [[[buttons objectAtIndex: i] cell] cellSize];
        if (bsize.width < fitted.width)
            bsize.width = fitted.width;
        if (bsize.height < fitted.height)
            bsize.height = fitted.height;
    }
    if (numberOfButtons > 0)
        rowHeight = bsize.height;
    if (hasCheck)
    {
        [check sizeToFit];
        csize = [check frame].size;
    }
    
    /* Every button is drawn as wide as the widest one, so the row only fits if
       the panel is at least as wide as the whole row plus its side margins.
       Measure it before the text, so the text wraps to the final width. */
    buttonRowWidth = 0.0;
    if (numberOfButtons > 0)
    {
        /* Rounded up: the panel width is floored to whole pixels further
           down, and half a pixel less already clips the leftmost button. */
        buttonRowWidth = ceil(2 * METRICS_CONTENT_SIDE_MARGIN
            + numberOfButtons * bsize.width
            + (numberOfButtons - 1) * METRICS_BUTTON_VERT_INTERSPACE);
    }
    /* The accessory view keeps its size, under the text. */
    if (hasAccessory)
        buttonRowWidth = MAX(buttonRowWidth,
            ceil(METRICS_TEXT_LEFT + asize.width + METRICS_CONTENT_SIDE_MARGIN));
    /* The suppression checkbox goes on the button row, under the text and
       left of the buttons, two button gaps away from them, where the panel
       is that wide anyway; otherwise on a row of its own above them rather
       than widen the panel. */
    if (hasCheck)
    {
        CGFloat beside = ceil(METRICS_TEXT_LEFT + csize.width
            + (numberOfButtons > 0
               ? buttonRowWidth - METRICS_CONTENT_SIDE_MARGIN
                 + 2 * METRICS_BUTTON_HORIZ_INTERSPACE
               : METRICS_CONTENT_SIDE_MARGIN));
        if (numberOfButtons == 0 || beside <= MAX(buttonRowWidth, METRICS_ALERT_MIN_WIDTH))
        {
            buttonRowWidth = MAX(buttonRowWidth, beside);
            rowHeight = MAX(rowHeight, csize.height);
        }
        else
        {
            checkRowHeight = csize.height + METRICS_BUTTON_VERT_INTERSPACE;
            buttonRowWidth = MAX(buttonRowWidth,
                ceil(METRICS_TEXT_LEFT + csize.width + METRICS_CONTENT_SIDE_MARGIN));
        }
    }

    // Start with minimum width, widened to whatever the buttons need
    wsize.width = METRICS_ALERT_MIN_WIDTH;
    if (wsize.width < buttonRowWidth)
        wsize.width = buttonRowWidth;
    textAreaWidth = wsize.width - METRICS_TEXT_LEFT - METRICS_CONTENT_SIDE_MARGIN;
    
    // Calculate title size
    if (useControl(titleField))
    {
        NSRect rect = [titleField frame];
        // Constrain title to available width and let it wrap if needed
        NSSize titleSize = [[titleField attributedStringValue]
                            boundingRectWithSize: NSMakeSize(textAreaWidth, 1e6)
                            options: NSStringDrawingUsesLineFragmentOrigin].size;
        titleHeight = titleSize.height;
        rect.size = titleSize;
        [titleField setFrame: rect];
    }
    
    // Message field sizing with word wrap
    needsScroll = NO;
    couldNeedScroll = useControl(messageField);
    if (couldNeedScroll)
    {
        NSRect rect = [messageField frame];
        // Calculate message size with wrapping
        NSSize msgSize = [[messageField attributedStringValue]
                          boundingRectWithSize: NSMakeSize(textAreaWidth, 1e6)
                          options: NSStringDrawingUsesLineFragmentOrigin].size;
        messageHeight = msgSize.height;
        rect.size = msgSize;
        [messageField setFrame: rect];
    }
    
    // Calculate total height needed
    // Top margin + title + gap + message + gap to buttons + buttons + bottom margin
    float textContentHeight = METRICS_CONTENT_TOP_MARGIN + titleHeight;
    if (messageHeight > 0)
    {
        textContentHeight += METRICS_TITLE_MESSAGE_GAP + messageHeight;
    }
    if (hasAccessory)
    {
        textContentHeight += METRICS_TITLE_MESSAGE_GAP + asize.height;
    }
    textContentHeight += METRICS_CONTENT_BOTTOM_MARGIN;
    
    if (rowHeight > 0)
    {
        textContentHeight += rowHeight + checkRowHeight + METRICS_CONTENT_BOTTOM_MARGIN;
    }
    
    // Ensure icon has enough space (icon height + margins)
    float iconContentHeight = METRICS_ICON_TOP + METRICS_ICON_SIDE + METRICS_CONTENT_BOTTOM_MARGIN;
    if (rowHeight > 0)
    {
        iconContentHeight += rowHeight + checkRowHeight + METRICS_CONTENT_BOTTOM_MARGIN;
    }
    
    wsize.height = (textContentHeight > iconContentHeight) ? textContentHeight : iconContentHeight;
    
    // Resize window if message is too long
    if (ssize.height < wsize.height)
    {
        wsize.height = ssize.height;
        needsScroll = couldNeedScroll;
    }
    else if (wsize.height < METRICS_ALERT_MIN_HEIGHT)
    {
        wsize.height = METRICS_ALERT_MIN_HEIGHT;
    }
    
    if (needsScroll)
        wsize.width += [NSScroller scrollerWidth] + 4.0;
    
    if (ssize.width < wsize.width)
        wsize.width = ssize.width;
    if (wsize.width < METRICS_ALERT_MIN_WIDTH)
        wsize.width = METRICS_ALERT_MIN_WIDTH;
    /* The share-of-screen cap must never cut a button off. */
    if (wsize.width < buttonRowWidth)
        wsize.width = buttonRowWidth;

    /* Whole pixels only (the height cap is a fraction of the screen):
       scrolling copies the visible text, and at a fractional offset cairo
       resamples it, so the text blurs a little more with every scroll step. */
    wsize.width = floor(wsize.width);
    wsize.height = floor(wsize.height);

    bounds = NSMakeRect(0, 0, wsize.width, wsize.height);
    bounds = [NSWindow frameRectForContentRect: bounds styleMask: mask];
    [self setMaxSize: bounds.size];
    [self setMinSize: bounds.size];
    [self setContentSize: wsize];
    content = [self contentView];
    bounds = [content bounds];
    
    // Place icon at top left
    if (useControl(icoButton))
    {
        NSRect iconRect = NSMakeRect(METRICS_ICON_LEFT,
                                      bounds.size.height - METRICS_ICON_TOP - METRICS_ICON_SIDE,
                                      METRICS_ICON_SIDE, METRICS_ICON_SIDE);
        [icoButton setFrame: iconRect];
    }
    
    // Place buttons at bottom right
    if (numberOfButtons > 0)
    {
        CGFloat widths[numberOfButtons];

        rowButtonWidths(buttons, bsize.width, widths);
        position = bounds.origin.x + bounds.size.width - METRICS_CONTENT_SIDE_MARGIN;
        for (i = 0; i < numberOfButtons; i++)
        {
            NSRect rect;
            position -= widths[i];
            rect.origin.x = position;
            rect.origin.y = bounds.origin.y + METRICS_CONTENT_BOTTOM_MARGIN
                + floor((rowHeight - bsize.height) / 2);
            rect.size.width = widths[i];
            rect.size.height = bsize.height;
            [[buttons objectAtIndex: i] setFrame: rect];
            position -= METRICS_BUTTON_VERT_INTERSPACE;
        }
    }
    if (hasCheck)
    {
        CGFloat y = checkRowHeight > 0
            ? rowHeight + METRICS_BUTTON_VERT_INTERSPACE
            : floor((rowHeight - csize.height) / 2);
        [check setFrame: NSMakeRect(METRICS_TEXT_LEFT,
            bounds.origin.y + METRICS_CONTENT_BOTTOM_MARGIN + y,
            csize.width, csize.height)];
    }
    
    // Calculate vertical positions for title and message
    float buttonAreaHeight = (rowHeight > 0)
        ? (METRICS_CONTENT_BOTTOM_MARGIN + rowHeight + checkRowHeight) : 0;
    /* A scrolled message takes the space left above the accessory view. */
    float accessoryAreaHeight = hasAccessory ? asize.height + METRICS_TITLE_MESSAGE_GAP : 0;
    
    // Place title at top, left-aligned with TextLeft
    float currentY = bounds.size.height - METRICS_CONTENT_TOP_MARGIN;
    if (useControl(titleField))
    {
        NSRect trect = [titleField frame];
        trect.origin.x = METRICS_TEXT_LEFT;
        trect.size.width = bounds.size.width - METRICS_TEXT_LEFT - METRICS_CONTENT_SIDE_MARGIN;
        currentY -= trect.size.height;
        trect.origin.y = currentY;
        [titleField setFrame: trect];
    }
    
    // Place message below title, same left alignment
    if (useControl(messageField))
    {
        NSRect mrect = [messageField frame];
        
        if (needsScroll)
        {
            NSRect srect;
            float width;
            
            srect.origin.x = METRICS_TEXT_LEFT;
            srect.origin.y = buttonAreaHeight + METRICS_CONTENT_BOTTOM_MARGIN
                + accessoryAreaHeight;
            srect.size.width = bounds.size.width - METRICS_TEXT_LEFT - METRICS_CONTENT_SIDE_MARGIN;
            srect.size.height = currentY - METRICS_TITLE_MESSAGE_GAP - srect.origin.y;
            [scroll setFrame: srect];
            
            if (!useControl(scroll))
                [content addSubview: scroll];
            
            /* Clear the clip view's document pointer FIRST: NSClipView
               setDocumentView: early-returns when handed the same pointer,
               so re-attaching after removeFromSuperview would be a silent
               no-op and leave the scrolled variant empty on the second
               sizePanelToFit pass (runModal always lays out twice). */
            if ([scroll documentView] != nil)
                [scroll setDocumentView: nil];
            width = [NSScrollView contentSizeForFrameSize: srect.size
                                    hasHorizontalScroller: NO
                                      hasVerticalScroller: YES
                                               borderType: [scroll borderType]].width;
            mrect.origin = NSZeroPoint;
            /* Fill the clip content width rather than hugging the longest
               line, so the scrolled variant reads as a proper text area;
               only the height comes from the measurement. */
            mrect.size.width = width;
            mrect.size.height =
                [[messageField attributedStringValue]
                 boundingRectWithSize: NSMakeSize(width, 1e6)
                 options: NSStringDrawingUsesLineFragmentOrigin].size.height;
            [messageField setFrame: mrect];
            [scroll setDocumentView: messageField];
            /* After the document is in: attaching it lays the scroll view
               out again. */
            eauSnapScrollTextToDevicePixels(scroll, content);
        }
        else
        {
            currentY -= METRICS_TITLE_MESSAGE_GAP;
            mrect.origin.x = METRICS_TEXT_LEFT;
            mrect.size.width = bounds.size.width - METRICS_TEXT_LEFT - METRICS_CONTENT_SIDE_MARGIN;
            currentY -= mrect.size.height;
            mrect.origin.y = currentY;
            [messageField setFrame: mrect];
        }
    }
    else if (useControl(scroll))
    {
        [scroll removeFromSuperview];
    }

    /* The accessory view follows the text, or sits at the bottom of the
       space a scrolled message leaves.  An accessory view the caller moved
       after -[NSAlert layout] stays where it was put: the panel is laid
       out again before it is shown. */
    NSValue *placed = objc_getAssociatedObject(self, kEAUAlertAccessoryPlacedKey);
    if (hasAccessory && (placed == nil || NSEqualRects([placed rectValue], [accessory frame])))
    {
        NSRect arect;
        arect.size = asize;
        arect.origin.x = METRICS_TEXT_LEFT;
        if (needsScroll)
            arect.origin.y = buttonAreaHeight + METRICS_CONTENT_BOTTOM_MARGIN;
        else
            arect.origin.y = currentY - METRICS_TITLE_MESSAGE_GAP - asize.height;
        [accessory setFrame: arect];
        objc_setAssociatedObject(self, kEAUAlertAccessoryPlacedKey,
                                 [NSValue valueWithRect: arect],
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    
    isGreen = NO;
    // NSLog(@"Eau: sizePanelToFit displaying content");
    [content display];
    // NSLog(@"Eau: sizePanelToFit completed successfully");
    }
    @catch (NSException *exception) {
        NSLog(@"Eau: EXCEPTION in sizePanelToFit: %@", exception);
        // NSLog(@"Eau: Exception reason: %@", [exception reason]);
        // NSLog(@"Eau: Exception stack: %@", [exception callStackSymbols]);
    }
}

- (void) buttonAction: (id)sender
{
    BOOL stopping = eauAlertIsStopping(self);
    // NSLog(@"Eau: buttonAction called, sender: %@, stopping: %d", sender, stopping);
    if (sender == nil)
    {
        NSLog(@"Eau: WARNING - buttonAction called with nil sender");
        return;
    }

    // Prevent re-entrant calls while stopping modal
    if (stopping)
    {
        NSLog(@"Eau: WARNING - buttonAction called while already stopping modal, ignoring");
        return;
    }

    NSInteger tag = [sender tag];
    // NSLog(@"Eau: buttonAction tag: %ld", tag);
    if (![self isActivePanel])
    {
        NSLog(@"Eau: WARNING - buttonAction called when not in modal loop");
        return;
    }

    result = tag;
    eauAlertSetStopping(self, YES);

    // NSLog(@"Eau: buttonAction will stop modal with result: %ld", result);

    // Defer stopping the modal to the next run loop pass, after the event
    // that led here has been handled.  A run loop performer, not a timer: the
    // run loop fires only one due timer per pass, so with other timers due (a
    // busy application, a loaded computer) a timer could be left for the pass
    // in which the modal loop waits for its next event without a time limit,
    // and the alert stayed up after the click.  Performers all run at the
    // start of the very next pass, which the modal session makes while it
    // still looks at its state.
    // NSEventTrackingRunLoopMode must be included: only the scrolled variant
    // has a live scroller, and a stop requested while its thumb is being
    // dragged would otherwise wait until that tracking loop ends - which, in
    // an app that hangs mid-drag, is forever, leaving the dialog uncloseable.
    [[NSRunLoop currentRunLoop] performSelector: @selector(_stopModalDeferred)
                                         target: self
                                       argument: nil
                                          order: 0
                                          modes: [NSArray arrayWithObjects:
                                                   NSDefaultRunLoopMode,
                                                   NSModalPanelRunLoopMode,
                                                   NSEventTrackingRunLoopMode,
                                                   nil]];

    // NSLog(@"Eau: buttonAction scheduled deferred modal stop");
}

- (void) _stopModalDeferred
{
    // Ensure we check isActivePanel to avoid stopping a context we don't own anymore
    if ([self isActivePanel] || [NSApp modalWindow] == self) {
        // NSLog(@"Eau: _stopModalDeferred executing for result: %ld", result);
        [NSApp stopModalWithCode: result];
        // The modal loop only looks at its state again once it has an event.
        // A button pressed from code rather than by an event (a test driver,
        // assistive software) leaves it waiting for one.
        [NSApp postEvent: [NSEvent otherEventWithType: NSApplicationDefined
                                             location: NSZeroPoint
                                        modifierFlags: 0
                                            timestamp: 0
                                         windowNumber: 0
                                              context: nil
                                              subtype: 0
                                                data1: 0
                                                data2: 0]
                 atStart: NO];
    } else {
        // NSLog(@"Eau: _stopModalDeferred skipped - panel no longer active");
    }
    eauAlertSetStopping(self, NO);
}

- (NSInteger) result
{
    return result;
}

- (NSButton *) defaultButton
{
    return defButton;
}

- (BOOL) isActivePanel
{
    return [NSApp modalWindow] == self;
}

/* The titlebar close button must always be able to dismiss the dialog,
 * including the scrolled long-text variant while a wedged app is stuck in
 * scroller event tracking: ending the modal session here does not depend on
 * the WillClose observer or on buttonAction having been reached. */
- (BOOL) windowShouldClose: (id)sender
{
    @try {
        if ([NSApp modalWindow] == self)
            [NSApp abortModal];
    }
    @catch (id ex) {}
    return YES;
}

- (NSInteger) runModal
{
    /* Print the full dialog text (title and message) so CI logs show exactly
     * why a modal alert is up; the test suite treats an unhandled modal as a
     * failure, so the reason must be greppable from the log. */
    {
        NSString *ttl = titleField ? [titleField stringValue] : @"";
        NSString *msg = messageField ? [messageField stringValue] : @"";
        NSLog(@"Eau: EauAlertPanel runModal — title=\"%@\" message=\"%@\"", ttl, msg);
    }
    
    /* No beep here: GershwinBehaviors sounds every alert once, when its
     * modal session starts or its sheet is shown. */

    @try {
        // Bail out if no text was set (initialized but unused panel).
        // GershwinBehaviors suppresses empty NSAlerts, but the legacy
        // NSRunAlertPanel family calls this method directly, so the panel
        // has to guard itself as well.
        NSString *title = titleField ? [[titleField stringValue] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]] : @"";
        NSString *msg = messageField ? [[messageField stringValue] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]] : @"";
        if (([title length] == 0) && ([msg length] == 0))
          {
            NSLog(@"Eau: EauAlertPanel runModal suppressed — title and message are empty/whitespace (probably a bug in the application)");
            return NSAlertErrorReturn;
          }

        if (isGreen)
        {
            // NSLog(@"Eau: EauAlertPanel calling sizePanelToFit");
            [self sizePanelToFit];
            // NSLog(@"Eau: EauAlertPanel sizePanelToFit completed");
        }
    
        // NSLog(@"[EauTrace] EauAlertPanel runModal: BEFORE center frame=%@ OSorigin=(%.0f,%.0f) size=(%.0f,%.0f)",
        //       NSStringFromRect([self frame]),
        //       [self frame].origin.x, [self frame].origin.y,
        //       [self frame].size.width, [self frame].size.height);
    
    // Float above all other windows (alert takes priority)
    [self setLevel: NSScreenSaverWindowLevel];

    /* An alert about to become a sheet is shown by its modal session, in
     * place; centering and raising it here would flash it up mid-screen. */
    if (!EauAlertWillRunAsSheet(self))
    {
        // Ensure we're the key window and can handle events
        [self center];

        // Raise the window to ensure it gets input focus
        [NSApp activateIgnoringOtherApps: YES];
        [self orderFrontRegardless];
        [self makeKeyAndOrderFront: self];
    }

    // Make sure the default button has focus for Enter key handling
    if (useControl(defButton))
    {
        [self makeFirstResponder: defButton];
    }
    
    NSDebugLog(@"Eau: runModal - window is key: %d", [self isKeyWindow]);
    NSDebugLog(@"Eau: runModal - first responder: %@", [self firstResponder]);
    
    // NSLog(@"Eau: About to call runModalForWindow");
    __block id closeObs = [[NSNotificationCenter defaultCenter]
      addObserverForName: NSWindowWillCloseNotification
      object: self queue: nil usingBlock: ^(NSNotification *note) {
        /* The close button must end the modal session even if the app is
         * wedged; never let an exception here leave the dialog up. */
        @try {
          [NSApp abortModal];
        } @catch (id ex) {}
      }];
    result = [NSApp runModalForWindow: self];
    [[NSNotificationCenter defaultCenter] removeObserver: closeObs];
    // NSLog(@"Eau: runModalForWindow returned with result: %ld", result);
    [self orderOut: self];
    // NSLog(@"Eau: EauAlertPanel runModal completed");
    return result;
    }
    @catch (NSException *exception) {
        NSLog(@"Eau: EXCEPTION in EauAlertPanel runModal: %@", exception);
        // NSLog(@"Eau: Exception reason: %@", [exception reason]);
        // NSLog(@"Eau: Exception stack: %@", [exception callStackSymbols]);
        return NSAlertErrorReturn;
    }
}

/* The panel's keyboard handling (Return/Space/Esc, Tab and arrow focus
 * cycling, Cmd-C) stays here rather than in GershwinBehaviors: it is made of
 * overrides on this NSPanel subclass driven by its own button ivars, and
 * GSAlertPanel instances are morphed into this class, so a behavior-bundle
 * swizzle on GSAlertPanel would never see them.
 * TODO: Upstream to GNUstep - GSAlertPanel should map Esc to a Cancel button
 * and cycle focus between its buttons itself. */
- (void) keyDown: (NSEvent *)event
{
    NSString *chars = [event characters];
    NSDebugLog(@"Eau: keyDown received: '%@'", chars);
    if ([chars length] > 0)
    {
        unichar keyChar = [chars characterAtIndex: 0];
    
    // Handle Enter/Return for default button
    if (keyChar == '\r' && useControl(defButton))
    {
        NSDebugLog(@"Eau: keyDown Enter pressed, clicking default button");
        [self buttonAction: defButton];
        return;
    }
    
    // A focused button clicks itself on Space before the event gets here, so
    // Space only reaches the panel when no button has the keyboard focus.
    if (keyChar == ' ')
    {
        if (useControl(defButton))
        {
            [self buttonAction: defButton];
        }
        return;
    }
    
    // Handle Escape for Cancel button
    if (keyChar == 0x1B && useControl(altButton) && [[altButton title] isEqualToString: @"Cancel"])
    {
        [self buttonAction: altButton];
        return;
    }
    
    // Handle Tab to cycle through buttons
    if (keyChar == '\t')
    {
        NSView *current = (NSView *)[self firstResponder];
        NSView *next = [current nextKeyView];
        if (next != nil)
        {
            [self makeFirstResponder: next];
        }
        else if (useControl(defButton))
        {
            [self makeFirstResponder: defButton];
        }
        return;
    }
    
    // Handle Shift-Tab to cycle backwards
    if (([event modifierFlags] & NSShiftKeyMask) && keyChar == '\t')
    {
        NSView *current = (NSView *)[self firstResponder];
        NSView *prev = [current previousKeyView];
        if (prev != nil)
        {
            [self makeFirstResponder: prev];
        }
        else if (useControl(othButton))
        {
            [self makeFirstResponder: othButton];
        }
        else if (useControl(altButton))
        {
            [self makeFirstResponder: altButton];
        }
        else if (useControl(defButton))
        {
            [self makeFirstResponder: defButton];
        }
        return;
    }
    
    // Handle Right Arrow to cycle forward through buttons
    if (keyChar == NSRightArrowFunctionKey && (([event modifierFlags] & (NSShiftKeyMask | NSCommandKeyMask | NSAlternateKeyMask | NSControlKeyMask)) == 0))
    {
        NSView *current = (NSView *)[self firstResponder];
        if (current == defButton)
        {
            if (useControl(altButton))
                [self makeFirstResponder: altButton];
            else if (useControl(othButton))
                [self makeFirstResponder: othButton];
        }
        else if (current == altButton)
        {
            if (useControl(othButton))
                [self makeFirstResponder: othButton];
            else
                [self makeFirstResponder: defButton];
        }
        else if (current == othButton)
        {
            [self makeFirstResponder: defButton];
        }
        return;
    }
    
    // Handle Left Arrow to cycle backward through buttons
    if (keyChar == NSLeftArrowFunctionKey && (([event modifierFlags] & (NSShiftKeyMask | NSCommandKeyMask | NSAlternateKeyMask | NSControlKeyMask)) == 0))
    {
        NSView *current = (NSView *)[self firstResponder];
        if (current == defButton)
        {
            if (useControl(othButton))
                [self makeFirstResponder: othButton];
            else if (useControl(altButton))
                [self makeFirstResponder: altButton];
        }
        else if (current == altButton)
        {
            [self makeFirstResponder: defButton];
        }
        else if (current == othButton)
        {
            if (useControl(altButton))
                [self makeFirstResponder: altButton];
            else if (useControl(defButton))
                [self makeFirstResponder: defButton];
        }
        return;
    }
    }
    
    [super keyDown: event];
}

- (void) copyAllTextToPasteboard
{
    NSMutableArray *parts = [NSMutableArray array];
    NSString *winTitle = [self title];
    if ([winTitle length] > 0)
    {
        [parts addObject: winTitle];
    }
    if (useControl(titleField))
    {
        NSString *t = [titleField stringValue];
        if ([t length] > 0)
        {
            [parts addObject: t];
        }
    }
    if (useControl(messageField))
    {
        NSString *m = [messageField stringValue];
        if ([m length] > 0)
        {
            [parts addObject: m];
        }
    }
    NSMutableArray *btnLabels = [NSMutableArray array];
    if (useControl(defButton))
    {
        [btnLabels addObject: [defButton title]];
    }
    if (useControl(altButton))
    {
        [btnLabels addObject: [altButton title]];
    }
    if (useControl(othButton))
    {
        [btnLabels addObject: [othButton title]];
    }
    if ([btnLabels count] > 0)
    {
        [parts addObject: [btnLabels componentsJoinedByString: @"    "]];
    }
    if ([parts count] == 0)
    {
        return;
    }
    NSString *summary = [parts componentsJoinedByString: @"\n"];
    NSPasteboard *pb = [NSPasteboard generalPasteboard];
    [pb declareTypes: [NSArray arrayWithObject: NSPasteboardTypeString]
               owner: nil];
    [pb setString: summary forType: NSPasteboardTypeString];
    NSDebugLog(@"Eau: Copied dialog text to pasteboard: %@", summary);
}

- (BOOL) performKeyEquivalent: (NSEvent *)event
{
    NSString *chars = [event characters];
    NSUInteger modifiers = [event modifierFlags] & NSDeviceIndependentModifierFlagsMask;
    // NSLog(@"Eau: performKeyEquivalent received: '%@', modifiers: %lu, isActivePanel: %d", chars, (unsigned long)modifiers, [self isActivePanel]);

    // During modal operation, intercept ALL keyboard events to prevent app shortcuts
    if ([self isActivePanel])
    {
        // Handle Cmd-C (Alt-C on GNUstep) to copy all dialog text to clipboard
        if ((modifiers & NSCommandKeyMask) && [chars caseInsensitiveCompare: @"c"] == NSOrderedSame)
        {
            // NSLog(@"Eau: performKeyEquivalent Cmd-C pressed, copying dialog text");
            [self copyAllTextToPasteboard];
            return YES;
        }

        // Handle Return/Enter for default button
        if ([chars isEqualToString: @"\r"] && useControl(defButton))
        {
            // NSLog(@"Eau: performKeyEquivalent Enter pressed, clicking default button");
            [self buttonAction: defButton];
            return YES;
        }

        // Handle Escape for cancel button
        if ([chars isEqualToString: @"\e"] && useControl(altButton) && [[altButton title] isEqualToString: @"Cancel"])
        {
            // NSLog(@"Eau: performKeyEquivalent Escape pressed, clicking cancel button");
            [self buttonAction: altButton];
            return YES;
        }

        /* Then the buttons' own key equivalents (Escape for Cancel,
         * Command-D for Don't Save) and the dialog keys GershwinBehaviors
         * adds to every window.  Without them Escape reached NSWindow's
         * -keyDown:, which aborts the modal session: an app that only checks
         * for Save and Cancel then closed the document unsaved.  Anything
         * left (Tab, arrow keys) still goes on to keyDown:. */
        return [super performKeyEquivalent: event];
    }

    return [super performKeyEquivalent: event];
}

- (void) sendEvent: (NSEvent *)event
{
    if ([event type] == NSKeyDown)
    {
        NSString *chars = [event characters];
        // NSLog(@"Eau: sendEvent received keyDown: '%@', isActivePanel: %d", chars, [self isActivePanel]);
        
        // CRITICAL: During modal operation, try performKeyEquivalent FIRST
        // This ensures keyboard events are handled by the dialog, not the app
        if ([self isActivePanel])
        {
            if ([self performKeyEquivalent: event])
            {
                // NSLog(@"Eau: Event consumed by performKeyEquivalent, not propagating to app");
                return;  // Event was handled, DO NOT call super or keyDown
            }
        }
        
        // Always handle keyboard events ourselves - prevent app shortcuts from stealing them
        if ([chars length] > 0)
        {
            unichar keyChar = [chars characterAtIndex: 0];
            
            // Handle Return/Enter for default button
            if (keyChar == '\r' && useControl(defButton))
            {
                // NSLog(@"Eau: sendEvent Enter pressed, clicking default button");
                [self buttonAction: defButton];
                return;  // Don't call super - we handled it
            }
            
            // Handle Escape for cancel button
            if (keyChar == 0x1B && useControl(altButton) && [[altButton title] isEqualToString: @"Cancel"])
            {
                // NSLog(@"Eau: sendEvent Escape pressed, clicking cancel button");
                [self buttonAction: altButton];
                return;  // Don't call super - we handled it
            }
        }
    }
    [super sendEvent: event];
}

/* Ensure the window is centered right before it is ordered front.
   This prevents a visual flash where the X window would otherwise be
   created at the OS (0,0) position (near bottom-left of the screen)
   before being moved to the correct center position by -center. */
- (void) orderFrontRegardless
{
    /* Non-modal alert: print its text so CI logs show why it appeared. */
    {
        NSString *ttl = titleField ? [titleField stringValue] : @"";
        NSString *msg = messageField ? [messageField stringValue] : @"";
        NSLog(@"Eau: EauAlertPanel shown non-modally — title=\"%@\" message=\"%@\"", ttl, msg);
    }
    /* A modal session raises its panel with this; one attached as a sheet
     * stays where GershwinBehaviors placed it. */
    if ([self sheetParent] == nil)
      [self center];
    [super orderFrontRegardless];
}

- (BOOL) canBecomeKeyWindow
{
    return YES;
}

- (BOOL) canBecomeMainWindow
{
    return YES;
}

/* GSExceptionPanel calls setUserInfo: on the panel after morphing it to
   EauAlertPanel via object_setClass().  Store the userInfo via an
   associated object to avoid adding an ivar. */
static const void *kEAUUserInfoKey = &kEAUUserInfoKey;

- (void) setUserInfo: (NSDictionary *)userInfo
{
    objc_setAssociatedObject(self, kEAUUserInfoKey, userInfo,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (id) userInfo
{
    return objc_getAssociatedObject(self, kEAUUserInfoKey);
}

/* GSExceptionPanel calls userInfoPanel on the morphed panel to order it out. */
- (id) userInfoPanel
{
    return self;
}

- (void) setTitleBar: (NSString *)titleBar
                icon: (NSImage *)icon
               title: (NSString *)title
             message: (NSString *)message
{
    // NSLog(@"Eau: setTitleBar called with title='%@', message='%@'", title, message);
    @try {
    NSView *content = [self contentView];
    if (content == nil)
    {
        NSLog(@"Eau: WARNING - contentView is nil");
        return;
    }
    
    // NSLog(@"Eau: Setting window title");
    if (titleBar != nil)
        [self setTitle: titleBar];
    
    // NSLog(@"Eau: Setting icon");
    [icoButton setTitle: @""];   // Guard: never show the default "Button" text
    [icoButton setImagePosition: NSImageOnly];
    if (icon != nil)
        [icoButton setImage: icon];
    
    if (title == nil)
        title = titleBar;
    
    // NSLog(@"Eau: Setting title field");
    setControl(content, titleField, title);
    
    // NSLog(@"Eau: Handling scroll view");
    if (useControl(scroll))
    {
        [scroll setDocumentView: nil];
        [scroll removeFromSuperview];
        [messageField removeFromSuperview];
    }
    
    // NSLog(@"Eau: Setting message field");
    setControl(content, messageField, message);
    
    // Always use left alignment for consistent appearance
    [messageField setAlignment: NSLeftTextAlignment];
    
    // NSLog(@"Eau: setTitleBar completed successfully");
    }
    @catch (NSException *exception) {
        NSLog(@"Eau: EXCEPTION in setTitleBar: %@", exception);
        // NSLog(@"Eau: Exception reason: %@", [exception reason]);
        // NSLog(@"Eau: Exception stack: %@", [exception callStackSymbols]);
    }
}

- (void) setTitleBar: (NSString *)titleBar
                icon: (NSImage *)icon
               title: (NSString *)title
             message: (NSString *)message
                 def: (NSString *)defaultButton
                 alt: (NSString *)alternateButton
               other: (NSString *)otherButton
{
    NSView *content = [self contentView];
    
    [self setTitleBar: titleBar icon: icon title: title message: message];
    setControl(content, defButton, defaultButton);
    setControl(content, altButton, alternateButton);
    setControl(content, othButton, otherButton);
    
    if (useControl(defButton))
    {
        [self makeFirstResponder: defButton];
        // Set the default button cell to enable blue pulsing animation
        [self setDefaultButtonCell: [defButton cell]];
    }
    else
        [self makeFirstResponder: self];
    
    if (useControl(altButton))
        setKeyEquivalent(altButton);
    if (useControl(othButton))
        setKeyEquivalent(othButton);
    
    // Set up key view chain
    {
        BOOL ud = useControl(defButton);
        BOOL ua = useControl(altButton);
        BOOL uo = useControl(othButton);
        
        if (ud)
        {
            if (uo)
                [defButton setNextKeyView: othButton];
            else if (ua)
                [defButton setNextKeyView: altButton];
            else
            {
                [defButton setPreviousKeyView: nil];
                [defButton setNextKeyView: nil];
            }
        }
        
        if (uo)
        {
            if (ua)
                [othButton setNextKeyView: altButton];
            else if (ud)
                [othButton setNextKeyView: defButton];
            else
            {
                [othButton setPreviousKeyView: nil];
                [othButton setNextKeyView: nil];
            }
        }
        
        if (ua)
        {
            if (ud)
                [altButton setNextKeyView: defButton];
            else if (uo)
                [altButton setNextKeyView: othButton];
            else
            {
                [altButton setPreviousKeyView: nil];
                [altButton setNextKeyView: nil];
            }
        }
    }
    
    [self sizePanelToFit];
    isGreen = YES;
    result = NSAlertErrorReturn;
}

- (void) setButtons: (NSArray *)buttons
{
    // NSLog(@"Eau: setButtons called with %lu buttons", (unsigned long)[buttons count]);
    @try {
    NSView *content = [self contentView];
    if (content == nil)
    {
        NSLog(@"Eau: WARNING - contentView is nil in setButtons");
        return;
    }
    NSUInteger count = [buttons count];
    
    // NSLog(@"Eau: Setting button 0");
    setButton(content, defButton, count > 0 ? [buttons objectAtIndex: 0] : nil);
    // NSLog(@"Eau: Setting button 1");
    setButton(content, altButton, count > 1 ? [buttons objectAtIndex: 1] : nil);
    // NSLog(@"Eau: Setting button 2");
    setButton(content, othButton, count > 2 ? [buttons objectAtIndex: 2] : nil);

    /* An NSAlert may have any number of buttons; the ones after the third
       are shown by buttons of the same kind, kept beside the ivars. */
    NSMutableArray *more = objc_getAssociatedObject(self, kEAUAlertMoreButtonsKey);
    [more makeObjectsPerformSelector: @selector(removeFromSuperview)];
    more = nil;
    if (count > 3)
    {
        more = [NSMutableArray arrayWithCapacity: count - 3];
        for (NSUInteger i = 3; i < count; i++)
        {
            NSButton *button = [self _makeButtonWithRect: NSZeroRect
                                                     tag: NSAlertFirstButtonReturn + i];
            setButton(content, button, [buttons objectAtIndex: i]);
            [more addObject: button];
#if !__has_feature(objc_arc)
            [button release];
#endif
        }
    }
    objc_setAssociatedObject(self, kEAUAlertMoreButtonsKey, more,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    
    // NSLog(@"Eau: Setting up first responder");
    if (useControl(defButton))
    {
        [self makeFirstResponder: defButton];
        // Set the default button cell to enable blue pulsing animation
        [self setDefaultButtonCell: [defButton cell]];
    }
    else
        [self makeFirstResponder: self];
    
    // NSLog(@"Eau: Setting up key view chain");
    if (count > 2)
    {
        [defButton setNextKeyView: othButton];
        [othButton setNextKeyView: altButton];
        [altButton setNextKeyView: defButton];
    }
    else if (count > 1)
    {
        [defButton setNextKeyView: altButton];
        [altButton setNextKeyView: defButton];
    }
    else if (count > 0)
    {
        [defButton setPreviousKeyView: nil];
        [defButton setNextKeyView: nil];
    }
    /* With more buttons Tab goes through all of them, left to right. */
    if (count > 3)
    {
        NSArray *row = [self eau_rowButtons];
        for (NSUInteger i = [row count] - 1; i > 0; i--)
            [[row objectAtIndex: i] setNextKeyView: [row objectAtIndex: i - 1]];
        [defButton setNextKeyView: [row lastObject]];
    }
    /* After the first button, Tab goes to the controls of the accessory
       view and to the checkbox, then on to the other buttons. */
    if (count > 0)
    {
        NSMutableArray *views = [NSMutableArray array];
        NSView *after = [defButton nextKeyView];
        NSView *last = defButton;
        NSView *accessory = objc_getAssociatedObject(self, kEAUAlertAccessoryKey);
        NSButton *check = objc_getAssociatedObject(self, kEAUAlertSuppressionKey);

        if (accessory != nil)
            eau_addKeyViews(accessory, views);
        if (check != nil)
            [views addObject: check];
        for (NSView *view in views)
        {
            [last setNextKeyView: view];
            last = view;
        }
        if (last != defButton)
            [last setNextKeyView: after != nil ? after : (NSView *)defButton];
    }
    
    // NSLog(@"Eau: Calling sizePanelToFit from setButtons");
    [self sizePanelToFit];
    // NSLog(@"Eau: sizePanelToFit completed from setButtons");
    isGreen = YES;
    result = NSAlertErrorReturn;
    // NSLog(@"Eau: setButtons completed successfully");
    }
    @catch (NSException *exception) {
        NSLog(@"Eau: EXCEPTION in setButtons: %@", exception);
        // NSLog(@"Eau: Exception reason: %@", [exception reason]);
        // NSLog(@"Eau: Exception stack: %@", [exception callStackSymbols]);
    }
}

/* The buttons shown in the row, in the order of the alert's buttons: the
   first one is rightmost. */
- (NSArray *) eau_rowButtons
{
    NSMutableArray *row = [NSMutableArray arrayWithCapacity: 3];

    if (useControl(defButton))
        [row addObject: defButton];
    if (useControl(altButton))
        [row addObject: altButton];
    if (useControl(othButton))
        [row addObject: othButton];
    for (NSButton *button in objc_getAssociatedObject(self, kEAUAlertMoreButtonsKey))
    {
        if (useControl(button))
            [row addObject: button];
    }
    return row;
}

- (void) setAccessoryView: (NSView *)view suppressionButton: (NSButton *)button
{
    NSView *content = [self contentView];
    NSView *oldView = objc_getAssociatedObject(self, kEAUAlertAccessoryKey);
    NSButton *oldButton = objc_getAssociatedObject(self, kEAUAlertSuppressionKey);

    if (oldView != view)
        [oldView removeFromSuperview];
    if (oldButton != button)
        [oldButton removeFromSuperview];
    objc_setAssociatedObject(self, kEAUAlertAccessoryKey, view,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(self, kEAUAlertAccessoryPlacedKey, nil,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(self, kEAUAlertSuppressionKey, button,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (view != nil && [view superview] != content)
        [content addSubview: view];
    if (button != nil && [button superview] != content)
    {
        [button setFont: METRICS_FONT_SYSTEM_REGULAR_11];
        [content addSubview: button];
    }
}

@end

#pragma mark - Helper Functions

/* Adds the views in view that take the keyboard, in the order of the
   subviews, to views. */
static void eau_addKeyViews(NSView *view, NSMutableArray *views)
{
    if ([view acceptsFirstResponder])
    {
        [views addObject: view];
        return;
    }
    for (NSView *sub in [view subviews])
        eau_addKeyViews(sub, views);
}

/* The width of each button of the row: all as wide as the widest one,
   unless a title would come closer than METRICS_BUTTON_TITLE_MIN_MARGIN to
   its button's edges, as a long translation does. Then the buttons with
   short titles give up width for it, the shortest title first, none below
   the standard minimum width or its own title's margins. The row keeps its
   width, so the panel keeps its size. */
static void rowButtonWidths(NSArray *buttons, CGFloat equalWidth, CGFloat *widths)
{
    NSUInteger n = [buttons count];
    CGFloat needed[n];
    CGFloat spare[n];
    CGFloat totalNeeded = 0.0;
    CGFloat given = 0.0;
    CGFloat left;
    NSUInteger i;

    for (i = 0; i < n; i++)
    {
        NSButton *button = [buttons objectAtIndex: i];
        CGFloat comfortable = ceil([[button font] widthOfString: [button title]]
                                   + 2 * METRICS_BUTTON_TITLE_MIN_MARGIN);

        widths[i] = equalWidth;
        needed[i] = 0.0;
        spare[i] = 0.0;
        if (comfortable > equalWidth)
        {
            needed[i] = comfortable - equalWidth;
            totalNeeded += needed[i];
        }
        else
        {
            spare[i] = equalWidth - MAX(comfortable, METRICS_BUTTON_MIN_WIDTH);
        }
    }

    left = totalNeeded;
    while (left > 0.0)
    {
        NSInteger donor = -1;
        CGFloat take;

        for (i = 0; i < n; i++)
        {
            if (spare[i] > 0.0 && (donor < 0 || spare[i] > spare[donor]))
            {
                donor = i;
            }
        }
        if (donor < 0)
        {
            break;
        }
        take = MIN(spare[donor], left);
        widths[donor] -= take;
        spare[donor] = 0.0;
        left -= take;
        given += take;
    }

    /* What the short titles gave goes to the crowded ones, in whole pixels
       in proportion to their need; the rounding remainder to the first. */
    if (given > 0.0)
    {
        CGFloat shared = 0.0;
        NSInteger first = -1;

        for (i = 0; i < n; i++)
        {
            if (needed[i] > 0.0)
            {
                CGFloat share = floor(given * needed[i] / totalNeeded);

                widths[i] += share;
                shared += share;
                if (first < 0)
                {
                    first = i;
                }
            }
        }
        widths[first] += given - shared;
    }
}

static NSScrollView *makeScrollViewWithRect(NSRect rect)
{
    float lineHeight = [METRICS_FONT_SYSTEM_REGULAR_11 boundingRectForFont].size.height;
    NSScrollView *scrollView = [[NSScrollView alloc] initWithFrame: rect];
    
    [scrollView setBorderType: NSLineBorder];
    [scrollView setBackgroundColor: [NSColor controlBackgroundColor]];
    [scrollView setHasHorizontalScroller: NO];
    [scrollView setHasVerticalScroller: YES];
    [scrollView setScrollsDynamically: YES];
    [scrollView setLineScroll: lineHeight];
    [scrollView setPageScroll: lineHeight * 10.0];
    return scrollView;
}

static void setControl(NSView *content, id control, NSString *title)
{
    if (title != nil)
    {
        if ([control respondsToSelector: @selector(setTitle:)])
            [control setTitle: title];
        else if ([control respondsToSelector: @selector(setStringValue:)])
            [control setStringValue: title];
        [control sizeToFit];
        if (!useControl(control))
            [content addSubview: control];
    }
    else if (useControl(control))
    {
        [control removeFromSuperview];
    }
}

static void setButton(NSView *content, NSButton *control, NSButton *templateBtn)
{
    if (templateBtn != nil)
    {
        [control setTitle: [templateBtn title]];
        [control setKeyEquivalent: [templateBtn keyEquivalent]];
        [control setKeyEquivalentModifierMask: [templateBtn keyEquivalentModifierMask]];
        [control setTag: [templateBtn tag]];
        [control sizeToFit];
        if (!useControl(control))
            [content addSubview: control];
    }
    else if (useControl(control))
    {
        [control removeFromSuperview];
    }
}

static void setKeyEquivalent(NSButton *button)
{
    NSString *title = [button title];
    
    if (![[button keyEquivalent] isEqualToString: @"\r"])
    {
        if ([title isEqualToString: @"Cancel"])
        {
            [button setKeyEquivalent: @"\e"];
            [button setKeyEquivalentModifierMask: 0];
        }
        else if ([title isEqualToString: @"Don't Save"])
        {
            [button setKeyEquivalent: @"d"];
            [button setKeyEquivalentModifierMask: NSCommandKeyMask];
        }
        else
        {
            [button setKeyEquivalent: @""];
            [button setKeyEquivalentModifierMask: 0];
        }
    }
}

#pragma mark - NSAlert Category for Swizzling

/* NSAlert (Eau): builds the themed EauAlertPanel for NSAlert and for the
 * legacy NSRunAlertPanel family.  Running the alert modally (activation,
 * focus, teardown) is theme-independent and lives in
 * GershwinBehaviors.bundle (Behaviors/NSAlert+GB.m), which hands an
 * EauAlertPanel back to us through -[Eau runModalForAlertPanel:result:]. */
@implementation NSAlert (Eau)

+ (void) load
{
    static BOOL didSwizzle = NO;
    if (didSwizzle)
        return;
    didSwizzle = YES;
    
    NSDebugLog(@"Eau: Installing NSAlert customizations");
    // // NSLog(@"Eau: Installing NSAlert customizations - FORCED LOG");
    
    // Swizzle NSAlert's _setupPanel to use EauAlertPanel
    Class alertClass = NSClassFromString(@"NSAlert");
    SEL origSetupSel = @selector(_setupPanel);
    SEL swizzledSetupSel = @selector(eau_setupPanel);
    
    // // NSLog(@"Eau: Found NSAlert class: %@", alertClass);
    
    Method origSetupMethod = class_getInstanceMethod(alertClass, origSetupSel);
    Method swizzledSetupMethod = class_getInstanceMethod(alertClass, swizzledSetupSel);
    
    // // NSLog(@"Eau: Original _setupPanel method: %p", origSetupMethod);
    // // NSLog(@"Eau: Swizzled eau_setupPanel method: %p", swizzledSetupMethod);
    
    if (origSetupMethod && swizzledSetupMethod)
    {
        BOOL didAdd = class_addMethod(alertClass,
                                      origSetupSel,
                                      method_getImplementation(swizzledSetupMethod),
                                      method_getTypeEncoding(swizzledSetupMethod));
        if (didAdd)
        {
            class_replaceMethod(alertClass,
                                swizzledSetupSel,
                                method_getImplementation(origSetupMethod),
                                method_getTypeEncoding(origSetupMethod));
        }
        else
        {
            method_exchangeImplementations(origSetupMethod, swizzledSetupMethod);
        }
        NSDebugLog(@"Eau: NSAlert _setupPanel swizzled successfully");
        // // NSLog(@"Eau: NSAlert _setupPanel swizzled successfully - FORCED LOG");
    }
    else
    {
        NSDebugLog(@"Eau: Warning - could not find _setupPanel method to swizzle");
        // // NSLog(@"Eau: Warning - could not find _setupPanel method to swizzle - FORCED LOG");
    }
    
    // Also swizzle GSAlertPanel's _initWithoutGModel to handle legacy alert functions
    // (NSRunAlertPanel, NSGetAlertPanel, etc.) which create GSAlertPanel directly
    Class gsAlertPanelClass = NSClassFromString(@"GSAlertPanel");
    if (gsAlertPanelClass)
    {
        SEL origInitSel = @selector(_initWithoutGModel);
        SEL swizzledInitSel = @selector(eau_initWithoutGModel);
        
        // Add the swizzled init method to GSAlertPanel dynamically
        Method initHelperMethod = class_getInstanceMethod(objc_getClass("EauAlertPanel"), @selector(eau_initWithoutGModelHelper));
        if (initHelperMethod)
        {
            class_addMethod(gsAlertPanelClass,
                           swizzledInitSel,
                           method_getImplementation(initHelperMethod),
                           method_getTypeEncoding(initHelperMethod));
            
            Method origInitMethod = class_getInstanceMethod(gsAlertPanelClass, origInitSel);
            Method newSwizzledMethod = class_getInstanceMethod(gsAlertPanelClass, swizzledInitSel);
            
            if (origInitMethod && newSwizzledMethod)
            {
                method_exchangeImplementations(origInitMethod, newSwizzledMethod);
                NSDebugLog(@"Eau: GSAlertPanel _initWithoutGModel swizzled successfully");
            }
        }

        // Note: GSAlertPanel runModal/sizePanelToFit swizzles are intentionally
        // disabled here to avoid crashes in legacy alert panels.
    }
}

// Replacement for NSAlert's _setupPanel method
// Builds a themed EauAlertPanel and assigns it to NSAlert's _window ivar.
- (void) eau_setupPanel
{
    // NSLog(@"Eau: eau_setupPanel called for NSAlert");

    EauAlertPanel *panel;
    NSString *title;

    /* Under another theme the alert is GNUstep's own GSAlertPanel again. */
    if (!EauThemeIsActive())
    {
        [self eau_setupPanel];
        return;
    }
    
    @try {
    // NSLog(@"Eau: Creating EauAlertPanel");
    panel = [[EauAlertPanel alloc] init];
    if (panel == nil)
    {
        NSLog(@"Eau: CRITICAL - EauAlertPanel init returned nil");
        return;
    }
    // NSLog(@"Eau: EauAlertPanel created successfully: %@", panel);
    
    // Access NSAlert's ivars through KVC or accessor methods
    // NSLog(@"Eau: Accessing NSAlert properties");
    NSAlertStyle style = NSWarningAlertStyle;
    NSString *messageText = nil;
    NSString *informativeText = nil;
    NSImage *icon = nil;
    NSArray *buttons = nil;
    
    @try {
        style = [self alertStyle];
        // NSLog(@"Eau: alertStyle: %ld", (long)style);
    } @catch (NSException *e) {
        // NSLog(@"Eau: Exception getting alertStyle: %@", e);
    }
    
    @try {
        messageText = [self messageText];
        // NSLog(@"Eau: messageText: %@", messageText);
    } @catch (NSException *e) {
        // NSLog(@"Eau: Exception getting messageText: %@", e);
    }
    
    @try {
        informativeText = [self informativeText];
        // NSLog(@"Eau: informativeText: %@", informativeText);
    } @catch (NSException *e) {
        // NSLog(@"Eau: Exception getting informativeText: %@", e);
    }
    
    @try {
        icon = [self icon];
        // NSLog(@"Eau: icon: %@", icon);
    } @catch (NSException *e) {
        // NSLog(@"Eau: Exception getting icon: %@", e);
    }
    
    @try {
        buttons = [self buttons];
        // NSLog(@"Eau: buttons count: %lu", (unsigned long)[buttons count]);
    } @catch (NSException *e) {
        // NSLog(@"Eau: Exception getting buttons: %@", e);
    }
    
    // Set default icons based on alert style if no custom icon is provided
    if (icon == nil)
    {
        // NSLog(@"Eau: No icon provided, using default for style %ld", (long)style);
        @try {
            switch (style)
            {
                case NSCriticalAlertStyle:
                    icon = [NSImage imageNamed: @"GSStop"];
                    break;
                case NSInformationalAlertStyle:
                    // No default icon for informational alerts
                    break;
                case NSWarningAlertStyle:
                default:
                    icon = [NSImage imageNamed: @"NSCaution"];
                    break;
            }
            // if (icon != nil)
            //     NSLog(@"Eau: Loaded default icon: %@", icon);
        } @catch (NSException *e) {
            // NSLog(@"Eau: Exception loading default icon: %@", e);
        }
    }
    
    switch (style)
    {
        case NSCriticalAlertStyle:
            title = @"";
            break;
        case NSInformationalAlertStyle:
            title = @"";
            break;
        case NSWarningAlertStyle:
        default:
            title = @"";
            break;
    }
    
    if (messageText == nil) {
        NSLog(@"Eau: NSAlert with nil messageText (title will be \"Alert\") — informativeText=%@, self=%@",
              informativeText, self);
    }
    @try {
        [panel setTitleBar: title
                      icon: icon
                     title: messageText != nil ? messageText : @"Alert"
                   message: informativeText != nil ? informativeText : @""];
        // NSLog(@"Eau: setTitleBar completed");
    } @catch (NSException *e) {
        NSLog(@"Eau: EXCEPTION in setTitleBar: %@", e);
    }
    
    @try {
        if ([buttons count] == 0)
        {
            // NSLog(@"Eau: No buttons, adding default OK button");
            [self addButtonWithTitle: @"OK"];
            buttons = [self buttons];
        }
        
        if ([self respondsToSelector: @selector(accessoryView)])
        {
            [panel setAccessoryView: [self accessoryView]
                  suppressionButton: [self showsSuppressionButton]
                                     ? [self suppressionButton] : nil];
        }
        // NSLog(@"Eau: Setting %lu buttons on panel", (unsigned long)[buttons count]);
        [panel setButtons: buttons];
        // NSLog(@"Eau: setButtons completed");
    } @catch (NSException *e) {
        NSLog(@"Eau: EXCEPTION in setButtons: %@", e);
    }
    
    // Set the _window ivar directly when possible to avoid KVC retain/release side effects
    // NSLog(@"Eau: Setting _window ivar on NSAlert");
    {
        Ivar windowIvar = class_getInstanceVariable([self class], "_window");
        if (windowIvar)
        {
            // libs-gui (MRC) owns _window: it DESTROYs it after runModal and
            // beginSheet, and in -dealloc. The ivar is unretained as far as
            // ARC and object_setIvar are concerned, so hand it its own +1.
            // A panel left over from an earlier setup is parked on the alert
            // instead of released, since releasing a just-used panel may
            // crash (see gb_cleanupPanel in GershwinBehaviors).
            id previous = object_getIvar(self, windowIvar);
            if (previous != nil)
            {
                objc_setAssociatedObject(self, kEAUAlertWindowRetainKey, previous,
                                         OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                EauReleaseUnmanaged(previous);
            }
            object_setIvar(self, windowIvar, EauRetainUnmanaged(panel));
            // NSLog(@"Eau: Successfully set _window via ivar");
        }
        else
        {
            @try {
                [self setValue: panel forKey: @"_window"];
                // NSLog(@"Eau: Successfully set _window via KVC");
            }
            @catch (NSException *exception) {
                NSLog(@"Eau: CRITICAL - could not set _window ivar on NSAlert: %@", exception);
            }
        }
    }
    
    // NSLog(@"Eau: eau_setupPanel completed successfully");
    }
    @catch (NSException *exception) {
        NSLog(@"Eau: FATAL EXCEPTION in eau_setupPanel: %@", exception);
        // NSLog(@"Eau: Exception reason: %@", [exception reason]);
        // NSLog(@"Eau: Exception stack: %@", [exception callStackSymbols]);
    }
}

@end
