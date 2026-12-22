/*
 * Eau+Path.h
 * Eau Theme - what the layout and the drawing of a path control share
 *
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#import <AppKit/AppKit.h>

/// The component's own title, or the file name of its URL without one.
NSString *EauPathComponentTitle(NSPathComponentCell *cell);

/// Where the title starts within the segment: after the icon, if any.
CGFloat EauPathTitleOffset(NSPathComponentCell *cell);

/// The chevron with its space, the end of every segment but the last.
CGFloat EauPathSeparatorWidth(void);
