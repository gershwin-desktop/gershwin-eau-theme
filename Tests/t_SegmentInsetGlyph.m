/* t_SegmentInsetGlyph.m - ObjectTesting coverage for glyphs on the selected
 * segment of a segmented control under the Eau theme.
 *
 * The rule proven here (behavioral spec, gershwin-eau-theme):
 *
 *  A selected segment sits on a dark gray inset.  A monochrome glyph on it
 *  is drawn white, like the label text, so it stays readable; unselected
 *  segments keep the dark glyph, a full-color image keeps its colors, and
 *  a selected segment of a disabled control shows a fainter white glyph.
 *
 * Run with the theme under test, on a scratch display, at each scale:
 *   DISPLAY=:97 ./obj/t_SegmentInsetGlyph -GSTheme $PWD/../Eau.theme
 *   DISPLAY=:97 ./obj/t_SegmentInsetGlyph -GSTheme $PWD/../Eau.theme -GSScaleFactor 1.5
 *
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */
#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSTheme.h>
#import "Testing.h"

/* Drawn on demand like the glyphs apps build from paths, in a dark gray. */
@interface GlyphRep : NSImageRep
@end

@implementation GlyphRep
- (BOOL) draw
{
  NSSize s = [self size];

  [[NSColor colorWithCalibratedWhite: 0.2 alpha: 1.0] set];
  NSRectFill(NSMakeRect(0, 0, s.width, s.height));
  return YES;
}
@end

static NSImage *glyph(void)
{
  NSImage *image = [[NSImage alloc] initWithSize: NSMakeSize(12, 12)];
  GlyphRep *rep = [[GlyphRep alloc] init];

  [rep setSize: NSMakeSize(12, 12)];
  [image addRepresentation: rep];
  [rep release];
  return [image autorelease];
}

static NSImage *redSquare(void)
{
  NSImage *image = [[NSImage alloc] initWithSize: NSMakeSize(12, 12)];

  [image lockFocus];
  [[NSColor colorWithCalibratedRed: 0.9 green: 0.1 blue: 0.1 alpha: 1] set];
  NSRectFill(NSMakeRect(0, 0, 12, 12));
  [image unlockFocus];
  return [image autorelease];
}

static NSSegmentedControl *control(NSView *parent, CGFloat y, NSImage *image)
{
  NSSegmentedControl *c = [[NSSegmentedControl alloc]
    initWithFrame: NSMakeRect(10, y, 120, 24)];
  NSInteger i;

  [c setSegmentCount: 3];
  for (i = 0; i < 3; i++)
    {
      [c setWidth: 40 forSegment: i];
      [c setImage: image forSegment: i];
    }
  [c setSelectedSegment: 0];
  [parent addSubview: c];
  [c release];
  return c;
}

/* The color at the center of one segment's image, read back from screen. */
static NSColor *centerOfSegment(NSSegmentedControl *c, NSInteger segment)
{
  NSBitmapImageRep *rep;
  NSRect bounds = [c bounds];
  NSInteger x, y;

  [c display];
  rep = [c bitmapImageRepForCachingDisplayInRect: bounds];
  [c cacheDisplayInRect: bounds toBitmapImageRep: rep];
  x = (NSInteger)((40 * segment + 20) / NSWidth(bounds) * [rep pixelsWide]);
  y = [rep pixelsHigh] / 2;
  return [[rep colorAtX: x y: y]
           colorUsingColorSpaceName: NSCalibratedRGBColorSpace];
}

int main(void)
{
  NSAutoreleasePool *arp = [NSAutoreleasePool new];
  NSWindow *window;
  NSView *content;
  NSSegmentedControl *glyphs, *colors, *disabled;
  NSColor *c;

  [NSApplication sharedApplication];
  PASS([[[GSTheme theme] name] isEqualToString: @"Eau"],
       "Eau theme is active (%s)", [[[GSTheme theme] name] UTF8String]);

  window = [[NSWindow alloc] initWithContentRect: NSMakeRect(100, 100, 140, 110)
                                       styleMask: NSTitledWindowMask
                                         backing: NSBackingStoreBuffered
                                           defer: NO];
  /* Also keeps one constant string out of the small-object range; without
     one the link fails on an empty __objc_constant_string section. */
  [window setTitle: @"Segment inset glyph"];
  content = [window contentView];
  glyphs = control(content, 76, glyph());
  colors = control(content, 43, redSquare());
  disabled = control(content, 10, glyph());
  [disabled setEnabled: NO];
  [window orderFront: nil];

  c = centerOfSegment(glyphs, 0);
  PASS([c redComponent] > 0.9 && [c greenComponent] > 0.9 && [c blueComponent] > 0.9,
       "a glyph on the selected segment is white (%.2f %.2f %.2f)",
       [c redComponent], [c greenComponent], [c blueComponent]);

  c = centerOfSegment(glyphs, 1);
  PASS([c redComponent] < 0.35,
       "a glyph on an unselected segment stays dark (%.2f)", [c redComponent]);

  c = centerOfSegment(colors, 0);
  PASS([c redComponent] > 0.8 && [c greenComponent] < 0.3,
       "a full-color image on the selected segment keeps its colors (%.2f %.2f %.2f)",
       [c redComponent], [c greenComponent], [c blueComponent]);

  c = centerOfSegment(disabled, 0);
  PASS([c redComponent] > 0.72 && [c redComponent] < 0.95,
       "a glyph on a disabled selected segment is a faint white (%.2f)",
       [c redComponent]);

  c = centerOfSegment(disabled, 1);
  PASS([c redComponent] > 0.35 && [c redComponent] < 0.9,
       "a glyph on a disabled unselected segment is faded (%.2f)",
       [c redComponent]);

  [window release];
  [arp release];
  return 0;
}
