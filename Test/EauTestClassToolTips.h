/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

/* Review aid for the fixture windows: hovering a control shows the name of
 * its Objective-C class, so a reviewer can tell which widget is which. */

#import <AppKit/AppKit.h>

@interface EauTestClassToolTips : NSObject

/* Sets the class name as tool tip on every view under root that has none. */
+ (void)addClassToolTipsUnder: (NSView *)root;

@end
