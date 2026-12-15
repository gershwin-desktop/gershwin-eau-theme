/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

/* GSCharacterPanel+GB.m - the character panel laid out by the interface metrics
 *
 * libs-gui puts the table 9 px from the window edges and the search field
 * under it with no gap.  Here both get the Eau content margins (24 px at the
 * sides, 15 px at the top, 20 px at the bottom) and 12 px between them, and
 * keep them while the panel is resized.
 */

#import <AppKit/AppKit.h>
#import <objc/runtime.h>

static const CGFloat kMargin = 24.0;
static const CGFloat kTopMargin = 15.0;
static const CGFloat kBottomMargin = 20.0;
static const CGFloat kSectionGap = 16.0;
static const CGFloat kFieldHeight = 22.0;
static const CGFloat kPanelWidth = 440.0;
static const CGFloat kPanelHeight = 420.0;

static char kLaidOutKey;

@interface NSPanel (GBCharacterLayout)
- (id) gb_characterInit;
@end

@implementation NSPanel (GBCharacterLayout)

+ (void) gb_exchangeCharacterPanelInit
{
  Class cls = objc_getClass("GSCharacterPanel");
  Method orig = class_getInstanceMethod(cls, @selector(init));
  Method swiz = class_getInstanceMethod([NSPanel class],
                                        @selector(gb_characterInit));

  /* The replacement lives on NSPanel so it can be written as a category; it
     is copied to the character panel class before the swap. */
  if (cls == Nil || orig == NULL || swiz == NULL)
    {
      return;
    }
  if (class_addMethod(cls, @selector(gb_characterInit),
                      method_getImplementation(swiz),
                      method_getTypeEncoding(swiz)))
    {
      method_exchangeImplementations(orig,
        class_getInstanceMethod(cls, @selector(gb_characterInit)));
    }
}

- (id) gb_characterInit
{
  id panel = [self gb_characterInit];
  NSView *content;
  NSScrollView *scroll = nil;
  NSSearchField *search = nil;
  NSView *sub;

  if (panel == nil || objc_getAssociatedObject(panel, &kLaidOutKey) != nil)
    {
      return panel;
    }
  objc_setAssociatedObject(panel, &kLaidOutKey, @YES,
                           OBJC_ASSOCIATION_RETAIN_NONATOMIC);

  content = [panel contentView];
  for (sub in [content subviews])
    {
      if ([sub isKindOfClass: [NSScrollView class]])
        {
          scroll = (NSScrollView *)sub;
        }
      else if ([sub isKindOfClass: [NSSearchField class]])
        {
          search = (NSSearchField *)sub;
        }
    }
  if (scroll == nil || search == nil)
    {
      return panel;
    }

  [panel setContentSize: NSMakeSize(kPanelWidth, kPanelHeight)];
  [panel setMinSize: [panel frame].size];
  [search setFrame: NSMakeRect(kMargin, kBottomMargin,
                               kPanelWidth - 2 * kMargin, kFieldHeight)];
  [search setAutoresizingMask: NSViewWidthSizable | NSViewMaxYMargin];
  [scroll setFrame: NSMakeRect(kMargin,
                               kBottomMargin + kFieldHeight + kSectionGap,
                               kPanelWidth - 2 * kMargin,
                               kPanelHeight - kTopMargin - kBottomMargin
                               - kFieldHeight - kSectionGap)];
  [scroll setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  [scroll setHasHorizontalScroller: NO];

  /* Four columns in a 24 px margined table would run past the right edge and
     hide the code and block names behind a horizontal scroller; the widths
     add up to the table width less the vertical scroller. */
  if ([[scroll documentView] isKindOfClass: [NSTableView class]])
    {
      NSTableView *table = (NSTableView *)[scroll documentView];
      NSDictionary *widths = @{ @"char": @36, @"name": @134, @"code": @72,
                                @"block": @100 };

      for (NSTableColumn *column in [table tableColumns])
        {
          NSNumber *width = [widths objectForKey: [column identifier]];

          if (width != nil)
            {
              [column setWidth: [width floatValue]];
            }
        }
    }
  return panel;
}

@end

@interface GBCharacterPanelLoader : NSObject
@end

@implementation GBCharacterPanelLoader

+ (void) load
{
  [NSPanel gb_exchangeCharacterPanelInit];
}

@end
