/* t_AlertPanelTightButton.m - ObjectTesting coverage for the exception to
 * the equal widths of an alert panel's buttons.
 *
 * The rules proven here (behavioral spec, gershwin-eau-theme):
 *
 *  1. Buttons whose titles all have room keep one width, the widest one's.
 *  2. A title that would nearly fill its button gets the room of a
 *     comfortable button: the buttons with short titles give up width for
 *     it, never below the standard minimum width ("Stopp" next to "Alle
 *     überspringen").
 *  3. The row keeps the width the equal buttons had, so the panel does not
 *     change size.
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */
#import "AppearanceMetrics.h"
#import "NSAlert+Eau.h"
#import "Testing.h"
#import <AppKit/AppKit.h>
#import <objc/runtime.h>

static id panelIvar(EauAlertPanel *panel, const char *name)
{
  Ivar ivar = class_getInstanceVariable([panel class], name);

  if (ivar == NULL) {
    return nil;
  }
  return object_getIvar(panel, ivar);
}

/* A themed panel with the given button titles, the default button first,
 * laid out as -setButtons: does it. */
static EauAlertPanel *panelWithButtonTitles(NSArray *titles)
{
  EauAlertPanel *panel = [[EauAlertPanel alloc] init];
  NSMutableArray *buttons = [NSMutableArray array];

  [panel setTitleBar:@""
                icon:nil
               title:@"Der Vorgang kann nicht abgeschlossen werden."
             message:@"Cannot open file for writing: Read-only file system."];
  for (NSString *title in titles) {
    NSButton *button = [[NSButton alloc] init];
    [button setTitle:title];
    [buttons addObject:button];
    [button release];
  }
  [panel setButtons:buttons];
  return [panel autorelease];
}

/* The default, alternate and other button of a panel. */
static NSArray *panelButtons(EauAlertPanel *panel)
{
  return [NSArray arrayWithObjects:panelIvar(panel, "defButton"), panelIvar(panel, "altButton"),
                                   panelIvar(panel, "othButton"), nil];
}

static CGFloat titleWidth(NSButton *button)
{
  return [[button font] widthOfString:[button title]];
}

/* From the left edge of the leftmost button to the right edge of the
 * rightmost one. */
static CGFloat rowWidth(NSArray *buttons)
{
  CGFloat left = CGFLOAT_MAX;
  CGFloat right = 0.0;

  for (NSButton *button in buttons) {
    left = MIN(left, NSMinX([button frame]));
    right = MAX(right, NSMaxX([button frame]));
  }
  return right - left;
}

int main(void)
{
  @autoreleasepool {
    [NSApplication sharedApplication];

    /* --- 1. Titles with room: one width --- */
    {
      NSArray *buttons = panelButtons(
          panelWithButtonTitles([NSArray arrayWithObjects:@"Skip", @"Skip All", @"Stop", nil]));
      CGFloat width = NSWidth([[buttons objectAtIndex:0] frame]);

      PASS(NSWidth([[buttons objectAtIndex:1] frame]) == width &&
               NSWidth([[buttons objectAtIndex:2] frame]) == width,
           "buttons whose titles have room are equally wide");
    }

    /* --- 2. and 3. A title that would fill its button --- */
    {
      NSArray *buttons = panelButtons(panelWithButtonTitles(
          [NSArray arrayWithObjects:@"Überspringen", @"Alle überspringen", @"Stopp", nil]));
      NSButton *skip = [buttons objectAtIndex:0];
      NSButton *skipAll = [buttons objectAtIndex:1];
      NSButton *stop = [buttons objectAtIndex:2];
      CGFloat equalWidth = METRICS_BUTTON_MIN_WIDTH;
      CGFloat equalRow;

      /* The equal width: the widest title fitted in the panel's font. */
      for (NSButton *button in buttons) {
        NSButton *fitted = [[[NSButton alloc] init] autorelease];

        [fitted setFont:[button font]];
        [fitted setTitle:[button title]];
        [fitted sizeToFit];
        equalWidth = MAX(equalWidth, NSWidth([fitted frame]));
      }
      equalRow = 3 * equalWidth + 2 * METRICS_BUTTON_VERT_INTERSPACE;

      PASS(NSWidth([skipAll frame]) >= titleWidth(skipAll) + 2 * METRICS_BUTTON_TITLE_MIN_MARGIN,
           "a title that would fill its button gets a comfortable margin");
      PASS(NSWidth([stop frame]) < NSWidth([skipAll frame]) &&
               NSWidth([stop frame]) >= METRICS_BUTTON_MIN_WIDTH,
           "a short title gives up width for it, but not below the minimum");
      PASS(NSWidth([skip frame]) >= titleWidth(skip) + 2 * METRICS_BUTTON_TITLE_MIN_MARGIN,
           "the button that gives up width keeps a comfortable margin too");
      PASS(fabs(rowWidth(buttons) - equalRow) < 0.5,
           "the row keeps the width of the equal buttons");
      {
        NSRect first[3];
        BOOL same = YES;
        int i;

        for (i = 0; i < 3; i++) {
          first[i] = [[buttons objectAtIndex:i] frame];
        }
        [(EauAlertPanel *)[skip window] sizePanelToFit];
        for (i = 0; i < 3; i++) {
          same = same && NSEqualRects(first[i], [[buttons objectAtIndex:i] frame]);
        }
        PASS(same, "laying the panel out again keeps the widths");
      }
      PASS(NSMaxX([skipAll frame]) + METRICS_BUTTON_VERT_INTERSPACE <= NSMinX([skip frame]) + 0.5 &&
               NSMaxX([stop frame]) + METRICS_BUTTON_VERT_INTERSPACE <=
                   NSMinX([skipAll frame]) + 0.5,
           "the buttons keep their spacing");
    }
  }
  return 0;
}
