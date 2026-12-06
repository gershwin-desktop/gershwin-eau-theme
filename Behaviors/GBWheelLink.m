/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#import "GBWheelLink.h"

static NSDictionary *
GBValueBinding(NSControl *control)
{
  return [control infoForBinding: NSValueBinding];
}

static BOOL
GBBindingsShareKeyPath(NSDictionary *a, NSDictionary *b)
{
  id objectA = [a objectForKey: NSObservedObjectKey];
  NSString *pathA = [a objectForKey: NSObservedKeyPathKey];

  return objectA != nil && objectA == [b objectForKey: NSObservedObjectKey]
         && [pathA isEqual: [b objectForKey: NSObservedKeyPathKey]];
}

static BOOL
GBBindingTransformsValue(NSDictionary *binding)
{
  NSDictionary *options = [binding objectForKey: NSOptionsKey];

  return [options objectForKey: NSValueTransformerNameBindingOption] != nil
         || [options objectForKey: NSValueTransformerBindingOption] != nil;
}

static NSControl *
GBFindPartner(NSView *view, NSDictionary *fieldBinding)
{
  if ([view isKindOfClass: [NSSlider class]] || [view isKindOfClass: [NSStepper class]])
    {
      NSDictionary *binding = GBValueBinding((NSControl *)view);

      /* A transformer between the model and the control means the control's
         range is not the model's, so it cannot be stepped through the model. */
      if (binding != nil && !GBBindingTransformsValue(binding)
          && GBBindingsShareKeyPath(binding, fieldBinding))
        {
          return (NSControl *)view;
        }
    }
  for (NSView *sub in [view subviews])
    {
      NSControl *found = GBFindPartner(sub, fieldBinding);

      if (found != nil)
        {
          return found;
        }
    }
  return nil;
}

NSControl *
GBWheelPartnerForField(NSTextField *field)
{
  NSDictionary *binding = GBValueBinding(field);

  if (binding == nil || [field window] == nil)
    {
      return nil;
    }
  return GBFindPartner([[field window] contentView], binding);
}

/* Puts a new value into the control the way the control's owner expects: into
   the bound model, which updates every control bound to it, or, for an
   unbound control, into the control with its action sent. */
static void
GBApplyValue(NSControl *control, double value)
{
  NSDictionary *binding = GBValueBinding(control);

  if (binding != nil)
    {
      [[binding objectForKey: NSObservedObjectKey]
        setValue: [NSNumber numberWithDouble: value]
      forKeyPath: [binding objectForKey: NSObservedKeyPathKey]];
      return;
    }
  [control setDoubleValue: value];
  [control sendAction: [control action] to: [control target]];
}

static BOOL
GBStepSlider(NSSlider *slider, NSInteger direction)
{
  double minimum = [slider minValue];
  double maximum = [slider maxValue];
  double step = (maximum - minimum) / 100.0;

  if ([slider numberOfTickMarks] > 1)
    {
      step = (maximum - minimum) / ([slider numberOfTickMarks] - 1);
    }

  double value = [slider doubleValue] + direction * step;
  value = MAX(MIN(minimum, maximum), MIN(MAX(minimum, maximum), value));
  if (value != [slider doubleValue])
    {
      GBApplyValue(slider, value);
    }
  return YES;
}

static BOOL
GBStepPopUp(NSPopUpButton *popUp, NSInteger direction)
{
  if ([popUp pullsDown])
    {
      return NO;
    }

  NSInteger count = [popUp numberOfItems];
  /* Wheel up goes to the previous item. */
  NSInteger index = [popUp indexOfSelectedItem] - direction;

  while (index >= 0 && index < count)
    {
      id <NSMenuItem> item = [popUp itemAtIndex: index];

      if (![item isSeparatorItem] && [item isEnabled])
        {
          [popUp selectItemAtIndex: index];
          [popUp sendAction: [popUp action] to: [popUp target]];
          break;
        }
      index -= direction;
    }
  return YES;
}

static BOOL
GBStepStepper(NSStepper *stepper, NSInteger direction)
{
  double value = [stepper doubleValue] + direction * [stepper increment];

  if (value > [stepper maxValue])
    {
      value = [stepper valueWraps] ? [stepper minValue] : [stepper maxValue];
    }
  else if (value < [stepper minValue])
    {
      value = [stepper valueWraps] ? [stepper maxValue] : [stepper minValue];
    }
  if (value != [stepper doubleValue])
    {
      GBApplyValue(stepper, value);
    }
  return YES;
}

/* Only a one-of-many control is stepped: with several or no segments selected
   there is no "next" one. */
static BOOL
GBStepSegmented(NSSegmentedControl *control, NSInteger direction)
{
  if ([[control cell] trackingMode] != NSSegmentSwitchTrackingSelectOne)
    {
      return NO;
    }

  NSInteger count = [control segmentCount];
  /* Wheel up goes to the previous segment. */
  NSInteger index = [control selectedSegment] - direction;

  while (index >= 0 && index < count)
    {
      if ([control isEnabledForSegment: index])
        {
          [control setSelectedSegment: index];
          [control sendAction: [control action] to: [control target]];
          break;
        }
      index -= direction;
    }
  return YES;
}

BOOL
GBWheelStepControl(NSControl *control, NSInteger direction)
{
  if (direction == 0 || ![control isEnabled])
    {
      return NO;
    }
  if ([control isKindOfClass: [NSSlider class]])
    {
      return GBStepSlider((NSSlider *)control, direction);
    }
  if ([control isKindOfClass: [NSPopUpButton class]])
    {
      return GBStepPopUp((NSPopUpButton *)control, direction);
    }
  if ([control isKindOfClass: [NSStepper class]])
    {
      return GBStepStepper((NSStepper *)control, direction);
    }
  if ([control isKindOfClass: [NSSegmentedControl class]])
    {
      return GBStepSegmented((NSSegmentedControl *)control, direction);
    }
  return NO;
}
