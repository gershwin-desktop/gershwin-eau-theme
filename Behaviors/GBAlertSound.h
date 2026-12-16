/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

#import <AppKit/AppKit.h>

/* Plays the alert sound when panel is an alert panel, else nothing.
 * Called only where an alert comes up exactly once: the start of its modal
 * session when it is not attached, and the moment its sheet is shown.
 * Nothing further up (NSAlert, NSRunAlertPanel, the theme's panel) may
 * sound as well, or the alert is heard twice. */
void GBPlayAlertSoundForPanel(NSWindow *panel);
