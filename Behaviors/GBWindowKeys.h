/* GBWindowKeys.h - closing all of an app's windows at once
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

#import <AppKit/AppKit.h>

/* When optionHeld, closes the app's other windows the way their close
 * buttons would (each may still ask to save), as a close with Option held
 * does in the classic desktop; returns whether it did.  window itself is
 * left to the close in progress.  Called from -performClose:
 * (NSWindow+GBSheet.m). */
BOOL GBWindowCloseAllOthers(NSWindow *window, BOOL optionHeld);

/* YES while an Option key is down, from the keyboard itself: a close sent by
 * the window manager carries no modifier flags. */
BOOL GBOptionKeyHeld(void);
