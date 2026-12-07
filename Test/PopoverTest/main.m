/* PopoverTest - shows NSPopovers on all four edges of their buttons, to look
 * at the Eau popover (Eau+Popover.m) and its behavior (Behaviors/NSPopover+GB.m).
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 *
 * Each button opens a popover with a slider and a text field. Hold Shift
 * while clicking for a transient one (closes on any click outside it). The
 * buttons are flipped views, so their MinY edge is the top, as in AppKit.
 */

#import <AppKit/AppKit.h>

@interface PTContent : NSViewController
@end

@implementation PTContent
- (void)loadView
{
  NSView *v = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 220, 70)];
  NSSlider *s = [[NSSlider alloc] initWithFrame:NSMakeRect(10, 40, 200, 20)];
  NSTextField *t = [[NSTextField alloc] initWithFrame:NSMakeRect(10, 8, 120, 22)];
  [t setStringValue:@"Cutoff 1.20 kHz"];
  [v addSubview:s];
  [v addSubview:t];
  [self setView:v];
}
@end

@interface PTDelegate : NSObject
@property(strong) NSWindow *window;
@property(strong) NSMutableArray *popovers;
@end

@implementation PTDelegate
- (void)show:(NSButton *)button
{
  NSPopover *p = [NSPopover new];
  BOOL transient = ([[NSApp currentEvent] modifierFlags] & NSShiftKeyMask) != 0;
  [p setContentViewController:[PTContent new]];
  [p setBehavior:transient ? NSPopoverBehaviorTransient : NSPopoverBehaviorApplicationDefined];
  [self.popovers addObject:p];
  [p showRelativeToRect:[button bounds] ofView:button preferredEdge:(NSRectEdge)[button tag]];
}

- (void)applicationDidFinishLaunching:(NSNotification *)n
{
  NSRect frames[4] = {{{300, 60}, {100, 24}}, {{300, 330}, {100, 24}}, {{40, 200}, {100, 24}},
                      {{560, 200}, {100, 24}}};
  NSRectEdge edges[4] = {NSMinYEdge, NSMaxYEdge, NSMinXEdge, NSMaxXEdge};
  NSString *titles[4] = {@"Above (MinY)", @"Below (MaxY)", @"Left", @"Right"};
  self.popovers = [NSMutableArray new];
  self.window = [[NSWindow alloc] initWithContentRect:NSMakeRect(150, 150, 700, 450)
                                            styleMask:NSTitledWindowMask | NSClosableWindowMask
                                              backing:NSBackingStoreBuffered
                                                defer:NO];
  [self.window setTitle:@"Popovers"];
  for (int i = 0; i < 4; i++) {
    NSButton *b = [[NSButton alloc] initWithFrame:frames[i]];
    [b setTitle:titles[i]];
    [b setTag:edges[i]];
    [b setTarget:self];
    [b setAction:@selector(show:)];
    [[self.window contentView] addSubview:b];
  }
  [self.window makeKeyAndOrderFront:nil];
}
@end

int main(int argc, const char **argv)
{
  @autoreleasepool {
    [NSApplication sharedApplication];
    PTDelegate *d = [PTDelegate new];
    [NSApp setDelegate:d];
    [NSApp run];
  }
  return 0;
}
