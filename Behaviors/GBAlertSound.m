/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

#import "GBAlertSound.h"
#import "GBSheet.h"

/* Implemented in NSBeep+GB.m: the sound the user chose in Sound. */
@interface NSApplication (GBBeep)
- (void)beep;
@end

void GBPlayAlertSoundForPanel(NSWindow *panel)
{
  if (GBIsAlertPanel(panel)) {
    [NSApp beep];
  }
}
