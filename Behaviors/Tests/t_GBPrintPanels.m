/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

/* ObjectTesting coverage for GBPrintPanels: the theme answers the redesigned
 * Page Setup and Print classes, and what the user chooses in them reaches
 * the print info the way NSPrintOperation reads it (paper, orientation and
 * scale; copies, collation, page range, pages per sheet and the job
 * disposition), with Cancel leaving a cancelled job.
 *
 * The dialogs come from the GershwinBehaviors bundle built next to this
 * directory, loaded before the first dialog is made.  Needs an X display
 * and the GSCUPS printing bundle (it makes a dummy printer without a CUPS
 * server); run from this directory with -GSTheme GNUstep and no user
 * bundles, so nothing loads an installed copy of the bundle on top:
 *   DISPLAY=:97 ./obj/t_GBPrintPanels -GSTheme GNUstep \
 *     -GSAppKitUserBundles '()' */

#import <AppKit/AppKit.h>
#import "Testing.h"

/* A modal loop only looks at its stop flag after an event; from a timer
 * there is none, so one is posted. */
static void wakeModalLoop(void)
{
  [NSApp postEvent: [NSEvent otherEventWithType: NSApplicationDefined
                                       location: NSZeroPoint
                                  modifierFlags: 0
                                      timestamp: 0
                                   windowNumber: 0
                                        context: nil
                                        subtype: 0
                                          data1: 0
                                          data2: 0]
           atStart: NO];
}

/* Plays the user's part once the dialog's modal session runs: the block
 * sets the controls and presses a button. */
@interface Player : NSObject
{
@public
  NSWindow *dialog;
  void (^play)(NSWindow *);
  NSTimer *giveUp;
  BOOL wasVisible;
}
@end

@implementation Player
- (void) play: (NSTimer *)timer
{
  wasVisible = [dialog isVisible];
  play(dialog);
  wakeModalLoop();
}

/* The next run must not be ended by this one's safety net. */
- (void) done
{
  [giveUp invalidate];
}

/* A press that does nothing would leave the test in the dialog's modal loop
 * for good; end it with a code that is neither OK nor Cancel instead. */
- (void) giveUp: (NSTimer *)timer
{
  if ([dialog isVisible])
    {
      [NSApp stopModalWithCode: NSModalResponseAbort];
      wakeModalLoop();
    }
}
@end

static Player *playSoon(NSWindow *dialog, void (^play)(NSWindow *))
{
  Player *player = [[Player new] autorelease];
  NSTimer *timer;

  player->dialog = dialog;
  player->play = play;
  timer = [NSTimer timerWithTimeInterval: 0.2
                                  target: player
                                selector: @selector(play:)
                                userInfo: nil
                                 repeats: NO];
  [[NSRunLoop currentRunLoop] addTimer: timer forMode: NSModalPanelRunLoopMode];
  timer = [NSTimer timerWithTimeInterval: 3.0
                                  target: player
                                selector: @selector(giveUp:)
                                userInfo: nil
                                 repeats: NO];
  [[NSRunLoop currentRunLoop] addTimer: timer forMode: NSModalPanelRunLoopMode];
  player->giveUp = timer;
  return player;
}

static id control(NSWindow *dialog, NSString *name)
{
  return [dialog valueForKey: name];
}

int main(int argc, char **argv)
{
  CREATE_AUTORELEASE_POOL(arp);
  NSString *path = [[[NSFileManager defaultManager] currentDirectoryPath]
    stringByAppendingPathComponent: @"../GershwinBehaviors.bundle"];
  NSBundle *bundle = [NSBundle bundleWithPath: path];
  NSPageLayout *layout;
  NSPrintPanel *panel;
  NSPrintInfo *info;
  NSMutableDictionary *dict;
  Player *player;
  NSInteger result;
  __block BOOL keptUp;

  START_SET("GBPrintPanels")

  [NSApplication sharedApplication];
  PASS([bundle load], "behaviors bundle loads from %s", [path UTF8String]);

  layout = [NSPageLayout pageLayout];
  PASS([layout isKindOfClass: NSClassFromString(@"GBPageLayout")],
       "page setup is the redesigned one");
  panel = [NSPrintPanel printPanel];
  PASS([panel isKindOfClass: NSClassFromString(@"GBPrintPanel")],
       "print panel is the redesigned one");

  /* Page Setup: landscape at 50 % on the second paper of the printer. */
  info = [[[NSPrintInfo alloc] initWithDictionary: nil] autorelease];
  [info setOrientation: NSPortraitOrientation];
  player = playSoon(layout, ^(NSWindow *d) {
    NSPopUpButton *papers = control(d, @"papers");
    [papers selectItemAtIndex: 1];
    [papers sendAction: [papers action] to: [papers target]];
    [control(d, @"landscape") performClick: nil];
    [control(d, @"scale") setIntValue: 50];
    [control(d, @"ok") performClick: nil];
  });
  result = [layout runModalWithPrintInfo: info];
  [player done];
  PASS(player->wasVisible, "page setup was up when it was used");
  PASS(result == NSOKButton, "OK ends page setup with OK (got %ld)", (long)result);
  PASS(![layout isVisible], "page setup is gone after OK");
  {
    NSPopUpButton *papers = control(layout, @"papers");
    NSString *paper = [[papers itemAtIndex: 1] representedObject];
    NSSize size = [[info printer] pageSizeForPaper: paper];

    PASS([[info paperName] isEqual: paper], "the chosen paper is written (%s)",
         [[info paperName] UTF8String]);
    PASS([info orientation] == NSLandscapeOrientation, "landscape is written");
    PASS(NSEqualSizes([info paperSize], NSMakeSize(size.height, size.width)),
         "the paper size is the printer's, turned for landscape");
    PASS([[[info dictionary] objectForKey: NSPrintScalingFactor] doubleValue] == 0.5,
         "the scale is written as a factor");
  }

  /* A custom paper size from the stock Page Setup's defaults key is
   * offered and brings its margins.  The global domain is put back after. */
  {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSDictionary *saved = [defaults persistentDomainForName: NSGlobalDomain];
    NSMutableDictionary *global = [[saved mutableCopy] autorelease];
    NSDictionary *card = [NSDictionary dictionaryWithObjectsAndKeys:
      @"{360, 216}", @"PaperSize", @"18", @"TopMargin", @"20", @"BottomMargin",
      @"22", @"LeftMargin", @"24", @"RightMargin", nil];
    NSPrintInfo *cardInfo = [[[NSPrintInfo alloc] initWithDictionary: nil] autorelease];

    if (global == nil)
      {
        global = [NSMutableDictionary dictionary];
      }
    [global setObject: [NSDictionary dictionaryWithObject: card forKey: @"Test Card"]
               forKey: @"GSPageLayoutCustomPaperSizes"];
    [global setObject: @"Points" forKey: @"NSMeasurementUnit"];
    [defaults setPersistentDomain: global forName: NSGlobalDomain];

    player = playSoon(layout, ^(NSWindow *d) {
      NSPopUpButton *papers = control(d, @"papers");
      [papers selectItemWithTitle: @"Test Card"];
      [papers sendAction: [papers action] to: [papers target]];
      keptUp = [[control(d, @"paperNote") stringValue] hasSuffix: @" pt"];
      [control(d, @"landscape") performClick: nil];
      [control(d, @"ok") performClick: nil];
    });
    result = [layout runModalWithPrintInfo: cardInfo];
    [player done];
    if (saved != nil)
      {
        [defaults setPersistentDomain: saved forName: NSGlobalDomain];
      }
    else
      {
        [defaults removePersistentDomainForName: NSGlobalDomain];
      }
    PASS(result == NSOKButton, "page setup with a custom paper ends with OK");
    PASS(keptUp, "sizes are shown in the NSMeasurementUnit (points)");
    PASS([[cardInfo paperName] isEqual: @"Test Card"], "the custom paper is written");
    PASS(NSEqualSizes([cardInfo paperSize], NSMakeSize(360, 216)),
         "its size is written, landscape");
    PASS([cardInfo topMargin] == 18 && [cardInfo bottomMargin] == 20
         && [cardInfo leftMargin] == 22 && [cardInfo rightMargin] == 24,
         "its margins are written");
  }

  /* Page Setup Cancel leaves the print info alone. */
  player = playSoon(layout, ^(NSWindow *d) {
    [control(d, @"portrait") performClick: nil];
    [control(d, @"cancel") performClick: nil];
  });
  result = [layout runModalWithPrintInfo: info];
  [player done];
  PASS(result == NSCancelButton, "Cancel ends page setup with Cancel (got %ld)", (long)result);
  PASS([info orientation] == NSLandscapeOrientation, "Cancel keeps landscape");

  /* Print: 3 uncollated copies of pages 2 to 4, six pages per sheet, the
   * printer's last resolution. */
  info = [[[NSPrintInfo alloc] initWithDictionary: nil] autorelease];
  dict = [info dictionary];
  [dict setObject: @"/tmp/stale.pdf" forKey: NSPrintSavePath];
  player = playSoon(panel, ^(NSWindow *d) {
    [control(d, @"copies") setIntValue: 3];
    [control(d, @"collated") performClick: nil];
    [control(d, @"rangePages") performClick: nil];
    [control(d, @"fromPage") setIntValue: 2];
    [control(d, @"toPage") setIntValue: 4];
    [control(d, @"perSheet") selectItemWithTitle: @"6"];
    [control(d, @"resolution") selectItem: [control(d, @"resolution") lastItem]];
    [control(d, @"print") performClick: nil];
  });
  result = [panel runModalWithPrintInfo: info];
  [player done];
  PASS(player->wasVisible, "print panel was up when it was used");
  PASS(result == NSOKButton, "Print ends the panel with OK (got %ld)", (long)result);
  PASS([[dict objectForKey: NSPrintCopies] intValue] == 3, "copies are written");
  PASS([[dict objectForKey: NSPrintMustCollate] boolValue] == NO, "collation is written");
  PASS([[dict objectForKey: NSPrintAllPages] boolValue] == NO
       && [[dict objectForKey: NSPrintFirstPage] intValue] == 2
       && [[dict objectForKey: NSPrintLastPage] intValue] == 4,
       "the page range is written");
  PASS([[dict objectForKey: NSPrintPagesPerSheet] intValue] == 6, "pages per sheet are written");
  {
    /* The resolution row is there only for a printer whose PPD has one. */
    NSPopUpButton *resolution = control(panel, @"resolution");
    NSString *chosen = [[resolution lastItem] representedObject];
    NSString *standard = [[info printer] stringForKey: @"DefaultResolution" inTable: @"PPD"];

    if (chosen != nil
        && ![chosen isEqual: [@"Resolution/" stringByAppendingString: standard]])
      {
        PASS([[[dict objectForKey: NSPrintJobFeatures] objectForKey: @"Resolution"]
               isEqual: chosen], "the chosen resolution is a job feature (%s)",
             [chosen UTF8String]);
      }
    PASS([[dict objectForKey: NSPrintJobFeatures] objectForKey: @"InputSlot"] == nil,
         "the default paper source adds no job feature");
  }
  PASS([[info jobDisposition] isEqual: NSPrintSpoolJob], "Print spools the job");
  PASS([dict objectForKey: NSPrintSavePath] == nil,
       "a save path left from earlier does not send the job to a file");

  /* A range that ends before it starts keeps the panel up. */
  keptUp = NO;
  player = playSoon(panel, ^(NSWindow *d) {
    [control(d, @"rangePages") performClick: nil];
    [control(d, @"fromPage") setIntValue: 3];
    [control(d, @"toPage") setIntValue: 1];
    [control(d, @"print") performClick: nil];
    keptUp = [d isVisible];
    [control(d, @"cancel") performClick: nil];
  });
  result = [panel runModalWithPrintInfo: info];
  [player done];
  PASS(keptUp, "a backwards page range keeps the panel up");
  PASS(result == NSCancelButton, "Cancel ends the panel with Cancel (got %ld)", (long)result);
  PASS([[info jobDisposition] isEqual: NSPrintCancelJob], "Cancel cancels the job");
  [panel orderOut: nil];

  END_SET("GBPrintPanels")

  DESTROY(arp);
  return 0;
}
