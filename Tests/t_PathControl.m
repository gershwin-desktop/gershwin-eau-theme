/* t_PathControl.m - ObjectTesting coverage for the breadcrumbs of a path
 * control under the Eau theme.
 *
 * The rules proven here (behavioral spec, gershwin-eau-theme):
 *
 *  1. The segments stand side by side, outermost folder first, each as wide
 *     as its own icon and name.
 *  2. A chevron stands between two segments, none after the last.
 *  3. A point belongs to the segment it is on, wherever the control is in
 *     its window; beyond the last segment there is nothing to click.
 *  4. A click sends the action once, with the clicked component, its URL,
 *     title and image untouched.
 *  5. When the row is too narrow the folders in the middle get shorter; the
 *     last keeps its full width and stays inside the control.
 *
 * Run with the theme under test, on a scratch display:
 *   DISPLAY=:97 ./obj/t_PathControl -GSTheme $PWD/../Eau.theme
 *
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */
#import <AppKit/AppKit.h>
#import "Testing.h"
#import "AppearanceMetrics.h"

CGFloat GSWScaleFactorValue = 0;

/* Longer than a tagged small string: a file whose string literals all fit
 * into tagged pointers emits no constant string section, and the runtime's
 * section bounds then fail to link. */
static NSString * const kWindowTitle = @"Breadcrumbs of a path control";

static const CGFloat kWide = 700;
static const CGFloat kHeight = 20;

@interface ClickTarget : NSObject
{
@public
  int count;
  NSPathComponentCell *clicked;
}
- (void) pathClicked: (id)sender;
@end

@implementation ClickTarget
- (void) pathClicked: (id)sender
{
  count++;
  clicked = [sender clickedPathComponentCell];
}
@end

static NSArray *componentCells(NSArray *names)
{
  NSMutableArray *cells = [NSMutableArray array];
  NSString *path = @"/";
  NSUInteger i;

  for (i = 0; i < [names count]; i++)
    {
      NSPathComponentCell *cell = [[[NSPathComponentCell alloc] init] autorelease];

      path = [path stringByAppendingPathComponent: [names objectAtIndex: i]];
      [cell setURL: [NSURL fileURLWithPath: path]];
      [cell setImage: [NSImage imageNamed: @"common_Folder"]];
      [cells addObject: cell];
    }
  return cells;
}

static NSRect rectOf(NSPathControl *control, NSUInteger i)
{
  return [[control cell]
    rectOfPathComponentCell: [[control pathComponentCells] objectAtIndex: i]
                  withFrame: [control bounds]
                     inView: control];
}

static NSBitmapImageRep *capture(NSPathControl *control)
{
  NSBitmapImageRep *rep;

  [control display];
  rep = [control bitmapImageRepForCachingDisplayInRect: [control bounds]];
  [control cacheDisplayInRect: [control bounds] toBitmapImageRep: rep];
  return rep;
}

/* How many pixels between two x positions of the control differ from the
 * background. */
static int inkBetween(NSPathControl *control, NSBitmapImageRep *rep, CGFloat from, CGFloat to)
{
  CGFloat scale = [rep pixelsWide] / NSWidth([control bounds]);
  NSColor *background = [[rep colorAtX: [rep pixelsWide] - 1 y: 0]
    colorUsingColorSpaceName: NSCalibratedRGBColorSpace];
  int ink = 0;
  NSInteger x, y;

  for (x = (NSInteger)ceil(from * scale); x < (NSInteger)floor(to * scale) && x < [rep pixelsWide]; x++)
    {
      for (y = 0; y < [rep pixelsHigh]; y++)
        {
          NSColor *c = [[rep colorAtX: x y: y]
            colorUsingColorSpaceName: NSCalibratedRGBColorSpace];

          if (fabs([c redComponent] - [background redComponent]) > 0.03)
            {
              ink++;
            }
        }
    }
  return ink;
}

/* The width of the gap, chevron and gap that end every segment but the
 * last. */
static CGFloat separatorWidth(void)
{
  return METRICS_PATH_CHEVRON_WIDTH + 2 * METRICS_SPACE_8;
}

static void click(NSPathControl *control, NSPoint p)
{
  NSWindow *window = [control window];
  NSEvent *event = [NSEvent mouseEventWithType: NSLeftMouseDown
                                      location: [control convertPoint: p toView: nil]
                                 modifierFlags: 0
                                     timestamp: 0
                                  windowNumber: [window windowNumber]
                                       context: [window graphicsContext]
                                   eventNumber: 0
                                    clickCount: 1
                                      pressure: 1.0];

  [control mouseDown: event];
}

int main(void)
{
  NSAutoreleasePool *arp = [NSAutoreleasePool new];
  NSWindow *window;
  NSPathControl *control;
  NSArray *names = [NSArray arrayWithObjects: @"Users", @"A rather long folder name",
    @"Documents and more documents", @"Current folder", nil];
  NSArray *cells;
  ClickTarget *target = [ClickTarget new];
  NSUInteger i, count = [names count];

  [NSApplication sharedApplication];

  window = [[NSWindow alloc]
    initWithContentRect: NSMakeRect(100, 100, kWide + 200, 60)
              styleMask: NSBorderlessWindowMask
                backing: NSBackingStoreBuffered
                  defer: NO];
  [window setTitle: kWindowTitle];
  /* Away from the window's left edge, where a point of the window is not
   * also a point of the control. */
  control = [[NSPathControl alloc] initWithFrame: NSMakeRect(150, 20, kWide, kHeight)];
  cells = componentCells(names);
  [control setPathComponentCells: cells];
  [control setTarget: target];
  [control setAction: @selector(pathClicked:)];
  [[window contentView] addSubview: control];
  [window orderFront: nil];

  START_SET("segment order")
  BOOL adjacent = YES;
  NSDictionary *attrs = [NSDictionary dictionaryWithObject: METRICS_FONT_SYSTEM_REGULAR_11
                                                    forKey: NSFontAttributeName];

  for (i = 1; i < count; i++)
    {
      if (fabs(NSMinX(rectOf(control, i)) - NSMaxX(rectOf(control, i - 1))) > 0.01)
        {
          adjacent = NO;
        }
    }
  PASS(NSMinX(rectOf(control, 0)) == 0, "the outermost folder starts the row");
  PASS(adjacent, "each segment starts where the one before it ends");
  PASS(NSWidth(rectOf(control, 1)) > NSWidth(rectOf(control, 0)) + METRICS_SPACE_24,
    "a long name gets a wider segment than a short one (%g, %g)",
    NSWidth(rectOf(control, 1)), NSWidth(rectOf(control, 0)));
  PASS(fabs(NSWidth(rectOf(control, count - 1)) - METRICS_PATH_ICON_SIDE - METRICS_SPACE_8
            - ceil([[names lastObject] sizeWithAttributes: attrs].width)) < 0.01,
    "the last segment is as wide as its icon and small system font name");
  END_SET("segment order")

  START_SET("chevrons")
  NSBitmapImageRep *rep = capture(control);

  for (i = 0; i + 1 < count; i++)
    {
      CGFloat right = NSMaxX(rectOf(control, i));

      PASS(inkBetween(control, rep, right - separatorWidth() + METRICS_SPACE_8 - 1,
                      right - METRICS_SPACE_8 + 1) > 0,
        "a chevron follows segment %d", (int)i);
      PASS(inkBetween(control, rep, right - METRICS_SPACE_8 + 2, right - 1) == 0,
        "there is space after chevron %d", (int)i);
    }
  PASS(inkBetween(control, rep, NSMaxX(rectOf(control, count - 1)) + 1, kWide - 1) == 0,
    "nothing follows the last segment");
  END_SET("chevrons")

  START_SET("which segment a point hits")
  for (i = 0; i < count; i++)
    {
      NSRect r = rectOf(control, i);
      NSPathComponentCell *hit = [[control cell]
        pathComponentCellAtPoint: NSMakePoint(NSMidX(r), NSMidY(r))
                       withFrame: [control bounds]
                          inView: control];

      PASS(hit == [cells objectAtIndex: i], "the middle of segment %d is that segment", (int)i);
      target->count = 0;
      target->clicked = nil;
      click(control, NSMakePoint(NSMidX(r), NSMidY(r)));
      PASS(target->count == 1 && target->clicked == [cells objectAtIndex: i],
        "a click on segment %d sends the action with it", (int)i);
    }
  PASS([[control cell] pathComponentCellAtPoint: NSMakePoint(kWide - 2, kHeight / 2)
                                      withFrame: [control bounds]
                                         inView: control] == nil,
    "there is no segment beyond the last");
  PASS([[[[cells objectAtIndex: 1] URL] path] isEqual: @"/Users/A rather long folder name"]
       && [[cells objectAtIndex: 1] image] != nil
       && [[[cells objectAtIndex: 1] stringValue] length] == 0,
    "drawing and clicking leave URL, image and title as they were");
  END_SET("which segment a point hits")

  START_SET("a title of its own")
  CGFloat before = NSWidth(rectOf(control, 0));

  [[cells objectAtIndex: 0] setStringValue: @"Home folder of somebody"];
  PASS(NSWidth(rectOf(control, 0)) > before + METRICS_SPACE_24,
    "a component's title is shown instead of its file name");
  [[cells objectAtIndex: 0] setStringValue: @""];
  END_SET("a title of its own")

  START_SET("too narrow")
  CGFloat first = NSWidth(rectOf(control, 0));
  CGFloat middle1 = NSWidth(rectOf(control, 1));
  CGFloat middle2 = NSWidth(rectOf(control, 2));
  CGFloat last = NSWidth(rectOf(control, count - 1));
  CGFloat narrow = floor(NSMaxX(rectOf(control, count - 1)) - 100);
  NSBitmapImageRep *rep;
  int ends;

  [control setFrameSize: NSMakeSize(narrow, kHeight)];
  PASS(NSWidth(rectOf(control, 1)) < middle1 && NSWidth(rectOf(control, 2)) < middle2,
    "the long names in the middle get shorter (%g of %g, %g of %g)",
    NSWidth(rectOf(control, 1)), middle1, NSWidth(rectOf(control, 2)), middle2);
  PASS(NSWidth(rectOf(control, 0)) == first, "the first keeps its width while the middle can give");
  PASS(NSWidth(rectOf(control, count - 1)) == last
       && NSMaxX(rectOf(control, count - 1)) <= narrow,
    "the last keeps its width inside the control");
  rep = capture(control);
  ends = inkBetween(control, rep, NSMaxX(rectOf(control, 1)) - separatorWidth(),
                    NSMaxX(rectOf(control, 1)) - separatorWidth() + METRICS_SPACE_8 - 1);
  PASS(ends == 0, "a shortened name does not run into its chevron (%d)", ends);

  [control setFrameSize: NSMakeSize(last + 10, kHeight)];
  PASS(NSWidth(rectOf(control, count - 1)) == last
       && NSMaxX(rectOf(control, count - 1)) <= last + 10,
    "the last is whole even when nothing else has room");
  PASS(NSIsEmptyRect(rectOf(control, 0)), "the outermost folders give way then");
  END_SET("too narrow")

  START_SET("no components")
  [control setPathComponentCells: [NSArray array]];
  target->count = 0;
  target->clicked = nil;
  click(control, NSMakePoint(5, 5));
  PASS(target->clicked == nil, "a click on an empty path has no component");
  END_SET("no components")

  [arp release];
  return 0;
}
