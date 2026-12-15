/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

/* NSFontPanel+GB.m - the font panel laid out by the interface metrics
 *
 * libs-gui builds the panel with 8 px edges, a bold white "Size" header that
 * vanishes on the light background, no headers over the other two lists, a
 * draggable divider under the preview and a push-on-off "Preview" button that
 * looks like a second default button.  Here the panel is arranged once, right
 * before libs-gui records its original size (which the accessory view logic
 * relies on): fixed-height preview, a header over every list, Eau margins,
 * the Preview toggle as a checkbox and the Set button last on the right.
 */

#import <AppKit/AppKit.h>
#import <objc/runtime.h>

/* Values of AppearanceMetrics.h: content margins 24 px at the sides, 15 px
   at the top, 20 px at the bottom; normal buttons 20 px high and at least
   100 px wide, 12 px apart. */
static const CGFloat kMargin = 24.0;
static const CGFloat kBottomMargin = 20.0;
static const CGFloat kTitleGap = 15.0;
/* between groups without a group box: 20 px */
static const CGFloat kSectionGap = 20.0;
static const CGFloat kContentButtonGap = 20.0;
static const CGFloat kControlGap = 8.0;
static const CGFloat kButtonGap = 12.0;
static const CGFloat kButtonHeight = 20.0;
static const CGFloat kButtonMinWidth = 100.0;
static const CGFloat kButtonTitleMargin = 16.0;
static const CGFloat kCharacterButtonWidth = 32.0;
static const CGFloat kCheckboxHeight = 18.0;
static const CGFloat kPreviewHeight = 56.0;
static const CGFloat kHeaderHeight = 16.0;
static const CGFloat kFieldHeight = 22.0;
static const CGFloat kSizeColumnWidth = 64.0;
static const CGFloat kPanelMinWidth = 420.0;
static const CGFloat kPanelHeight = 348.0;
static const CGFloat kBottomHeight = kBottomMargin + kButtonHeight
                                     + kContentButtonGap;

static char kLaidOutKey;

/* The cell of the preview draws its text against the top edge; a sample reads
   better centered in the box.  No ivars are added, so the existing cell can
   change class in place and keep everything libs-gui configured on it. */
@interface GBCenteredTextFieldCell : NSTextFieldCell
@end

@implementation GBCenteredTextFieldCell

- (NSRect) titleRectForBounds: (NSRect)bounds
{
  NSRect rect = [super titleRectForBounds: bounds];
  CGFloat textHeight = [self cellSizeForBounds: rect].height;

  if (textHeight < NSHeight(rect))
    {
      rect.origin.y += floor((NSHeight(rect) - textHeight) / 2);
      rect.size.height = textHeight;
    }
  return rect;
}

@end

@interface NSFontPanel (GBLayout)
- (void) gb_getOriginalSize;
@end

@implementation NSFontPanel (GBLayout)

+ (void) load
{
  Method orig = class_getInstanceMethod([NSFontPanel class],
                                        @selector(_getOriginalSize));
  Method swiz = class_getInstanceMethod([NSFontPanel class],
                                        @selector(gb_getOriginalSize));
  if (orig != NULL && swiz != NULL)
    {
      method_exchangeImplementations(orig, swiz);
    }
}

- (NSTextField *) gb_headerWithTitle: (NSString *)title
                               frame: (NSRect)frame
                                mask: (NSUInteger)mask
{
  NSTextField *header = [[NSTextField alloc] initWithFrame: frame];

  [header setBezeled: NO];
  [header setDrawsBackground: NO];
  [header setEditable: NO];
  [header setSelectable: NO];
  [header setFont: [NSFont systemFontOfSize: 11]];
  [header setTextColor: [NSColor controlTextColor]];
  [header setStringValue: title];
  [header setAutoresizingMask: mask];
  return header;
}

- (void) gb_layOutPanel
{
  NSView *content = [self contentView];
  NSView *topArea = _topView;
  NSView *bottomArea = _bottomView;
  NSBundle *guiBundle = [NSBundle bundleForClass: [NSFontPanel class]];
  NSTextField *preview = [content viewWithTag: NSFPPreviewField];
  NSTextField *sizeField = [content viewWithTag: NSFPSizeField];
  NSView *oldSizeTitle = [content viewWithTag: NSFPSizeTitle];
  NSBrowser *familyBrowser = [content viewWithTag: NSFPFamilyBrowser];
  NSBrowser *faceBrowser = [content viewWithTag: NSFPFaceBrowser];
  NSBrowser *sizeBrowser = [content viewWithTag: NSFPSizeBrowser];
  NSButton *revert = [content viewWithTag: NSFPRevertButton];
  NSButton *previewToggle = [content viewWithTag: NSFPPreviewButton];
  NSButton *set = [content viewWithTag: NSFPSetButton];
  NSButton *characters = nil;
  NSSplitView *splitView = nil;
  NSBox *separator = nil;
  NSView *sub;
  CGFloat topHeight, previewY, headerY, listTop, listWidth, columnWidth;
  CGFloat familyX, faceX, sizeX, x;
  CGFloat buttonWidth, panelWidth;

  if (topArea == nil || bottomArea == nil || preview == nil || set == nil
      || sizeField == nil || familyBrowser == nil || faceBrowser == nil
      || sizeBrowser == nil || revert == nil || previewToggle == nil)
    {
      return;
    }

  for (sub in [bottomArea subviews])
    {
      if ([sub isKindOfClass: [NSBox class]])
        {
          separator = (NSBox *)sub;
        }
      else if ([sub isKindOfClass: [NSButton class]] && sub != revert
               && sub != previewToggle && sub != set)
        {
          characters = (NSButton *)sub;
        }
    }
  for (sub in [topArea subviews])
    {
      if ([sub isKindOfClass: [NSSplitView class]])
        {
          splitView = (NSSplitView *)sub;
        }
    }

  /* Titles keep their 16 px on each side in any language; the panel grows
     when the translated row would not fit. */
  [previewToggle setButtonType: NSSwitchButton];
  [previewToggle setState: NSOnState];
  [previewToggle sizeToFit];
  buttonWidth = kButtonMinWidth;
  for (NSButton *button in @[revert, set])
    {
      NSDictionary *attrs = @{ NSFontAttributeName: [button font] };
      CGFloat titleWidth = ceil([[button title] sizeWithAttributes: attrs].width);

      buttonWidth = MAX(buttonWidth, titleWidth + 2 * kButtonTitleMargin);
    }
  panelWidth = MAX(kPanelMinWidth,
                   kMargin + kCharacterButtonWidth + kButtonGap
                   + NSWidth([previewToggle frame]) + kContentButtonGap
                   + 2 * buttonWidth + kButtonGap + kMargin);

  [self setContentSize: NSMakeSize(panelWidth, kPanelHeight)];
  [self setMinSize: [self frame].size];

  /* The panel's split view only offers a divider that cuts the lists short;
     the pieces are placed straight into the top area instead. */
  [preview removeFromSuperview];
  [familyBrowser removeFromSuperview];
  [faceBrowser removeFromSuperview];
  [sizeBrowser removeFromSuperview];
  [sizeField removeFromSuperview];
  [oldSizeTitle removeFromSuperview];
  [splitView removeFromSuperview];
  [separator removeFromSuperview];

  topHeight = kPanelHeight - kBottomHeight;
  [topArea setFrame: NSMakeRect(0, kBottomHeight, panelWidth, topHeight)];
  [topArea setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  [bottomArea setFrame: NSMakeRect(0, 0, panelWidth, kBottomHeight)];
  [bottomArea setAutoresizingMask: NSViewWidthSizable | NSViewMaxYMargin];

  listWidth = panelWidth - 2 * kMargin;
  columnWidth = (listWidth - kSizeColumnWidth - 2 * kControlGap) / 2;
  familyX = kMargin;
  faceX = familyX + columnWidth + kControlGap;
  sizeX = faceX + columnWidth + kControlGap;

  previewY = topHeight - kTitleGap - kPreviewHeight;
  headerY = previewY - kSectionGap - kHeaderHeight;
  listTop = headerY - kControlGap;

  object_setClass([preview cell], [GBCenteredTextFieldCell class]);
  [preview setBezeled: YES];
  [preview setBezelStyle: NSTextFieldSquareBezel];
  [preview setFrame: NSMakeRect(kMargin, previewY, listWidth, kPreviewHeight)];
  [preview setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
  [topArea addSubview: preview];

  [familyBrowser setTitled: NO];
  [faceBrowser setTitled: NO];
  [familyBrowser setFrame: NSMakeRect(familyX, 0, columnWidth, listTop)];
  [faceBrowser setFrame: NSMakeRect(faceX, 0, columnWidth, listTop)];
  [familyBrowser setAutoresizingMask:
    NSViewWidthSizable | NSViewMaxXMargin | NSViewHeightSizable];
  [faceBrowser setAutoresizingMask:
    NSViewWidthSizable | NSViewMinXMargin | NSViewHeightSizable];
  [topArea addSubview: familyBrowser];
  [topArea addSubview: faceBrowser];

  [sizeField setFrame: NSMakeRect(sizeX, listTop - kFieldHeight,
                                  kSizeColumnWidth, kFieldHeight)];
  [sizeField setAutoresizingMask: NSViewMinXMargin | NSViewMinYMargin];
  [sizeBrowser setFrame: NSMakeRect(sizeX, 0, kSizeColumnWidth,
                                    listTop - kFieldHeight - kControlGap)];
  [sizeBrowser setAutoresizingMask: NSViewMinXMargin | NSViewHeightSizable];
  [topArea addSubview: sizeField];
  [topArea addSubview: sizeBrowser];

  /* A scroller that cannot scroll is just a stray gray strip beside a short
     list such as the typefaces. */
  for (NSBrowser *browser in @[familyBrowser, faceBrowser, sizeBrowser])
    {
      for (NSView *inner in [browser subviews])
        {
          if ([inner isKindOfClass: [NSScrollView class]])
            {
              [(NSScrollView *)inner setAutohidesScrollers: YES];
            }
        }
    }

  x = familyX;
  sub = [self gb_headerWithTitle:
    [guiBundle localizedStringForKey: @"Family" value: @"Family" table: nil]
    frame: NSMakeRect(x, headerY, columnWidth, kHeaderHeight)
    mask: NSViewWidthSizable | NSViewMaxXMargin | NSViewMinYMargin];
  [topArea addSubview: sub];
  sub = [self gb_headerWithTitle:
    [guiBundle localizedStringForKey: @"Typeface" value: @"Typeface" table: nil]
    frame: NSMakeRect(faceX, headerY, columnWidth, kHeaderHeight)
    mask: NSViewWidthSizable | NSViewMinXMargin | NSViewMinYMargin];
  [topArea addSubview: sub];
  sub = [self gb_headerWithTitle:
    [guiBundle localizedStringForKey: @"Size" value: @"Size" table: nil]
    frame: NSMakeRect(sizeX, headerY, kSizeColumnWidth, kHeaderHeight)
    mask: NSViewMinXMargin | NSViewMinYMargin];
  [topArea addSubview: sub];

  /* Bottom row: character panel and preview toggle on the left, the buttons
     on the right with the default button last. */
  [set setFrame: NSMakeRect(panelWidth - kMargin - buttonWidth, kBottomMargin,
                            buttonWidth, kButtonHeight)];
  [revert setFrame: NSMakeRect(NSMinX([set frame]) - kButtonGap - buttonWidth,
                               kBottomMargin, buttonWidth, kButtonHeight)];
  [set setAutoresizingMask: NSViewMinXMargin];
  [revert setAutoresizingMask: NSViewMinXMargin];

  x = kMargin;
  if (characters != nil)
    {
      [characters setFrame: NSMakeRect(x, kBottomMargin, kCharacterButtonWidth,
                                       kButtonHeight)];
      [characters setAutoresizingMask: NSViewMaxXMargin];
      x += kCharacterButtonWidth + kButtonGap;
    }
  /* Sized again now that the panel is final: the width measured before the
     content resize cut the last letter off at some scale factors. */
  [previewToggle sizeToFit];
  [previewToggle setFrame: NSMakeRect(x, kBottomMargin + (kButtonHeight - kCheckboxHeight) / 2,
                                      NSWidth([previewToggle frame]),
                                      kCheckboxHeight)];
  [previewToggle setAutoresizingMask: NSViewMaxXMargin];

  [content setNeedsDisplay: YES];
}

- (void) gb_getOriginalSize
{
  if (objc_getAssociatedObject(self, &kLaidOutKey) == nil)
    {
      objc_setAssociatedObject(self, &kLaidOutKey, @YES,
                               OBJC_ASSOCIATION_RETAIN_NONATOMIC);
      [self gb_layOutPanel];
    }
  [self gb_getOriginalSize];
}

@end
