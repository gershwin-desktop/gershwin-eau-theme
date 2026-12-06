/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

/* The mouse wheel operates the control under the pointer, as in synth plug-in
   UIs: sliders move, pop-up buttons step through their items, steppers count.
   Without this the wheel falls through to the enclosing scroll view and the
   control is skipped over.  Behavior, not looks, so it lives here and stays
   on under every theme. */

#import <AppKit/AppKit.h>
#import <objc/runtime.h>

typedef void (*GBScrollWheelIMP)(id, SEL, NSEvent *);

static GBScrollWheelIMP sliderOriginal;
static GBScrollWheelIMP popUpOriginal;
static GBScrollWheelIMP stepperOriginal;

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
GBSliderScrollWheel(id self, SEL _cmd, NSEvent *event)
{
  NSSlider *slider = self;
  NSInteger direction = GBWheelDirection(event);

  if (direction == 0 || ![slider isEnabled])
    {
      sliderOriginal(self, _cmd, event);
      return;
    }

  double minimum = [slider minValue];
  double maximum = [slider maxValue];
  double step = (maximum - minimum) / 100.0;

  if ([slider numberOfTickMarks] > 1 && [slider allowsTickMarkValuesOnly])
    {
      step = (maximum - minimum) / ([slider numberOfTickMarks] - 1);
    }

  double value = [slider doubleValue] + direction * step;
  double low = MIN(minimum, maximum);
  double high = MAX(minimum, maximum);

  value = MAX(low, MIN(high, value));
  if (value == [slider doubleValue])
    {
      return;
    }
  [slider setDoubleValue: value];
  [slider sendAction: [slider action] to: [slider target]];
}

static void
GBPopUpScrollWheel(id self, SEL _cmd, NSEvent *event)
{
  NSPopUpButton *popUp = self;
  NSInteger direction = GBWheelDirection(event);

  if (direction == 0 || ![popUp isEnabled] || [popUp pullsDown])
    {
      popUpOriginal(self, _cmd, event);
      return;
    }

  NSInteger count = [popUp numberOfItems];
  NSInteger index = [popUp indexOfSelectedItem] - direction;

  while (index >= 0 && index < count)
    {
      id <NSMenuItem> item = [popUp itemAtIndex: index];

      if (![item isSeparatorItem] && [item isEnabled])
        {
          [popUp selectItemAtIndex: index];
          [popUp sendAction: [popUp action] to: [popUp target]];
          return;
        }
      index -= direction;
    }
}

static void
GBStepperScrollWheel(id self, SEL _cmd, NSEvent *event)
{
  NSStepper *stepper = self;
  NSInteger direction = GBWheelDirection(event);

  if (direction == 0 || ![stepper isEnabled])
    {
      stepperOriginal(self, _cmd, event);
      return;
    }

  double value = [stepper doubleValue] + direction * [stepper increment];

  if (value > [stepper maxValue])
    {
      value = [stepper valueWraps] ? [stepper minValue] : [stepper maxValue];
    }
  else if (value < [stepper minValue])
    {
      value = [stepper valueWraps] ? [stepper maxValue] : [stepper minValue];
    }
  if (value == [stepper doubleValue])
    {
      return;
    }
  [stepper setDoubleValue: value];
  [stepper sendAction: [stepper action] to: [stepper target]];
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
  sliderOriginal = GBInstallScrollWheel([NSSlider class], GBSliderScrollWheel);
  popUpOriginal = GBInstallScrollWheel([NSPopUpButton class], GBPopUpScrollWheel);
  stepperOriginal = GBInstallScrollWheel([NSStepper class], GBStepperScrollWheel);
}

@end
