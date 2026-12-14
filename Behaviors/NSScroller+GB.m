/*
 * NSScroller+GB.m
 *
 * A click in a scroller's track with Option held does the other of what a
 * plain click does there: it jumps to the spot where the track scrolls by the
 * page, and pages where the track jumps (the GSScrollerScrollsByPage default
 * picks which), as in the classic desktop.
 *
 * libs-gui asks the theme, through -scrollerScrollsByPageForScroller:, only
 * for a click in the track, so turning that answer around for the length of an
 * Option click is enough.  A theme that overrides the method keeps its answer.
 *
 * TODO: Upstream to GNUstep - -[NSScroller mouseDown:] should turn the
 * theme's paging choice around when Option is held.
 *
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

#import "GBRuntime.h"
#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSTheme.h>

@interface NSScroller (GB)
- (void)gb_scrollerMouseDown:(NSEvent *)event;
@end

@interface GSTheme (GBScroller)
- (BOOL)gb_scrollerScrollsByPageForScroller:(NSScroller *)scroller;
@end

/* The scroller being clicked with Option held. */
static __unsafe_unretained NSScroller *GBOptionClickedScroller = nil;

@implementation NSScroller (GB)

+ (void)load
{
  GBSwizzleMethod(objc_getClass("NSScroller"), @selector(mouseDown:), @selector(gb_scrollerMouseDown:));
  GBSwizzleMethod(objc_getClass("GSTheme"), @selector(scrollerScrollsByPageForScroller:),
                  @selector(gb_scrollerScrollsByPageForScroller:));
}

- (void)gb_scrollerMouseDown:(NSEvent *)event
{
  NSScroller *outer = GBOptionClickedScroller;

  GBOptionClickedScroller = ([event modifierFlags] & NSAlternateKeyMask) ? self : nil;
  @try {
    [self gb_scrollerMouseDown:event];
  }
  @finally {
    GBOptionClickedScroller = outer;
  }
}

@end

@implementation GSTheme (GBScroller)

- (BOOL)gb_scrollerScrollsByPageForScroller:(NSScroller *)scroller
{
  BOOL byPage = [self gb_scrollerScrollsByPageForScroller:scroller];

  return (scroller != nil && scroller == GBOptionClickedScroller) ? !byPage : byPage;
}

@end
