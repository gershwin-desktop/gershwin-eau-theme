#include "Eau.h"
#import "EauRestartableTimer.h"
#import "EauDockProgressSet.h"

/* oneway: Eau runs inside the WindowManager too, and a WindowManager waiting
 * for a reply from a busy Dock stops drawing the screen. */
@protocol EauDockService
- (oneway void)setProgressValue:(double)value;
- (oneway void)setProgressVisible:(BOOL)visible;
@end

@interface Eau(EauProgressIndicator)

@end

@interface Eau(EauDockProgress)
- (void)reportDockProgress:(double)value ofBar:(NSProgressIndicator *)bar;
- (void)connectDockProgress:(id)sender;
- (void)sendDockProgress;
- (void)resetDockHideTimer;
- (void)hideDockProgress:(id)sender;
@end

// Mirror an app's progress bars into its Dock icon via the DockIcon DO service
// (Workspace's Dock, see DockService.m).  Eau runs inside every app, so the
// service resolves the caller and updates that app's own Dock icon.  All bars
// of the app share that icon, which shows the one that has progressed least
// (EauDockProgressSet).  Value is throttled to changes; a timer hides the Dock
// bar a while after the last draw, so a finished or removed indicator does
// not stay stuck on the icon.
#define EAU_DOCK_HIDE_DELAY 2.0
static id<EauDockService> dockProgressProxy = nil;
static EauDockProgressSet *dockBars = nil;
static double lastDockValue = -2.0;   /* sentinel: nothing reported yet */
static EauRestartableTimer *dockHideTimer = nil;
static NSTimeInterval lastDockConnectAttempt = 0.0;
static BOOL dockConnectScheduled = NO;

/* Looks the Dock's service up, at most every few seconds so an app that
 * starts before the Dock still picks the service up once the Dock is
 * running.  Never called while a view draws: both the look up and the fetch
 * of the root proxy wait for an answer, and such a wait runs the run loop,
 * which serves whatever else is due.  A file operation that ends there takes
 * its bar out of the window in the middle of that bar's drawing, and the
 * drawing ends in an exception that leaves the focus locked. */
static id<EauDockService> EauConnectDockProgress(void)
{
  NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
  if (dockProgressProxy == nil && (now - lastDockConnectAttempt) > 5.0)
    {
      lastDockConnectAttempt = now;
      NSConnection *conn =
        [NSConnection connectionWithRegisteredName:@"DockIcon" host:nil];
      if (conn)
        {
          /* Fetching the root proxy is the one call that still waits for
           * the Dock; bound it so a stuck Dock cannot stall this app.  The
           * timeout raises; treat it like an unavailable Dock and retry
           * later. */
          [conn setReplyTimeout: 1.0];
          @try
            {
              dockProgressProxy = (id<EauDockService>)[conn rootProxy];
              /* Without a local protocol the proxy asks the Dock for every
               * method signature and waits for the answer, which would
               * defeat the oneway declarations. */
              [(NSDistantObject *)dockProgressProxy
                setProtocolForProxy: @protocol(EauDockService)];
            }
          @catch (NSException *e)
            {
              dockProgressProxy = nil;
            }
        }
    }
  return dockProgressProxy;
}

@implementation Eau(EauProgressIndicator)


// progress indicator drawing methods
static NSColor *fillColour = nil;
#define MaxCount 10
static int spinningMaxCount = MaxCount;
static NSImage *spinningImages[MaxCount];

- (void) initProgressIndicatorDrawing
{
  int i;

  // FIXME: Should come from defaults and should be reset when defaults change
  // FIXME: Should probably get the color from the color extension list (see NSToolbar)
  fillColour = [NSColor controlShadowColor];

  // Load images for spinning style
  for (i = 0; i < MaxCount; i++)
    {
      NSString *imgName = [NSString stringWithFormat: @"common_ProgressSpinning_%d", i + 1];
      NSImage *image = [NSImage imageNamed: imgName];

      if (image == nil)
        {
          spinningMaxCount = i;
          break;
        }
      spinningImages[i] = image;
    }
}

/* Indeterminate stripes: one blue and one white stripe per period, moved by
 * a step for callers that only count frames. */
#define EAU_INDETERMINATE_STRIPE_PERIOD 48.0
#define EAU_INDETERMINATE_STRIPE_STEP 8.0

- (void) drawProgressIndicator: (NSProgressIndicator*)progress
                    withBounds: (NSRect)bounds
                      withClip: (NSRect)rect
                       atCount: (int)count
                      forValue: (double)val
{
  if (fillColour == nil)
    {
      [self initProgressIndicatorDrawing];
    }
  /* Callers that only have a frame count step through the images as
   * before. */
  CGFloat offset = fmod(count * EAU_INDETERMINATE_STRIPE_STEP,
                        EAU_INDETERMINATE_STRIPE_PERIOD);
  [self drawProgressIndicator: progress
                   withBounds: bounds
                     withClip: rect
                      atCount: count
                 stripeOffset: offset
                     forValue: val];
}

/* Drawn rather than tiled from an image: a pattern image keeps its own
 * height and its place in the window, so a bar lower than the image showed
 * two halves of it that did not meet. */
- (void) drawIndeterminateStripesInRect: (NSRect)r offset: (CGFloat)offset
{
  CGFloat height = NSHeight(r);
  CGFloat half = EAU_INDETERMINATE_STRIPE_PERIOD / 2.0;
  /* The stripes lean the same way in flipped and unflipped views. */
  CGFloat top = [[NSView focusView] isFlipped] ? NSMinY(r) : NSMaxY(r);
  CGFloat bottom = [[NSView focusView] isFlipped] ? NSMaxY(r) : NSMinY(r);
  NSBezierPath *stripes = [NSBezierPath bezierPath];
  CGFloat x;

  for (x = NSMinX(r) - height - EAU_INDETERMINATE_STRIPE_PERIOD
         - fmod(offset, EAU_INDETERMINATE_STRIPE_PERIOD)
         + EAU_INDETERMINATE_STRIPE_PERIOD;
       x < NSMaxX(r);
       x += EAU_INDETERMINATE_STRIPE_PERIOD)
    {
      /* At 45 degrees a stripe advances by the height of the bar. */
      [stripes moveToPoint: NSMakePoint(x, top)];
      [stripes lineToPoint: NSMakePoint(x + half, top)];
      [stripes lineToPoint: NSMakePoint(x + half + height, bottom)];
      [stripes lineToPoint: NSMakePoint(x + height, bottom)];
      [stripes closePath];
    }

  NSGradient *track = [[NSGradient alloc]
    initWithStartingColor: [NSColor colorWithCalibratedWhite: 1.0 alpha: 1.0]
              endingColor: [NSColor colorWithCalibratedWhite: 0.89 alpha: 1.0]];

  [NSGraphicsContext saveGraphicsState];
  [[NSBezierPath bezierPathWithRoundedRect: r xRadius: 3 yRadius: 3] addClip];
  [track drawInRect: r angle: 90];
  [self drawProgressIndicatorFillInPath: stripes angle: 90];
  [NSGraphicsContext restoreGraphicsState];
}

/* The outline every bar has around it. */
- (NSBezierPath *) progressIndicatorBorderPath: (NSRect)bounds
{
  NSRect borderRect = NSMakeRect(NSMinX(bounds) + 0.5, NSMinY(bounds) + 0.5,
                                 floor(NSWidth(bounds) - 1),
                                 NSHeight(bounds) - 1);

  return [NSBezierPath bezierPathWithRoundedRect: borderRect
                                         xRadius: 3
                                         yRadius: 3];
}

- (NSColor *) progressIndicatorBorderColor
{
  return [NSColor colorWithCalibratedRed: 0.624
                                   green: 0.624
                                    blue: 0.624
                                   alpha: 1];
}

- (void) drawProgressIndicator: (NSProgressIndicator*)progress
                    withBounds: (NSRect)bounds
                      withClip: (NSRect)rect
                       atCount: (int)count
                  stripeOffset: (CGFloat)stripeOffset
                      forValue: (double)val
{
  NSRect r;
  if (fillColour == nil)
    {
      [self initProgressIndicatorDrawing];
    }
  // Mirror the indicator into this app's Dock icon: determinate bars report
  // their fraction, indeterminate/spinning bars report -1 (no fill).
  if ([progress style] == NSProgressIndicatorSpinningStyle
      || [progress isIndeterminate])
    {
      [self reportDockProgress: EAU_DOCK_PROGRESS_INDETERMINATE ofBar: progress];
    }
  else
    {
      [self reportDockProgress: val ofBar: progress];
    }
  // Draw the Bezel
  if ([progress isBezeled])
    {
      // Calc the inside rect to be drawn
      r = [self drawProgressIndicatorBezel: bounds withClip: rect];
    }
  else
    {
      r = bounds;
    }

  if ([progress style] == NSProgressIndicatorSpinningStyle)
    {
      [self drawProgressIndicatorSpinner: r atCount: count];
    }
   else
     {
       if ([progress isIndeterminate])
         {
           [self drawIndeterminateStripesInRect: r offset: stripeOffset];
           [[self progressIndicatorBorderColor] setStroke];
           [[self progressIndicatorBorderPath: bounds] stroke];
         }
       else
         {
           // Draw determinate
           if ([progress isVertical])
             {
               float height = NSHeight(r) * val;

               if ([progress isFlipped])
                 {
                   // Compensate for the flip
                   r.origin.y += NSHeight(r) - height;
                 }
               r.size.height = height;
             }
           else
             {
               r.size.width = NSWidth(r) * val;
             }
           r = NSIntersectionRect(r, rect);
           if (!NSIsEmptyRect(r))
             {
               [self drawProgressIndicatorBarDeterminate: (NSRect)r withOrientation:[progress isVertical]];

                NSBezierPath* emptyRectanglePath =
                  [self progressIndicatorBorderPath: bounds];
                if(val < 1.0)
                  {
                  if([progress isVertical])
                    {
                      [emptyRectanglePath moveToPoint: NSMakePoint(NSMinX(r), NSMinY(r))];
                      [emptyRectanglePath lineToPoint: NSMakePoint(NSMaxX(r), NSMinY(r))];
                    }
                  else
                    {
                      [emptyRectanglePath moveToPoint: NSMakePoint(floor(NSMaxX(r))+0.5, NSMaxY(r))];
                      [emptyRectanglePath lineToPoint: NSMakePoint(floor(NSMaxX(r))+0.5, NSMinY(r))];
                    }
                  }
                [[self progressIndicatorBorderColor] setStroke];
                [emptyRectanglePath setLineWidth: 1];
                [emptyRectanglePath stroke];

             }
         }
     }
}

- (NSRect) drawProgressIndicatorBezel: (NSRect)bounds withClip: (NSRect) rect
{
    return [self drawInnerGrayBezel: bounds withClip: rect];
}

// Twelve spokes fixed on the disc; only their luminance travels one step
// per frame, producing a rotating highlight without any geometry rotation.
// A single brightest spoke fades smoothly to the darkest opposite it and
// back, so the bright spot advances clockwise as the frame index grows.
#define EAU_SPINNER_SPOKES 12
static const CGFloat EAU_SPINNER_BRIGHT = 0.50; /* 50% gray, brightest */
static const CGFloat EAU_SPINNER_DARK   = 0.80; /* 80% gray, darkest */

- (void) drawProgressIndicatorSpinner: (NSRect)r atCount: (int)count
{
  CGFloat diameter = MIN(NSWidth(r), NSHeight(r));
  CGFloat innerRadius, outerRadius, batonWidth;
  NSPoint center;
  int i;

  if (diameter < 4.0)
    return;

  /* Geometry is fixed in point space regardless of the control's pixel
   * size; scale the 16pt design (inner 3, outer 6, width 2) to fit. */
  center = NSMakePoint(NSMidX(r), NSMidY(r));
  innerRadius = diameter * (3.0 / 16.0);
  outerRadius = diameter * (6.0 / 16.0);

  /* Small controls (24pt and below) use fewer spokes so the wheel reads
   * clearly at that size instead of blurring into a solid disc.  Their
   * wider-spaced batons are drawn a little bolder to stay legible. */
  BOOL small = (diameter <= 24.0);
  int spokes = small ? 8 : EAU_SPINNER_SPOKES;
  CGFloat batonFactor = small ? 2.5 : 1.5;
  batonWidth = MAX(1.0, diameter * (batonFactor / 16.0));
  CGFloat step = (CGFloat)(2.0 * M_PI) / (CGFloat)spokes;

  for (i = 0; i < spokes; i++)
    {
      /* Fixed placement: spoke 0 points straight up, each next spoke steps
       * a fixed angle clockwise around the disc and never moves. */
      CGFloat theta = (CGFloat)i * step;
      CGFloat s = sin(theta);
      CGFloat c = cos(theta);

       /* Luminance travels with the frame: the brightest phase sits at
        * spoke (i - f), so the highlight advances clockwise as f grows. */
       int phase = (i - (count % spokes) + spokes) % spokes;
      CGFloat t = (cos((CGFloat)phase * step) + 1.0) / 2.0;
      CGFloat gray = EAU_SPINNER_DARK
                     - (EAU_SPINNER_DARK - EAU_SPINNER_BRIGHT) * t;

      NSColor *batonColour =
        [NSColor colorWithCalibratedWhite: gray alpha: 1.0];
      [batonColour setStroke];

      NSBezierPath *spoke = [NSBezierPath bezierPath];
      [spoke setLineWidth: batonWidth];
      [spoke setLineCapStyle: NSRoundLineCapStyle];
      [spoke moveToPoint: NSMakePoint(center.x + s * innerRadius,
                                      center.y + c * innerRadius)];
      [spoke lineToPoint: NSMakePoint(center.x + s * outerRadius,
                                      center.y + c * outerRadius)];
      [spoke stroke];
    }
}

- (void) drawProgressIndicatorBarDeterminate: (NSRect)bounds withOrientation:(BOOL) isVertical
{
  NSBezierPath* fullrectangePath = [NSBezierPath bezierPathWithRoundedRect:bounds  xRadius: 3 yRadius: 3];

  int angle = 90;
  //maybe there is a better method to determine the orientation
  if(isVertical)
    angle = 0;
  [self drawProgressIndicatorFillInPath: fullrectangePath angle: angle];
}

/* The blue gloss of a filled bar, also worn by the indeterminate stripes. */
- (void) drawProgressIndicatorFillInPath: (NSBezierPath *)path angle: (int)angle
{

  //// Color Declarations
  NSColor* baseColor = [NSColor colorWithCalibratedRed: 0.376 green: 0.761 blue: 0.957 alpha: 1];
  NSColor* lightColor = [baseColor highlightWithLevel: 0.5];
  NSColor* lightColor2 = [NSColor colorWithCalibratedHue: [baseColor hueComponent] saturation: 0.2 brightness: [baseColor brightnessComponent] alpha: [baseColor alphaComponent]];
  NSColor* saturate = [NSColor colorWithCalibratedHue: [baseColor hueComponent] saturation: 0.8 brightness: [baseColor brightnessComponent] alpha: [baseColor alphaComponent]];

  //// Gradient Declarations
  NSGradient* progressbarGradient = [[NSGradient alloc] initWithColorsAndLocations: 
      lightColor, 0.0, 
      baseColor, 0.45, 
      saturate, 0.55, 
      lightColor2, 1.0, nil];


  [progressbarGradient drawInBezierPath: path angle: angle];

  /* A bright sheen on the lit side of the fill, drawn along the same axis as
     the gradient so it sits on the same edge whatever the orientation. */
  NSGradient *sheen = [[NSGradient alloc] initWithColorsAndLocations:
    [NSColor colorWithCalibratedWhite: 1.0 alpha: 0.55], 0.0,
    [NSColor colorWithCalibratedWhite: 1.0 alpha: 0.0], 0.4,
    nil];
  [sheen drawInBezierPath: path angle: angle];
}

@end

@implementation Eau(EauDockProgress)

- (void)reportDockProgress:(double)value ofBar:(NSProgressIndicator *)bar
{
  if (dockBars == nil)
    {
      /* A bar that has not drawn for as long as the Dock bar is kept
       * stops counting, as the Dock bar itself would go. */
      dockBars = [[EauDockProgressSet alloc] initWithLifetime: EAU_DOCK_HIDE_DELAY];
    }
  [dockBars noteBar: bar value: value at: [NSDate timeIntervalSinceReferenceDate]];
  if (dockProgressProxy == nil)
    {
      /* This runs from progress drawing, which must not wait for the Dock
       * (EauConnectDockProgress): the run loop connects, and tells the Dock
       * what the bars noted meanwhile. */
      if (!dockConnectScheduled)
        {
          dockConnectScheduled = YES;
          [self performSelector: @selector(connectDockProgress:)
                     withObject: nil
                     afterDelay: 0.0
                        inModes: @[NSDefaultRunLoopMode, NSModalPanelRunLoopMode,
                                   NSEventTrackingRunLoopMode]];
        }
      return;
    }
  [self sendDockProgress];
}

- (void)connectDockProgress:(id)sender
{
  dockConnectScheduled = NO;
  if (EauConnectDockProgress() != nil)
    {
      [self sendDockProgress];
    }
}

/* Tells the Dock what the bars of this app add up to.  The messages are
 * oneway, so this waits for nothing and may run while a bar draws. */
- (void)sendDockProgress
{
  NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
  id<EauDockService> proxy = dockProgressProxy;
  double value;

  /* Only bars the user sees count: one drawn into an image, or left in a
   * hidden view or an ordered out window, is not on the screen. */
  value = [dockBars shownValueAt: now isShown: ^BOOL (id shownBar) {
    NSWindow *window = [shownBar window];

    return window != nil && [window isVisible]
      && ![shownBar isHiddenOrHasHiddenAncestor];
  }];
  if (value == EAU_DOCK_PROGRESS_NONE)
    {
      return;
    }
  if (value == lastDockValue)
    {
      /* Value unchanged but still being drawn: keep the bar visible by
       * pushing the hide time out.  A determinate bar that stalls mid-way
       * must not flicker, and a spinning indicator redraws constantly. */
      [self resetDockHideTimer];
      return;
    }
  lastDockValue = value;
  @try
    {
      [proxy setProgressValue: value];
      [proxy setProgressVisible: YES];
    }
  @catch (NSException *e)
    {
      /* Proxy connection died; nil it so the next report connects again */
      dockProgressProxy = nil;
      lastDockValue = -2.0;
    }
  [self resetDockHideTimer];
}

- (void)resetDockHideTimer
{
  if (dockHideTimer == nil)
    {
      /* A timer in the default mode alone would stall under a modal alert
       * or menu tracking (Build's success alert, a Run dialog), leaving the
       * Dock bar stuck.  Serve those modes too. */
      dockHideTimer = [[EauRestartableTimer alloc]
        initWithDelay: EAU_DOCK_HIDE_DELAY
               target: self
               action: @selector(hideDockProgress:)
                modes: @[NSDefaultRunLoopMode, NSModalPanelRunLoopMode,
                         NSEventTrackingRunLoopMode]];
    }
  [dockHideTimer restart];
}

- (void)hideDockProgress:(id)sender
{
  lastDockValue = -2.0;
  /* A timer of the run loop, not drawing: connecting here is fine. */
  id<EauDockService> proxy = EauConnectDockProgress();
  if (proxy)
    {
      @try
        {
          [proxy setProgressVisible: NO];
          return;
        }
      @catch (NSException *e)
        {
          dockProgressProxy = nil;
        }
    }
  /* No indicator draws any more to restart the timer, so a hide lost to a
   * broken connection (or to the reconnect throttle) would leave the bar on
   * the Dock icon for good.  Try again until it gets through. */
  [dockHideTimer restart];
}

@end
