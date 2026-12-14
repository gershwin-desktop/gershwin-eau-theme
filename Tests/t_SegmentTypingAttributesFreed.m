/* t_SegmentTypingAttributesFreed.m - ObjectTesting coverage for the text
 * attributes the Eau theme draws segment labels with.
 *
 * The rule proven here (behavioral spec, gershwin-eau-theme):
 *
 *  Drawing a segment label, selected or not, frees the typing attributes
 *  it measured and drew the label with.  NSCell hands them out retained,
 *  so a theme that drops them leaks a dictionary and a paragraph style on
 *  every redraw of every segmented control.
 *
 * Run with the theme under test, on a scratch display:
 *   DISPLAY=:97 ./obj/t_SegmentTypingAttributesFreed -GSTheme $PWD/../Eau.theme
 *
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: GPL-2.0-or-later OR BSD-2-Clause
 */
#import "Testing.h"
#import <AppKit/AppKit.h>
#import <Foundation/NSDebug.h>

/* More draws than the string drawing cache has entries (16 plus a scratch
 * one), which holds on to the attributes of the strings it laid out last:
 * a leak adds at least one paragraph style per draw, the cache at most
 * one per entry. */
static const int kDraws = 40;
static const int kStringCacheEntries = 17;

/* Longer than a tagged small string: a file whose string literals all fit
 * into tagged pointers emits no constant string section, and the runtime's
 * section bounds then fail to link. */
static NSString *const kWindowTitle = @"Segment labels and their attributes";

/* Paragraph styles alive after drawing the control kDraws times. */
static int stylesAddedByDrawing(NSSegmentedControl *control)
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  Class styleClass = [NSMutableParagraphStyle class];
  int before = GSDebugAllocationCount(styleClass);
  int i;

  for (i = 0; i < kDraws; i++) {
    [control setNeedsDisplay:YES];
    [control display];
  }
  [pool release];
  return GSDebugAllocationCount(styleClass) - before;
}

int main(void)
{
  NSAutoreleasePool *arp = [NSAutoreleasePool new];
  NSWindow *window;
  NSSegmentedControl *control;
  int added;

  [NSApplication sharedApplication];

  START_SET("segment labels free their typing attributes")
  window = [[NSWindow alloc] initWithContentRect:NSMakeRect(100, 100, 200, 60)
                                       styleMask:NSBorderlessWindowMask
                                         backing:NSBackingStoreBuffered
                                           defer:NO];
  [window setTitle:kWindowTitle];
  control = [[NSSegmentedControl alloc] initWithFrame:NSMakeRect(10, 10, 120, 24)];
  [control setSegmentCount:2];
  [control setLabel:@"Left" forSegment:0];
  [control setLabel:@"Right" forSegment:1];
  [control setWidth:55 forSegment:0];
  [control setWidth:55 forSegment:1];
  [[window contentView] addSubview:control];
  [window orderFront:nil];
  GSDebugAllocationActive(YES);

  /* The first draw fills the font and color caches; count only later ones. */
  [control setSelectedSegment:0];
  [control display];

  added = stylesAddedByDrawing(control);
  PASS(added <= kStringCacheEntries,
       "drawing with a selected segment frees its attributes (%d more styles)", added);

  [control setSelected:NO forSegment:0];
  [control display];
  added = stylesAddedByDrawing(control);
  PASS(added <= kStringCacheEntries,
       "drawing with no selected segment frees its attributes (%d more styles)", added);
  END_SET("segment labels free their typing attributes")

  [control release];
  [window release];
  [arp release];
  return 0;
}
