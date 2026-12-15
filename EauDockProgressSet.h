/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

#import <Foundation/Foundation.h>

/* What the Dock shows for no bar at all: the Dock bar is hidden. */
#define EAU_DOCK_PROGRESS_NONE (-2.0)
/* What an indeterminate or spinning bar reports, and what the Dock shows
 * for it: a bar without a fill. */
#define EAU_DOCK_PROGRESS_INDETERMINATE (-1.0)

/* The progress bars of one application, which share its one Dock icon.
 *
 * Every bar notes its value whenever it draws. The Dock shows the bar that
 * has progressed least, so the icon tells how far the whole application is
 * from done: the smallest fraction among the determinate bars, or an
 * indeterminate bar when no bar knows its fraction. A bar counts while it
 * exists, is shown, and has drawn within the lifetime: one that stopped
 * drawing (a gauge left on screen, a bar whose window went away without
 * the bar being freed) no longer holds the Dock at its value.
 *
 * Bars are held weakly, so a freed bar drops out at once. */
@interface EauDockProgressSet : NSObject

- (instancetype)initWithLifetime:(NSTimeInterval)lifetime;

/* Notes that a bar drew with the value, at the time. */
- (void)noteBar:(id)bar value:(double)value at:(NSTimeInterval)now;

/* The value the Dock shows at the time: the least fraction among the bars
 * that count and that isShown accepts, EAU_DOCK_PROGRESS_INDETERMINATE when
 * only indeterminate ones count, EAU_DOCK_PROGRESS_NONE when none does.
 * Forgets the bars that no longer count. */
- (double)shownValueAt:(NSTimeInterval)now isShown:(BOOL (^)(id bar))isShown;

/* How many bars are remembered; for tests. */
- (NSUInteger)count;

@end
