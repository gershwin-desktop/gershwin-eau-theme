/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#import <AppKit/AppKit.h>

/* The control the mouse wheel really drives when it turns over `field`: the
   slider or stepper in the field's window whose value binding observes the
   same object and key path as the field's, or nil when the field has no value
   binding or no such control exists.  Nothing is inferred from the layout. */
NSControl *GBWheelPartnerForField(NSTextField *field);

/* One wheel notch on a slider, pop-up button, stepper or one-of-many
   segmented control: direction is +1 for
   wheel up and -1 for wheel down.  Returns NO when the control is not one of
   those or is disabled, so the caller can pass the event on.  A slider or
   stepper with a value binding is moved by writing the observed key path, so
   every control bound to it follows through key-value observing; one without
   a binding gets the value and sends its action. */
BOOL GBWheelStepControl(NSControl *control, NSInteger direction);
