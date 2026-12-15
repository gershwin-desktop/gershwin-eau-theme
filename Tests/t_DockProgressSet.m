/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

/* t_DockProgressSet.m - several progress bars of one application share its
 * Dock icon. Each reported its own value as it drew, so the Dock jumped
 * between them; it must show the one that has progressed least. Also a
 * stress run with many bars at once. Headless, Foundation only. */
#import <Foundation/Foundation.h>
#import "Testing.h"
#import "EauDockProgressSet.h"

static BOOL (^everyBar)(id) = ^BOOL (id bar) {
  return YES;
};

int main(void)
{
  EauDockProgressSet *set = [[EauDockProgressSet alloc] initWithLifetime: 5.0];

  @autoreleasepool {
    NSObject *copy = [[NSObject new] autorelease];
    NSObject *move = [[NSObject new] autorelease];
    NSObject *spinner = [[NSObject new] autorelease];
    NSMutableArray *many = [NSMutableArray array];
    NSMutableSet *hidden = [NSMutableSet set];
    double least;
    double shown;
    BOOL steady = YES;
    int i;
    int step;

    PASS([set shownValueAt: 0.0 isShown: everyBar] == EAU_DOCK_PROGRESS_NONE,
         "without bars the Dock shows none");

    [set noteBar: copy value: 0.8 at: 1.0];
    PASS([set shownValueAt: 1.0 isShown: everyBar] == 0.8, "one bar is shown as it is");
    [set noteBar: move value: 0.3 at: 1.1];
    [set noteBar: copy value: 0.9 at: 1.2];
    PASS([set shownValueAt: 1.2 isShown: everyBar] == 0.3,
         "of two bars the one that progressed least is shown, whichever drew last");
    [set noteBar: move value: 0.95 at: 1.3];
    PASS([set shownValueAt: 1.3 isShown: everyBar] == 0.9,
         "once it overtakes the other, the other is shown");

    [set noteBar: spinner value: EAU_DOCK_PROGRESS_INDETERMINATE at: 1.4];
    PASS([set shownValueAt: 1.4 isShown: everyBar] == 0.9,
         "a bar without a fraction does not hide the fractions the others know");

    PASS([set shownValueAt: 1.4 isShown: ^BOOL (id bar) {
           return bar != move;
         }] == 0.9,
         "a bar that is not shown does not count");
    PASS([set shownValueAt: 1.4 isShown: ^BOOL (id bar) {
           return bar == spinner;
         }] == EAU_DOCK_PROGRESS_INDETERMINATE,
         "with only an indeterminate bar left the Dock shows one");

    [set noteBar: copy value: 0.92 at: 7.0];
    PASS([set shownValueAt: 7.0 isShown: everyBar] == 0.92,
         "a bar that stopped drawing for longer than the lifetime drops out");
    PASS([set count] == 1, "and is forgotten");

    @autoreleasepool {
      NSObject *gone = [NSObject new];

      [set noteBar: gone value: 0.1 at: 7.1];
      PASS([set shownValueAt: 7.1 isShown: everyBar] == 0.1, "a new bar that just began is shown");
      [gone release];
    }
    PASS([set shownValueAt: 7.2 isShown: everyBar] == 0.92, "a freed bar drops out at once");

    /* Stress: 60 bars at once, drawn in a shuffled order, each advancing at
     * its own speed; the Dock always shows the least, never the last drawn. */
    for (i = 0; i < 60; i++) {
      [many addObject: [[NSObject new] autorelease]];
    }
    srandom(1);
    for (step = 0; step < 400 && steady; step++) {
      NSTimeInterval now = 10.0 + step * 0.01;

      least = 2.0;
      for (i = 0; i < 60; i++) {
        double value = fmin(1.0, (step * (i % 7 + 1)) / 1000.0 + i / 600.0);
        NSObject *bar = [many objectAtIndex: (i * 37 + step) % 60];
        NSUInteger index = [many indexOfObjectIdenticalTo: bar];

        value = fmin(1.0, (step * (index % 7 + 1)) / 1000.0 + index / 600.0);
        [set noteBar: bar value: value at: now];
      }
      for (i = 0; i < 60; i++) {
        if (![hidden containsObject: [many objectAtIndex: i]]) {
          least = fmin(least, fmin(1.0, (step * (i % 7 + 1)) / 1000.0 + i / 600.0));
        }
      }
      shown = [set shownValueAt: now isShown: ^BOOL (id bar) {
        return ![hidden containsObject: bar];
      }];
      steady = (shown == least);
      if (step % 50 == 49) {
        /* A window closes now and then. */
        [hidden addObject: [many objectAtIndex: (step / 50) * 7 % 60]];
      }
    }
    PASS(steady, "with 60 bars drawing in turn the Dock always shows the least (step %d)",
         step);
  }
  @autoreleasepool {
    /* The bars of the stress run are freed with the pool above. */
    PASS([set shownValueAt: 20.0 isShown: everyBar] == EAU_DOCK_PROGRESS_NONE &&
             [set count] == 0,
         "when every bar is gone the Dock bar goes, and nothing is kept");
  }
  [set release];
  return 0;
}
