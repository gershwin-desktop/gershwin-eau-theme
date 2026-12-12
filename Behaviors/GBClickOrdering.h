/* GBClickOrdering.h - a window behind comes forward when the click ends
 *
 * Copyright (c) 2026 Simon Peter
 * SPDX-License-Identifier: BSD-2-Clause
 */

#import <AppKit/AppKit.h>

/* The property a window carries when the application brings it forward
 * and activates it itself on a click into its content.  The window manager
 * then leaves such a click alone instead of raising and focusing the
 * window on the press; title bar and border clicks it still handles. */
extern NSString *const GBOrdersOnClickProperty;

/* Whether window is ordered by the application on a click into its
 * content: titled, ordinary document windows that can become key.  Panels,
 * the desktop and menus stay with the window manager. */
BOOL GBWindowOrdersItselfOnClick(NSWindow *window);

/* Writes or removes GBOrdersOnClickProperty on the X window of winNum as
 * it is ordered in (GSDisplayServer+GB.m). */
void GBClickOrderingMarkWindow(id server, int winNum);

/* The window whose ordering waits for the end of the current click, or nil
 * once it came forward, a drag kept it where it was, or no click waits. */
NSWindow *GBClickOrderingDelayedWindow(void);

/* Whether the primary mouse button is still held.  Asks the display
 * server; a test replaces it. */
extern BOOL (*GBClickOrderingPrimaryButtonDown)(NSWindow *window);

/* Asks the window manager to raise and focus window (_NET_ACTIVE_WINDOW,
 * from an application); a test replaces it. */
extern void (*GBClickOrderingRequestActivation)(NSWindow *window);
