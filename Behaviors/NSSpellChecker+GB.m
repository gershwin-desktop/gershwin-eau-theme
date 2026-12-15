/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

/* NSSpellChecker+GB.m - the spelling panel laid out by the interface metrics
 *
 * The panel comes from a nib with 9 px edges, buttons of three different
 * sizes and no room for translated titles.  Here it gets the Eau content
 * margins (24 px at the sides, 15 px at the top, 20 px at the bottom), buttons
 * 20 px high and of equal width, and 12 px between the groups.
 */

#import <AppKit/AppKit.h>
#import <objc/runtime.h>

static const CGFloat kMargin = 24.0;
static const CGFloat kTopMargin = 15.0;
static const CGFloat kBottomMargin = 20.0;
/* 20 px between groups, 16 px between rows of controls, 8 px between a
   list and the field under it */
static const CGFloat kSectionGap = 20.0;
static const CGFloat kRowGap = 16.0;
static const CGFloat kControlGap = 8.0;
static const CGFloat kButtonGap = 12.0;
static const CGFloat kButtonHeight = 20.0;
static const CGFloat kFieldHeight = 22.0;
static const CGFloat kBrowserHeight = 100.0;
static const CGFloat kPanelWidth = 300.0;
static const CGFloat kHeaderHeight = 16.0;

static char kLaidOutKey;

@interface NSSpellChecker (GBLayout)
- (NSPanel *) gb_spellingPanel;
@end

@implementation NSSpellChecker (GBLayout)

+ (void) load
{
  Method orig = class_getInstanceMethod([NSSpellChecker class],
                                        @selector(spellingPanel));
  Method swiz = class_getInstanceMethod([NSSpellChecker class],
                                        @selector(gb_spellingPanel));

  if (orig != NULL && swiz != NULL)
    {
      method_exchangeImplementations(orig, swiz);
    }
}

static NSComparisonResult
topRowFirst(NSView *a, NSView *b, void *context)
{
  CGFloat ya = NSMinY([a frame]);
  CGFloat yb = NSMinY([b frame]);

  if (fabs(ya - yb) > 4)
    {
      return ya > yb ? NSOrderedAscending : NSOrderedDescending;
    }
  return NSMinX([a frame]) < NSMinX([b frame])
    ? NSOrderedAscending : NSOrderedDescending;
}

- (void) gb_layOutSpellingPanel: (NSPanel *)panel
{
  NSView *content = [panel contentView];
  NSMutableArray *buttons = [NSMutableArray array];
  NSBox *box = nil;
  NSBrowser *browser = nil;
  NSTextField *field = nil;
  NSView *sub;
  NSString *boxTitle;
  CGFloat width = kPanelWidth - 2 * kMargin;
  CGFloat buttonWidth = floor((width - kButtonGap) / 2);
  CGFloat boxHeight = kFieldHeight + kRowGap + kButtonHeight;
  CGFloat height, y;
  NSUInteger i;

  for (sub in [content subviews])
    {
      if ([sub isKindOfClass: [NSBox class]])
        {
          box = (NSBox *)sub;
        }
      else if ([sub isKindOfClass: [NSBrowser class]])
        {
          browser = (NSBrowser *)sub;
        }
      else if ([sub isKindOfClass: [NSButton class]])
        {
          [buttons addObject: sub];
        }
      else if ([sub isMemberOfClass: [NSTextField class]])
        {
          field = (NSTextField *)sub;
        }
    }
  if (box == nil || browser == nil || field == nil || [buttons count] != 4)
    {
      return;
    }
  [buttons sortUsingFunction: topRowFirst context: NULL];
  boxTitle = [box title];

  height = kTopMargin + kHeaderHeight + kControlGap + boxHeight + kSectionGap + kBrowserHeight
           + kControlGap + kFieldHeight + kSectionGap + 2 * kButtonHeight
           + kButtonGap + kBottomMargin;
  [panel setContentSize: NSMakeSize(kPanelWidth, height)];
  [panel setMinSize: [panel frame].size];

  /* from the top down */
  y = height - kTopMargin - kHeaderHeight - kControlGap - boxHeight;
  /* a group box would put its edge 6 px from the controls; the group is
     kept by spacing and the title instead */
  [box setBorderType: NSNoBorder];
  [box setTitlePosition: NSNoTitle];
  [box setContentViewMargins: NSZeroSize];
  [box setFrame: NSMakeRect(kMargin, y, width, boxHeight)];
  {
    /* the box's own title is indented from its content; a label aligned with
       the controls takes its place, 8 px above them */
    NSTextField *header = [[NSTextField alloc] initWithFrame:
      NSMakeRect(kMargin, y + boxHeight + kControlGap, width, kHeaderHeight)];

    [header setBezeled: NO];
    [header setDrawsBackground: NO];
    [header setEditable: NO];
    [header setSelectable: NO];
    [header setFont: [NSFont systemFontOfSize: 11]];
    [header setStringValue: boxTitle];
    [header setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
    [content addSubview: header];
  }
  [box setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
  {
    NSView *inner = [box contentView];
    /* the box makes its content view a few px wider than itself, which
       clipped the pop-up and the right button; the box width is used */
    NSRect bounds = NSMakeRect(0, 0, width, NSHeight([inner bounds]));
    NSArray *items = [inner subviews];
    NSPopUpButton *popup = nil;
    NSMutableArray *innerButtons = [NSMutableArray array];
    CGFloat innerButtonWidth = floor((NSWidth(bounds) - kButtonGap) / 2);

    for (sub in items)
      {
        if ([sub isKindOfClass: [NSPopUpButton class]])
          {
            popup = (NSPopUpButton *)sub;
          }
        else if ([sub isKindOfClass: [NSButton class]])
          {
            [innerButtons addObject: sub];
          }
      }
    [innerButtons sortUsingFunction: topRowFirst context: NULL];
    [inner setFrame: NSMakeRect(0, 0, width, NSHeight(bounds))];
    [popup setFrame: NSMakeRect(0, kButtonHeight + kRowGap,
                                NSWidth(bounds), kFieldHeight)];
    [popup setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
    for (i = 0; i < [innerButtons count]; i++)
      {
        NSView *button = [innerButtons objectAtIndex: i];

        [button setFrame: NSMakeRect(i * (innerButtonWidth + kButtonGap), 0,
                                     innerButtonWidth, kButtonHeight)];
        [button setAutoresizingMask: NSViewWidthSizable | NSViewMaxYMargin];
      }
  }

  y -= kSectionGap + kBrowserHeight;
  /* the empty column title would sit between the group above and the list */
  [browser setTitled: NO];
  /* a scroller with nothing to scroll is only a stray strip */
  for (sub in [browser subviews])
    {
      if ([sub isKindOfClass: [NSScrollView class]])
        {
          [(NSScrollView *)sub setAutohidesScrollers: YES];
        }
    }
  [browser setFrame: NSMakeRect(kMargin, y, width, kBrowserHeight)];
  [browser setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];

  y -= kControlGap + kFieldHeight;
  [field setFrame: NSMakeRect(kMargin, y, width, kFieldHeight)];
  [field setAutoresizingMask: NSViewWidthSizable | NSViewMaxYMargin];

  for (i = 0; i < 4; i++)
    {
      NSView *button = [buttons objectAtIndex: i];
      BOOL right = (i % 2 == 1);
      CGFloat rowY = (i < 2) ? kBottomMargin + kButtonHeight + kButtonGap
                             : kBottomMargin;

      [button setFrame: NSMakeRect(kMargin + (right ? buttonWidth + kButtonGap : 0),
                                   rowY, buttonWidth, kButtonHeight)];
      [button setAutoresizingMask:
        (right ? NSViewMinXMargin : NSViewMaxXMargin) | NSViewMaxYMargin];
    }
}

- (NSPanel *) gb_spellingPanel
{
  NSPanel *panel = (NSPanel *)[self gb_spellingPanel];

  if (panel != nil && objc_getAssociatedObject(panel, &kLaidOutKey) == nil)
    {
      objc_setAssociatedObject(panel, &kLaidOutKey, @YES,
                               OBJC_ASSOCIATION_RETAIN_NONATOMIC);
      [self gb_layOutSpellingPanel: panel];
    }
  return panel;
}

@end
