/* t_AlertPanelAccessory.m - ObjectTesting coverage for the accessory view,
 * the suppression checkbox and more than three buttons in the Eau theme's
 * alert panel.
 *
 * The rules proven here (behavioral spec, gershwin-eau-theme):
 *
 *  1. An NSAlert's accessory view is shown below the informative text,
 *     left-aligned with it, keeps its size, and the panel grows to fit it.
 *  2. The suppression checkbox is shown at the bottom left, left-aligned
 *     with the text and level with the buttons; where that would widen the
 *     panel it goes on a row of its own above them.  It never overlaps a
 *     button.
 *  3. All the buttons of an alert are shown, however many there are, side
 *     by side with the first one rightmost, and each one returns its tag.
 *  4. The panel shows the alert's own accessory view and checkbox, so the
 *     state of the checkbox is the alert's.
 *  5. The accessory view stays where the caller moved it after the layout
 *     (-[NSAlert layout]), although the panel is laid out again.
 *  6. Tab goes from the first button to the controls of the accessory view
 *     and to the checkbox, then on to the other buttons.
 *
 * The panel is driven the way eau_setupPanel does (setTitleBar:..., then
 * setAccessoryView:suppressionButton: and setButtons:, which runs
 * sizePanelToFit).
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */
#import <AppKit/AppKit.h>
#import <objc/runtime.h>
#import "Testing.h"
#import "NSAlert+Eau.h"
#import "AppearanceMetrics.h"

static NSString *const kMessage = @"The informative text of the alert.";

static id panelIvar(EauAlertPanel *panel, const char *name)
{
  Ivar ivar = class_getInstanceVariable([panel class], name);
  if (ivar == NULL)
    {
      return nil;
    }
  return object_getIvar(panel, ivar);
}

static EauAlertPanel *panelWith(NSArray *titles, NSView *accessory, NSButton *check)
{
  EauAlertPanel *panel = [[EauAlertPanel alloc] init];
  NSMutableArray *buttons = [NSMutableArray array];
  NSInteger tag = NSAlertFirstButtonReturn;

  [panel setTitleBar: @"" icon: nil title: @"The message" message: kMessage];
  for (NSString *title in titles)
    {
      NSButton *button = [[NSButton alloc] init];
      [button setTitle: title];
      [button setTag: tag++];
      [buttons addObject: button];
      [button release];
    }
  if ([panel respondsToSelector: @selector(setAccessoryView:suppressionButton:)])
    {
      [panel setAccessoryView: accessory suppressionButton: check];
    }
  [panel setButtons: buttons];
  return [panel autorelease];
}

/* The buttons shown in a panel, in the order of the alert's buttons. */
static NSArray *shownButtons(EauAlertPanel *panel)
{
  NSMutableArray *result = [NSMutableArray array];

  for (NSView *view in [[panel contentView] subviews])
    {
      if ([view isKindOfClass: [NSButton class]] && [(NSButton *)view tag] >= NSAlertFirstButtonReturn)
        {
          [result addObject: view];
        }
    }
  [result sortUsingComparator: ^NSComparisonResult(id a, id b) {
    return [(NSButton *)a tag] < [(NSButton *)b tag] ? NSOrderedAscending
      : NSOrderedDescending;
  }];
  return result;
}

static BOOL overlaps(NSRect a, NSRect b)
{
  return NSIntersectsRect(NSInsetRect(a, 0.5, 0.5), NSInsetRect(b, 0.5, 0.5));
}

int main(void)
{
  @autoreleasepool {
    [NSApplication sharedApplication];

    NSView *accessory = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 560, 120)] autorelease];
    NSButton *check = [[[NSButton alloc] initWithFrame: NSZeroRect] autorelease];
    [check setButtonType: NSSwitchButton];
    [check setTitle: @"Do not show this message again"];

    NSArray *titles = [NSArray arrayWithObjects: @"One", @"Cancel", @"Three",
      @"Four", @"Five", nil];
    NSView *taller = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 560, 160)] autorelease];
    EauAlertPanel *tall = panelWith(titles, taller, check);
    EauAlertPanel *panel = panelWith(titles, accessory, check);
    NSView *content = [panel contentView];
    NSRect bounds = [content bounds];
    NSTextField *message = panelIvar(panel, "messageField");
    NSRect textRect = [message frame];
    NSRect accRect = [accessory frame];
    NSRect checkRect = [check frame];
    NSArray *buttons = shownButtons(panel);

    /* --- 1. The accessory view --- */
    PASS([accessory superview] == content, "the accessory view is in the panel");
    PASS(NSWidth(accRect) == 560 && NSHeight(accRect) == 120,
      "the accessory view keeps its size");
    PASS(NSContainsRect(bounds, accRect), "the accessory view is inside the panel");
    PASS(NSMaxY(accRect) <= NSMinY(textRect),
      "the accessory view is below the informative text");
    PASS(NSMinX(accRect) == METRICS_TEXT_LEFT && NSMinX(textRect) == METRICS_TEXT_LEFT,
      "the accessory view is left-aligned with the text");
    PASS(NSWidth(bounds) >= METRICS_TEXT_LEFT + 560 + METRICS_CONTENT_SIDE_MARGIN,
      "the panel is wide enough for the accessory view");
    PASS(NSHeight([[tall contentView] bounds]) == NSHeight(bounds) + 40,
      "the panel grows with the height of the accessory view");

    /* --- 2. The suppression checkbox --- */
    PASS([check superview] == content, "the suppression checkbox is in the panel");
    PASS(NSContainsRect(bounds, checkRect), "the checkbox is inside the panel");
    PASS(NSMinX(checkRect) == METRICS_TEXT_LEFT,
      "the checkbox is left-aligned with the text");
    PASS(NSMaxY(checkRect) <= NSMinY(accRect), "the checkbox is below the accessory view");

    /* --- 3. Five buttons --- */
    PASS([buttons count] == 5, "all five buttons are in the panel");
    BOOL ok = [buttons count] == 5;
    for (NSUInteger i = 0; ok && i < [buttons count]; i++)
      {
        NSButton *button = [buttons objectAtIndex: i];
        NSRect rect = [button frame];

        if (![[button title] isEqual: [titles objectAtIndex: i]]
            || [button tag] != NSAlertFirstButtonReturn + (NSInteger)i
            || !NSContainsRect(bounds, rect) || overlaps(rect, checkRect)
            || overlaps(rect, accRect) || NSMinY(checkRect) < NSMaxY(rect)
            || NSMaxX(rect) > NSMaxX(bounds) - METRICS_CONTENT_SIDE_MARGIN + 0.5)
          {
            ok = NO;
            NSLog(@"button '%@' tag %ld at %@ (checkbox %@)", [button title],
                  (long)[button tag], NSStringFromRect(rect), NSStringFromRect(checkRect));
          }
        for (NSUInteger j = 0; j < i; j++)
          {
            if (overlaps(rect, [[buttons objectAtIndex: j] frame]))
              {
                ok = NO;
              }
          }
        if (i > 0 && NSMinX(rect) >= NSMinX([[buttons objectAtIndex: i - 1] frame]))
          {
            ok = NO;
          }
      }
    PASS(ok, "the buttons are side by side, the first one rightmost, under the "
      "checkbox that has no room beside them, each with its own tag");

    /* --- 2. With room beside the buttons, the checkbox is level with them,
       and the panel keeps its standard width --- */
    {
      NSButton *beside = [[[NSButton alloc] initWithFrame: NSZeroRect] autorelease];
      [beside setButtonType: NSSwitchButton];
      [beside setTitle: @"Apply to All"];
      EauAlertPanel *two = panelWith([NSArray arrayWithObjects: @"OK", @"Cancel", nil], nil,
                                     beside);
      NSArray *row = shownButtons(two);
      BOOL level = [row count] == 2;
      for (NSButton *button in row)
        {
          if (fabs(NSMidY([button frame]) - NSMidY([beside frame])) > 1.0
              || NSMinX([button frame]) < NSMaxX([beside frame]) + METRICS_BUTTON_HORIZ_INTERSPACE)
            {
              level = NO;
            }
        }
      PASS(level && NSMinX([beside frame]) == METRICS_TEXT_LEFT,
        "a checkbox with room beside the buttons is level with them, left of them");
      PASS(NSWidth([[two contentView] bounds]) == METRICS_ALERT_MIN_WIDTH,
        "the panel keeps the standard width");
    }

    /* --- 5. A frame the caller sets after -layout survives laying the
       panel out again before it is shown --- */
    {
      NSRect moved = NSOffsetRect(accRect, 7, -3);
      [accessory setFrame: moved];
      [panel sizePanelToFit];
      PASS(NSEqualRects([accessory frame], moved),
        "an accessory view moved after the layout stays where it was put");
    }

    /* --- 6. Tab reaches the accessory view's controls and the checkbox --- */
    {
      NSView *box = [[[NSView alloc] initWithFrame: NSMakeRect(0, 0, 300, 30)] autorelease];
      NSTextField *field = [[[NSTextField alloc] initWithFrame: NSMakeRect(0, 0, 300, 22)]
                             autorelease];
      NSButton *tick = [[[NSButton alloc] initWithFrame: NSZeroRect] autorelease];
      [tick setButtonType: NSSwitchButton];
      [tick setTitle: @"Apply to All"];
      [box addSubview: field];
      EauAlertPanel *keys = panelWith([NSArray arrayWithObjects: @"OK", @"Cancel", nil], box,
                                      tick);
      NSView *v = [shownButtons(keys) firstObject];
      BOOL sawField = NO, sawCheck = NO, sawOther = NO;
      for (int k = 0; k < 8 && v != nil; k++)
        {
          v = [v nextKeyView];
          sawField = sawField || v == field;
          sawCheck = sawCheck || v == tick;
          sawOther = sawOther || v == [shownButtons(keys) lastObject];
        }
      PASS(sawField, "Tab reaches a control in the accessory view");
      PASS(sawCheck, "Tab reaches the checkbox");
      PASS(sawOther, "and goes on to the other buttons");
    }

    /* --- 4. The panel shows the alert's own checkbox --- */
    [check setState: NSOnState];
    PASS([check state] == NSOnState && [check window] == panel,
      "the checkbox in the panel is the alert's");
  }
  return 0;
}
