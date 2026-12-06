/*
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

/* The wheel over a value field drives the slider or stepper in its row, and
   one wheel notch moves each kind of control as documented. */

#import <AppKit/AppKit.h>
#import "Testing.h"
#import "GBWheelLink.h"

@interface WheelModel : NSObject
{
  double level;
  double other;
}
- (double) level;
- (void) setLevel: (double)value;
@end

@implementation WheelModel
- (double) level { return level; }
- (void) setLevel: (double)value { level = value; }
@end

@interface WheelTarget : NSObject
{
@public
  int hits;
}
- (void) changed: (id)sender;
@end

@implementation WheelTarget
- (void) changed: (id)sender
{
  hits++;
}
@end

/* Needs a display: controls resolve fonts through the backend. */
int main(void)
{
  @autoreleasepool
    {
      [NSApplication sharedApplication];
      NSView *form = [[NSView alloc] initWithFrame: NSMakeRect(0, 0, 400, 200)];
      WheelTarget *target = [WheelTarget new];

      NSSlider *slider = [[NSSlider alloc] initWithFrame: NSMakeRect(100, 150, 200, 21)];
      NSTextField *field = [[NSTextField alloc] initWithFrame: NSMakeRect(320, 148, 60, 22)];
      NSSlider *otherRow = [[NSSlider alloc] initWithFrame: NSMakeRect(100, 100, 200, 21)];
      NSTextField *lonely = [[NSTextField alloc] initWithFrame: NSMakeRect(320, 20, 60, 22)];
      for (NSView *view in @[ slider, field, otherRow, lonely ])
        {
          [form addSubview: view];
        }
      [slider setMinValue: 0];
      [slider setMaxValue: 100];
      [slider setDoubleValue: 50];
      [slider setTarget: target];
      [slider setAction: @selector(changed:)];

      /* Bound controls: the link is the shared observed object and key path. */
      WheelModel *model = [WheelModel new];
      [model setLevel: 50];
      NSWindow *window = [[NSWindow alloc] initWithContentRect: NSMakeRect(0, 0, 400, 200)
                                                     styleMask: NSTitledWindowMask
                                                       backing: NSBackingStoreBuffered
                                                         defer: YES];
      [window setContentView: form];
      NSSlider *boundSlider = [[NSSlider alloc] initWithFrame: NSMakeRect(100, 50, 200, 21)];
      NSTextField *boundField = [[NSTextField alloc] initWithFrame: NSMakeRect(320, 300, 60, 22)];
      NSTextField *otherField = [[NSTextField alloc] initWithFrame: NSMakeRect(320, 60, 60, 22)];
      [form addSubview: boundSlider];
      [form addSubview: boundField];
      [form addSubview: otherField];
      [boundSlider setMinValue: 0];
      [boundSlider setMaxValue: 100];
      [boundSlider bind: NSValueBinding toObject: model withKeyPath: @"level" options: nil];
      [boundField bind: NSValueBinding toObject: model withKeyPath: @"level" options: nil];
      [otherField bind: NSValueBinding toObject: model withKeyPath: @"other" options: nil];

      PASS(GBWheelPartnerForField(boundField) == boundSlider,
           "the field drives the slider bound to the same value");
      PASS(GBWheelPartnerForField(otherField) == nil,
           "a field bound to another key path has no partner");
      PASS(GBWheelPartnerForField(lonely) == nil, "an unbound field has no partner");
      PASS(GBWheelPartnerForField(field) == nil,
           "a field in a slider's row but unbound has no partner");

      GBWheelStepControl(GBWheelPartnerForField(boundField), 1);
      PASS_EQUAL([NSNumber numberWithDouble: [model level]], [NSNumber numberWithDouble: 51],
                 "a notch writes the bound model");
      PASS_EQUAL([NSNumber numberWithDouble: [boundSlider doubleValue]],
                 [NSNumber numberWithDouble: 51],
                 "the slider follows the model through key-value observing");
      PASS_EQUAL([NSNumber numberWithDouble: [boundField doubleValue]],
                 [NSNumber numberWithDouble: 51],
                 "the field follows the model too");

      [boundSlider unbind: NSValueBinding];
      [boundField unbind: NSValueBinding];

      PASS(GBWheelStepControl(slider, 1), "slider handles a notch");
      PASS_EQUAL([NSNumber numberWithDouble: [slider doubleValue]], [NSNumber numberWithDouble: 51],
                 "wheel up raises the slider by one percent");
      PASS(target->hits == 1, "the slider sent its action");

      [slider setNumberOfTickMarks: 11];
      GBWheelStepControl(slider, -1);
      PASS_EQUAL([NSNumber numberWithDouble: [slider doubleValue]], [NSNumber numberWithDouble: 41],
                 "with tick marks one notch is one tick");

      [slider setDoubleValue: 100];
      GBWheelStepControl(slider, 1);
      PASS_EQUAL([NSNumber numberWithDouble: [slider doubleValue]], [NSNumber numberWithDouble: 100],
                 "the slider stops at its maximum");

      [slider setEnabled: NO];
      PASS(!GBWheelStepControl(slider, 1), "a disabled slider passes the event on");

      NSPopUpButton *popUp = [[NSPopUpButton alloc] initWithFrame: NSMakeRect(0, 0, 100, 22)
                                                         pullsDown: NO];
      [popUp addItemsWithTitles: @[ @"A", @"B", @"C" ]];
      [popUp selectItemAtIndex: 1];
      GBWheelStepControl(popUp, 1);
      PASS([popUp indexOfSelectedItem] == 0, "wheel up selects the previous item");
      GBWheelStepControl(popUp, -1);
      GBWheelStepControl(popUp, -1);
      PASS([popUp indexOfSelectedItem] == 2, "wheel down selects the next item");
      GBWheelStepControl(popUp, -1);
      PASS([popUp indexOfSelectedItem] == 2, "the list does not wrap");

      NSSegmentedControl *segments =
        [[NSSegmentedControl alloc] initWithFrame: NSMakeRect(0, 0, 200, 24)];
      [segments setSegmentCount: 3];
      [[segments cell] setTrackingMode: NSSegmentSwitchTrackingSelectOne];
      [segments setSelectedSegment: 1];
      [segments setEnabled: NO forSegment: 0];
      GBWheelStepControl(segments, 1);
      PASS([segments selectedSegment] == 1, "wheel up skips a disabled segment and stays put");
      GBWheelStepControl(segments, -1);
      PASS([segments selectedSegment] == 2, "wheel down selects the next segment");
      GBWheelStepControl(segments, -1);
      PASS([segments selectedSegment] == 2, "segments do not wrap");
      [[segments cell] setTrackingMode: NSSegmentSwitchTrackingSelectAny];
      PASS(!GBWheelStepControl(segments, 1), "a multi-select control passes the event on");

      NSStepper *counter = [[NSStepper alloc] initWithFrame: NSMakeRect(0, 0, 15, 22)];
      [counter setMinValue: 0];
      [counter setMaxValue: 3];
      [counter setIncrement: 1];
      [counter setValueWraps: NO];
      [counter setDoubleValue: 3];
      GBWheelStepControl(counter, 1);
      PASS_EQUAL([NSNumber numberWithDouble: [counter doubleValue]], [NSNumber numberWithDouble: 3],
                 "a stepper stops at its maximum");
      [counter setValueWraps: YES];
      GBWheelStepControl(counter, 1);
      PASS_EQUAL([NSNumber numberWithDouble: [counter doubleValue]], [NSNumber numberWithDouble: 0],
                 "a wrapping stepper goes round");
    }
  return 0;
}
