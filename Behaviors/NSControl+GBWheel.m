/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

/* The mouse wheel operates the control under the pointer, as in synth plug-in
   UIs: sliders move, pop-up buttons step through their items, steppers count, segmented controls move their selection,
   and a value field drives the slider or stepper bound to the same value.  Without this
   the wheel falls through to the enclosing scroll view and the control is
   skipped over.  Behavior, not looks, so it lives here and stays on under
   every theme. */

#import <AppKit/AppKit.h>
#import <objc/runtime.h>
#import "GBWheelLink.h"

typedef void (*GBScrollWheelIMP)(id, SEL, NSEvent *);

static GBScrollWheelIMP sliderOriginal;
static GBScrollWheelIMP popUpOriginal;
static GBScrollWheelIMP stepperOriginal;
static GBScrollWheelIMP segmentedOriginal;
static GBScrollWheelIMP fieldOriginal;

/* Wheel up is +1, wheel down is -1, so up always means "more" for values
   and "previous" for lists. */
static NSInteger
GBWheelDirection(NSEvent *event)
{
  CGFloat delta = [event deltaY];

  if (delta > 0)
    {
      return 1;
    }
  if (delta < 0)
    {
      return -1;
    }
  return 0;
}

static void
GBControlScrollWheel(id self, SEL _cmd, NSEvent *event, GBScrollWheelIMP original)
{
  if (!GBWheelStepControl(self, GBWheelDirection(event)))
    {
      original(self, _cmd, event);
    }
}

static void
GBSliderScrollWheel(id self, SEL _cmd, NSEvent *event)
{
  GBControlScrollWheel(self, _cmd, event, sliderOriginal);
}

static void
GBPopUpScrollWheel(id self, SEL _cmd, NSEvent *event)
{
  GBControlScrollWheel(self, _cmd, event, popUpOriginal);
}

static void
GBStepperScrollWheel(id self, SEL _cmd, NSEvent *event)
{
  GBControlScrollWheel(self, _cmd, event, stepperOriginal);
}

static void
GBSegmentedScrollWheel(id self, SEL _cmd, NSEvent *event)
{
  GBControlScrollWheel(self, _cmd, event, segmentedOriginal);
}

static void
GBFieldScrollWheel(id self, SEL _cmd, NSEvent *event)
{
  NSControl *partner = GBWheelPartnerForField(self);

  if (partner == nil || !GBWheelStepControl(partner, GBWheelDirection(event)))
    {
      fieldOriginal(self, _cmd, event);
    }
}

/* The classes inherit scrollWheel: from NSView, so the original taken here
   is the inherited one and is what disabled controls still get. */
static GBScrollWheelIMP
GBInstallScrollWheel(Class cls, GBScrollWheelIMP replacement)
{
  SEL selector = @selector(scrollWheel:);
  Method method = class_getInstanceMethod(cls, selector);
  GBScrollWheelIMP original = (GBScrollWheelIMP)method_getImplementation(method);

  class_replaceMethod(cls, selector, (IMP)replacement, method_getTypeEncoding(method));
  return original;
}

@interface GBControlWheel : NSObject
@end

@implementation GBControlWheel

+ (void) load
{
  sliderOriginal = GBInstallScrollWheel(objc_getClass("NSSlider"), GBSliderScrollWheel);
  popUpOriginal = GBInstallScrollWheel(objc_getClass("NSPopUpButton"), GBPopUpScrollWheel);
  stepperOriginal = GBInstallScrollWheel(objc_getClass("NSStepper"), GBStepperScrollWheel);
  segmentedOriginal = GBInstallScrollWheel(objc_getClass("NSSegmentedControl"), GBSegmentedScrollWheel);
  fieldOriginal = GBInstallScrollWheel(objc_getClass("NSTextField"), GBFieldScrollWheel);
}

@end
