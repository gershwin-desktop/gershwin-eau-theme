/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

/* NSColorPanel+GB.m - the color panel laid out by the interface metrics
 *
 * libs-gui builds the panel at 200 x 270 with 4 px edges, an opacity slider
 * that prints its title across the track, a divider that can be dragged over
 * the picker and 12 px swatches stuck to the window edge.  Here the panel
 * gets the Eau content margins, a label beside the opacity slider and a fixed
 * swatch row.  The split view stays in place (the accessory view is added to
 * it), but it no longer shows a divider and places its panes itself: swatches
 * at the bottom, then the accessory view, the picker above.
 */

#import <AppKit/AppKit.h>
#import <objc/runtime.h>

/* Values of AppearanceMetrics.h: content margins 24 px at the sides, 15 px
   at the top, 20 px at the bottom. */
static const CGFloat kMargin = 24.0;
static const CGFloat kTopMargin = 15.0;
static const CGFloat kBottomMargin = 20.0;
/* 16 px between rows of controls, 20 px between groups */
static const CGFloat kRowGap = 16.0;
static const CGFloat kGroupGap = 20.0;
static const CGFloat kControlGap = 8.0;
static const CGFloat kMagnifyWidth = 40.0;
static const CGFloat kRowHeight = 28.0;
static const CGFloat kModeHeight = 32.0;
static const CGFloat kSliderHeight = 16.0;
static const CGFloat kSwatchSize = 16.0;
static const NSUInteger kSwatchCount = 14;
static const CGFloat kGlassSize = 18.0;
static const CGFloat kPanelWidth = 320.0;
static const CGFloat kPanelHeight = 456.0;
static const CGFloat kSwatchRowHeight = kBottomMargin + kSwatchSize
                                        + kGroupGap;
static const NSInteger kLabelTag = 7311;

static char kLaidOutKey;

@interface GBColorPanelSplitView : NSSplitView
@end

static NSString *GBColorString(NSString *key)
{
  return [[NSBundle bundleForClass: [GBColorPanelSplitView class]]
    localizedStringForKey: key value: key table: @"ColorPanel"];
}

/* Subclass of the panel's split view without ivars, so the existing view
   changes class in place and keeps every reference libs-gui holds to it. */
@implementation GBColorPanelSplitView

- (CGFloat) dividerThickness
{
  return 0.0;
}

- (void) drawDividerInRect: (NSRect)rect
{
}

- (void) adjustSubviews
{
  NSArray *panes = [self subviews];
  NSRect bounds = [self bounds];
  CGFloat height = NSHeight(bounds);
  CGFloat used = kSwatchRowHeight;
  BOOL flipped = [self isFlipped];
  NSUInteger i;

  /* pane 0 is the picker, pane 1 the swatches, a later one the accessory */
  if ([panes count] < 2)
    {
      return;
    }
  /* NSSplitView is flipped: y runs downward from the top edge. */
  [[panes objectAtIndex: 1] setFrame:
    NSMakeRect(0, flipped ? height - kSwatchRowHeight : 0,
               NSWidth(bounds), kSwatchRowHeight)];
  {
    /* the row spans the content width from edge to edge, however wide the
       panel is */
    NSUInteger n = 0;
    CGFloat span = NSWidth(bounds) - 2 * kMargin - kSwatchSize;

    for (NSView *well in [[panes objectAtIndex: 1] subviews])
      {
        if ([well isKindOfClass: [NSColorWell class]])
          {
            [well setFrame: NSMakeRect(kMargin + round(n * span / (kSwatchCount - 1)),
                                       kBottomMargin, kSwatchSize, kSwatchSize)];
            n++;
          }
      }
  }
  for (i = 2; i < [panes count]; i++)
    {
      NSView *accessory = [panes objectAtIndex: i];
      NSRect frame = [accessory frame];

      frame.origin.x = floor((NSWidth(bounds) - NSWidth(frame)) / 2);
      frame.origin.y = flipped
        ? height - used - kControlGap - NSHeight(frame)
        : used + kControlGap;
      [accessory setFrame: frame];
      used += NSHeight(frame) + 2 * kControlGap;
    }
  [[panes objectAtIndex: 0] setFrame:
    NSMakeRect(0, flipped ? 0 : used, NSWidth(bounds),
               MAX(0, height - used))];
}

- (void) resizeSubviewsWithOldSize: (NSSize)oldSize
{
  [self adjustSubviews];
}

@end

@interface NSColorPanel (GBLayout)
- (id) gb_createdPanel;
- (void) gb_setShowsAlpha: (BOOL)flag;
- (void) gb_layOutPanel;
- (void) gb_layOutPickerPane;
@end

@implementation NSColorPanel (GBLayout)

+ (void) load
{
  Class cls = [NSColorPanel class];
  Method orig = class_getInstanceMethod(cls, @selector(init));
  Method swiz = class_getInstanceMethod(cls, @selector(gb_createdPanel));
  Method origAlpha = class_getInstanceMethod(cls, @selector(setShowsAlpha:));
  Method swizAlpha = class_getInstanceMethod(cls, @selector(gb_setShowsAlpha:));

  if (orig != NULL && swiz != NULL)
    {
      method_exchangeImplementations(orig, swiz);
    }
  if (origAlpha != NULL && swizAlpha != NULL)
    {
      method_exchangeImplementations(origAlpha, swizAlpha);
    }
}

/* The picker pane: opacity row at the bottom (when shown), the picker above. */
- (void) gb_layOutPickerPane
{
  NSView *pane = [_pickerBox superview];
  NSTextField *label = (NSTextField *)[pane viewWithTag: kLabelTag];
  NSRect bounds = [pane bounds];
  CGFloat width = NSWidth(bounds) - 2 * kMargin;
  CGFloat labelWidth = NSWidth([label frame]);
  CGFloat boxY = 0;

  if ([self showsAlpha])
    {
      [label setHidden: NO];
      [label setFrame: NSMakeRect(kMargin, 0, labelWidth, kSliderHeight)];
      [_alphaSlider setFrame:
        NSMakeRect(kMargin + labelWidth + kControlGap, 0,
                   width - labelWidth - kControlGap, kSliderHeight)];
      boxY = kSliderHeight + kRowGap;
    }
  else
    {
      [label setHidden: YES];
    }
  [_pickerBox setFrame: NSMakeRect(kMargin, boxY, width,
                                   MAX(0, NSHeight(bounds) - boxY))];
}

- (id) gb_createdPanel
{
  id panel = [self gb_createdPanel];

  if (panel != nil && objc_getAssociatedObject(panel, &kLaidOutKey) == nil)
    {
      objc_setAssociatedObject(panel, &kLaidOutKey, @YES,
                               OBJC_ASSOCIATION_RETAIN_NONATOMIC);
      [panel gb_layOutPanel];
    }
  return panel;
}

- (void) gb_setShowsAlpha: (BOOL)flag
{
  [self gb_setShowsAlpha: flag];
  if (objc_getAssociatedObject(self, &kLaidOutKey) != nil)
    {
      [self gb_layOutPickerPane];
    }
}

- (void) gb_layOutPanel
{
  NSView *topView = _topView;
  NSView *swatchPane = nil;
  NSView *pickerPane = [_pickerBox superview];
  NSBundle *guiBundle = [NSBundle bundleForClass: [NSColorPanel class]];
  NSTextField *label;
  NSDictionary *attrs;
  CGFloat rowTop, modeTop, rowWidth, cellWidth, labelWidth;
  NSUInteger i;
  NSView *sub;

  if (topView == nil || _splitView == nil || pickerPane == nil)
    {
      return;
    }

  [self setContentSize: NSMakeSize(kPanelWidth, kPanelHeight)];
  /* The wheel only balances at this size and the pickers inside have no
     use for more room, so the panel keeps one size. */
  [self setContentMinSize: [[self contentView] frame].size];
  [self setContentMaxSize: [[self contentView] frame].size];
  [topView setFrame: NSMakeRect(0, 0, kPanelWidth, kPanelHeight)];

  rowWidth = kPanelWidth - 2 * kMargin;
  rowTop = kPanelHeight - kTopMargin;

  [_magnifyButton setFrame: NSMakeRect(kMargin, rowTop - kRowHeight,
                                       kMagnifyWidth, kRowHeight)];
  [_colorWell setFrame:
    NSMakeRect(kMargin + kMagnifyWidth + kControlGap, rowTop - kRowHeight,
               rowWidth - kMagnifyWidth - kControlGap, kRowHeight)];

  /* the glass is a 32 px image; at that size it overflows the button */
  {
    NSImage *glass = [[_magnifyButton image] copy];

    [glass setSize: NSMakeSize(kGlassSize, kGlassSize)];
    [_magnifyButton setImage: glass];
    [_magnifyButton setImagePosition: NSImageOnly];
    [_magnifyButton setToolTip: GBColorString(@"Pick a color from the screen")];
  }
  for (i = 0; i < [_pickers count]; i++)
    {
      NSString *name = NSStringFromClass([[_pickers objectAtIndex: i] class]);
      NSString *tip = nil;

      if ([name isEqualToString: @"GSStandardColorPicker"])
        {
          tip = GBColorString(@"Sliders");
        }
      else if ([name isEqualToString: @"GSNamedColorPicker"])
        {
          tip = GBColorString(@"Color Lists");
        }
      else if ([name isEqualToString: @"GSWheelColorPicker"])
        {
          tip = GBColorString(@"Color Wheel");
        }
      if (tip != nil)
        {
          [_pickerMatrix setToolTip: tip
                            forCell: [_pickerMatrix cellAtRow: 0 column: i]];
        }
    }

  modeTop = rowTop - kRowHeight - kRowGap;
  cellWidth = floor((rowWidth - 2.0) / 3.0);
  [_pickerMatrix setFrame: NSMakeRect(kMargin, modeTop - kModeHeight,
                                      rowWidth, kModeHeight)];
  [_pickerMatrix setCellSize: NSMakeSize(cellWidth, kModeHeight)];

  object_setClass(_splitView, [GBColorPanelSplitView class]);
  [_splitView setFrame: NSMakeRect(0, 0, kPanelWidth,
                                   modeTop - kModeHeight - kGroupGap)];

  /* the pane without the picker box is the one holding the swatches */
  for (sub in [_splitView subviews])
    {
      if (sub != pickerPane)
        {
          swatchPane = sub;
          break;
        }
    }
  for (sub in [swatchPane subviews])
    {
      if ([sub isKindOfClass: [NSColorWell class]])
        {
          [sub setAutoresizingMask: NSViewMaxXMargin | NSViewMaxYMargin];
        }
    }

  /* A slider that prints its own title across the track reads as a glitch;
     the title goes in a label beside it. */
  [_alphaSlider setTitle: @""];
  attrs = @{ NSFontAttributeName: [NSFont systemFontOfSize: 11] };
  label = [[NSTextField alloc] initWithFrame: NSZeroRect];
  [label setBezeled: NO];
  [label setDrawsBackground: NO];
  [label setEditable: NO];
  [label setSelectable: NO];
  [label setFont: [attrs objectForKey: NSFontAttributeName]];
  [label setStringValue:
    [guiBundle localizedStringForKey: @"Opacity" value: @"Opacity" table: nil]];
  labelWidth = ceil([[label stringValue] sizeWithAttributes: attrs].width) + 4;
  [label setFrame: NSMakeRect(kMargin, 0, labelWidth, kSliderHeight)];
  [label setTag: kLabelTag];
  [label setAutoresizingMask: NSViewMaxXMargin | NSViewMaxYMargin];
  [pickerPane addSubview: label];

  [pickerPane setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  [_pickerBox setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  [_alphaSlider setAutoresizingMask: NSViewWidthSizable | NSViewMaxYMargin];

  [(NSSplitView *)_splitView adjustSubviews];
  [self gb_layOutPickerPane];
  [[self contentView] setNeedsDisplay: YES];
}

@end
