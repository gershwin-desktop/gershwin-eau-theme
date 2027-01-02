/*
 * EauControlFrame.m
 * Eau Theme - snap control heights to their HIG sizes
 *
 * Buttons, checkboxes, radio buttons and text input fields get the height
 * AppearanceMetrics.h gives their control size when an application sets a
 * frame that is a little off it. Only the height changes; the control stays
 * centered on the frame the application asked for, so the change is a pixel
 * or two and the layout around it holds. Heights outside the bands are left
 * alone, since they are not near any HIG size and may be deliberate.
 */

#import "Eau.h"
#import "AppearanceMetrics.h"
#import <AppKit/AppKit.h>
#import <objc/runtime.h>

/* Each change is printed once per run: a layout pass calls setFrameSize:
 * many times with the same values, and the terminal should show a change
 * once, not on every pass. */
/* Frame snap is on unless the user's defaults say NO; `defaults write -g
 * EauFrameSnap NO` keeps the log of each change and leaves the frames alone,
 * so an application can be checked against the HIG sizes without the layout
 * moving. */
static BOOL EauFrameSnapEnabled(void)
{
  id value = [[NSUserDefaults standardUserDefaults] objectForKey: @"EauFrameSnap"];
  return (value == nil) ? YES : [value boolValue];
}

static void EauReportFrameSnap(NSControl *control, CGFloat from, CGFloat to)
{
  BOOL enabled = EauFrameSnapEnabled();
  static NSMutableSet *reported = nil;
  if (reported == nil)
    {
      reported = [[NSMutableSet alloc] init];
    }

  NSString *title = @"";
  if ([control isKindOfClass: [NSButton class]])
    {
      title = [(NSButton *)control title];
    }
  NSString *key = [NSString stringWithFormat: @"%@|%@|%.1f|%.1f",
    NSStringFromClass([control class]), title, from, to];
  if ([reported containsObject: key])
    {
      return;
    }
  [reported addObject: key];

  fprintf(stderr, "EauTheme: %s \"%s\" height %.0f px %s %.0f px (HIG)\n",
    [NSStringFromClass([control class]) UTF8String], [title UTF8String], from,
    enabled ? "changed to" : "would change to", to);
}

/* The height a control of this kind and size should have: the HIG height
 * when the measured one lies in the band around it, the measured one
 * otherwise. Bands are AppearanceMetrics.h's rules for buttons and text
 * fields; the checkbox and radio bands are ours, two pixels either side of
 * the HIG size, since the metrics give the size but no tolerance. */
static CGFloat EauSnapHeight(NSControl *control, CGFloat measured,
                             CGFloat low, CGFloat high, CGFloat hig)
{
  if (measured < low || measured > high || measured == hig)
    {
      return measured;
    }
  EauReportFrameSnap(control, measured, hig);
  return EauFrameSnapEnabled() ? hig : measured;
}

static CGFloat EauHIGHeightForControl(NSControl *control, CGFloat height)
{
  if (!EauThemeIsActive())
    {
      return height;
    }
  /* Pop-up buttons are NSButton subclasses but keep their own height. */
  if ([control isKindOfClass: [NSPopUpButton class]])
    {
      return height;
    }
  if ([control isKindOfClass: [NSButton class]])
    {
      NSButton *button = (NSButton *)control;
      BOOL small = ([[button cell] controlSize] == NSSmallControlSize);
      /* GNUstep has no getter for the button type; a push button is the
       * bordered rounded one, and checkboxes and radio buttons are the
       * unbordered ones, which share the same two sizes. */
      if ([button bezelStyle] == NSRoundedBezelStyle && [button isBordered])
        {
          /* An icon may need more height than the text button, as the metrics
           * allow; checkboxes and radio buttons always carry state images. */
          if ([button image] != nil || [button alternateImage] != nil)
            {
              return height;
            }
          return small
            ? EauSnapHeight(control, height, 14.0, 18.0, METRICS_BUTTON_SMALL_HEIGHT)
            : EauSnapHeight(control, height, 19.0, 24.0, METRICS_BUTTON_HEIGHT);
        }
      if (![button isBordered])
        {
          return small
            ? EauSnapHeight(control, height, 12.0, 16.0, METRICS_RADIO_BUTTON_SMALL_SIZE)
            : EauSnapHeight(control, height, 16.0, 20.0, METRICS_RADIO_BUTTON_SIZE);
        }
      return height;
    }
  if ([control isKindOfClass: [NSTextField class]] && [(NSTextField *)control isEditable])
    {
      return EauSnapHeight(control, height, 20.0, 24.0, METRICS_TEXT_INPUT_FIELD_HEIGHT);
    }
  return height;
}

/* NSView is the only class that implements setFrameSize:, so this category
 * replaces nothing; it is reached by every control and changes only the
 * kinds EauHIGHeightForControl: names. */
@interface NSControl (EauHIGFrameInit)
- (id) EAU_initWithFrame: (NSRect)frameRect;
@end

@implementation NSControl (EauHIGFrame)

/* A control created with its frame never goes through setFrameSize:, so a
 * button that is made at its wrong height would keep it. NSControl implements
 * -initWithFrame: itself, so exchanging that one method is safe; the wrapper
 * then sends the size back through setFrameSize: to get the snap. */
+ (void) load
{
  Class cls = [NSControl class];
  Method orig = class_getInstanceMethod(cls, @selector(initWithFrame:));
  Method swiz = class_getInstanceMethod(cls, @selector(EAU_initWithFrame:));
  if (orig && swiz) method_exchangeImplementations(orig, swiz);
}

- (id) EAU_initWithFrame: (NSRect)frameRect
{
  id control = [self EAU_initWithFrame: frameRect]; // the original, after the exchange
  if (control != nil)
    {
      [control setFrameSize: [control frame].size];
    }
  return control;
}

- (void) setFrameSize: (NSSize)size
{
  /* Layout passes call this again with the same size. The corrected frame
   * is remembered with the frame the application asked for, so a repeat
   * ends where the first call did instead of moving the control again. */
  static const void *kEauRequestedFrameKey = &kEauRequestedFrameKey;
  NSRect current = [self frame];
  NSRect base = current;
  NSArray *remembered = objc_getAssociatedObject(self, kEauRequestedFrameKey);
  if (remembered != nil && NSEqualRects(current, [[remembered objectAtIndex: 1] rectValue]))
    {
      base = [[remembered objectAtIndex: 0] rectValue];
    }

  CGFloat height = EauHIGHeightForControl(self, size.height);
  if (height == size.height)
    {
      objc_setAssociatedObject(self, kEauRequestedFrameKey, nil, OBJC_ASSOCIATION_RETAIN);
      [super setFrameSize: size];
      return;
    }
  /* Keep the control centered on the requested frame: its origin is the
   * remembered or current one, and the corrected origin moves by half the
   * difference in height. */
  CGFloat y = NSMinY(base) + (size.height - height) / 2.0;
  NSRect requested = NSMakeRect(NSMinX(base), NSMinY(base), size.width, size.height);
  [super setFrameSize: NSMakeSize(size.width, height)];
  [self setFrameOrigin: NSMakePoint(NSMinX(base), y)];
  objc_setAssociatedObject(self, kEauRequestedFrameKey,
    @[ [NSValue valueWithRect: requested], [NSValue valueWithRect: [self frame]] ],
    OBJC_ASSOCIATION_RETAIN);
}

@end

/* Whether a button is a push button, a checkbox or a radio button is decided
 * by its bezel and border, which an application sets after creating it. The
 * frame is therefore checked again whenever those change. NSButton implements
 * these setters itself, so exchanging them does not reach other classes. */
@interface NSButton (EauHIGFrameStyle)
- (void) EAU_setBezelStyle: (NSBezelStyle)style;
- (void) EAU_setBordered: (BOOL)flag;
- (void) EAU_setButtonType: (NSButtonType)type;
@end

@implementation NSButton (EauHIGFrameStyle)

+ (void) load
{
  Class cls = [NSButton class];
  Method orig = class_getInstanceMethod(cls, @selector(setBezelStyle:));
  Method swiz = class_getInstanceMethod(cls, @selector(EAU_setBezelStyle:));
  if (orig && swiz) method_exchangeImplementations(orig, swiz);
  orig = class_getInstanceMethod(cls, @selector(setBordered:));
  swiz = class_getInstanceMethod(cls, @selector(EAU_setBordered:));
  if (orig && swiz) method_exchangeImplementations(orig, swiz);
  orig = class_getInstanceMethod(cls, @selector(setButtonType:));
  swiz = class_getInstanceMethod(cls, @selector(EAU_setButtonType:));
  if (orig && swiz) method_exchangeImplementations(orig, swiz);
}

- (void) EAU_setBezelStyle: (NSBezelStyle)style
{
  [self EAU_setBezelStyle: style]; // the original, after the exchange
  [self setFrameSize: [self frame].size];
}

- (void) EAU_setBordered: (BOOL)flag
{
  [self EAU_setBordered: flag];
  [self setFrameSize: [self frame].size];
}

- (void) EAU_setButtonType: (NSButtonType)type
{
  [self EAU_setButtonType: type];
  [self setFrameSize: [self frame].size];
}

@end
