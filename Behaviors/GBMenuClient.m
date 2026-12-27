/* GBMenuClient.m - this app's side of the Menu.app global menu bar
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

#import "GBMenuClient.h"

#import <GNUstepGUI/GSDisplayServer.h>
#import <GNUstepGUI/GSTheme.h>
#import <Foundation/NSConnection.h>
#import <Foundation/NSPortNameServer.h>
#import "GBMenuProcess.h"
#import "GBMenuIndexPath.h"

/* The original -[GSTheme setMenu:forWindow:], reachable under this name once
 * GSTheme+GBMenu.m has exchanged the two implementations. */
@interface GSTheme (GBMenuOriginal)
- (void)gb_setMenu:(NSMenu *)m forWindow:(NSWindow *)w;
@end

static NSString *const GBMenuServerName = @"io.github.gershwin-desktop.MenuServer";
static NSString *const GBMenuClientNamePrefix = @"io.github.gershwin-desktop.MenuClient";

NSString *const GBMenuBarDidBeginTrackingNotification = @"GBMenuBarDidBeginTrackingNotification";
static BOOL gForceExternalMenuByEnv = NO;
/* What the next push of whole menus sends; see -_requestPushOfApplicationMenu:window:. */
static BOOL gApplicationPushScheduled = NO;
static BOOL gWindowPushScheduled = NO;
static BOOL gPushWantsApplicationMenu = NO;
static NSWindow *gPendingMenuWindow = nil;
/* Depth of _serializeMenu: calls in progress; see there. */
static NSUInteger gSerializeDepth = 0;
static NSUInteger gFullSerializations = 0;
/* the enabled states last sent for a window, so the check after each event
   sends only a change; nil after a whole menu was sent */
static NSDictionary *gLastStates = nil;
static NSNumber *gLastStatesWindow = nil;

static BOOL GBEnvironmentContainsAppMenuToken(void)
{
  NSDictionary *env = [[NSProcessInfo processInfo] environment];
  for (NSString *value in [env allValues])
    {
      if ([value rangeOfString:@"appmenu" options:NSCaseInsensitiveSearch].location != NSNotFound)
        {
          return YES;
        }
    }
  return NO;
}

/* libs-base sends a (bycopy id) return value as a proxy all the same, and
 * Menu.app then reads the menu states one Distributed Objects round trip
 * per element, each answered by this app's main thread.  An array that
 * replaces itself by itself for the port coder travels as a copy in the
 * one reply. */
@interface GBCopiedArray : NSArray
{
  NSArray *items;
}
- (id) initWithItems: (NSArray *)array;
@end

@implementation GBCopiedArray

- (id) initWithItems: (NSArray *)array
{
  if ((self = [super init]) != nil)
    {
      items = array;
    }
  return self;
}

- (NSUInteger) count
{
  return [items count];
}

- (id) objectAtIndex: (NSUInteger)index
{
  return [items objectAtIndex: index];
}

- (id) replacementObjectForPortCoder: (NSPortCoder *)coder
{
  return self;
}

- (Class) classForPortCoder
{
  return [NSArray class];
}

@end

@implementation GBMenuClient

/* Start as soon as this bundle is loaded rather than on first use: the menu
 * change notifications observed in -init must be in place before the app
 * sets its main menu, and a windowless app is only ever announced to
 * Menu.app by the periodic verification started here.  +load itself runs
 * before the bundle has finished loading, so wait for NSBundle to say so. */
+ (void)load
{
  @autoreleasepool
    {
      __block id observer = nil;
      observer = [[NSNotificationCenter defaultCenter]
        addObserverForName:NSBundleDidLoadNotification
                    object:nil
                     queue:nil
                usingBlock:^(NSNotification *note) {
                  if ([note object] != [NSBundle bundleForClass:[GBMenuClient class]])
                    return;
                  [[NSNotificationCenter defaultCenter] removeObserver:observer];
                  observer = nil;
                  (void)[GBMenuClient sharedClient];
                }];
    }
}

+ (GBMenuClient *)sharedClient
{
  static GBMenuClient *client = nil;
  if (client == nil)
    {
      client = [[GBMenuClient alloc] init];
    }
  return client;
}

+ (NSUInteger)fullSerializationCount
{
  return gFullSerializations;
}

- (id)init
{
  if ((self = [super init]) != nil)
    {
      gForceExternalMenuByEnv = GBEnvironmentContainsAppMenuToken();
      if (gForceExternalMenuByEnv)
        {
          NSDebugLog(@"GBMenuClient: appmenu token detected in environment, forcing external menu mode");
        }

      menuByWindowId = [[NSMutableDictionary alloc] init];

      // Register as a GNUstep menu client so Menu.app can call back for actions
      [self _ensureMenuClientRegistered: NO];

      // Keep the MenuClient registration alive across name-server restarts
      // (a gdnc restart wipes the names registry while the connection stays
      // "valid", so without this the app's menu silently disappears).
      [self performSelector: @selector(scheduleMenuClientVerification)
                 withObject: nil
                 afterDelay: 5.0];

      /* Menu.app may not be running yet.  Only the name lookup is waited
         for, and only briefly: it decides whether the in-app menu bar is
         hidden from the start. */
      serverLink = [[GBMenuServerLink alloc] initWithServerName: GBMenuServerName
                                                     clientName: [self _menuClientName]
                                                       delegate: self];
      awaitingMenuServer = YES;
      menuServerAvailable = [serverLink serverFoundWaitingAtMost: 0.25];
      /* Menu may still be starting (at login, or after it was replaced or
         restarted) and not have registered its server yet.  While it runs
         the menu bar is its own: an app that put up its bar now would show
         a second one under Menu's.  The link reports the server once it
         answers, and the menus are pushed then. */
      if (!menuServerAvailable
          && [GBMenuProcess isRunning])
        {
          menuServerAvailable = YES;
        }

      // Observe menu changes so Menu.app can stay in sync
      [[NSNotificationCenter defaultCenter]
        addObserver:self
           selector:@selector(macintoshMenuDidChange:)
               name:@"NSMacintoshMenuDidChangeNotification"
             object:nil];

      // Observe window activation so Menu.app gets menus for newly active windows
      [[NSNotificationCenter defaultCenter]
        addObserver:self
           selector:@selector(windowDidBecomeKey:)
               name:@"NSWindowDidBecomeKeyNotification"
             object:nil];

      // Observe app activation so a windowless app re-pushes its
      // application-level menu when it becomes the active application
      // (e.g. via Alt-Tab or the app launcher).
      [[NSNotificationCenter defaultCenter]
        addObserver:self
           selector:@selector(applicationDidBecomeActive:)
               name:NSApplicationDidBecomeActiveNotification
             object:nil];

      // On termination, unregister the application-level menu.
      [[NSNotificationCenter defaultCenter]
        addObserver:self
           selector:@selector(applicationWillTerminate:)
               name:NSApplicationWillTerminateNotification
             object:nil];

      // After any menu selection finishes, push updated enabled/state values
      // to Menu.app so items like Copy/Paste reflect the new app state without
      // requiring the user to open a submenu first.
      [[NSNotificationCenter defaultCenter]
        addObserver:self
           selector:@selector(menuDidEndTracking:)
               name:NSMenuDidEndTrackingNotification
             object:nil];

      // After ANY action is sent through a menu item (including keyboard
      // shortcuts matched to menu items), push updated enabled/state values
      // to Menu.app.  This is more efficient than a timer - we only push
      // when something might have changed.
      [[NSNotificationCenter defaultCenter]
        addObserver:self
           selector:@selector(menuDidSendAction:)
               name:NSMenuDidSendActionNotification
             object:nil];

      // After the events of the application (a click that selects something,
      // typing), its menu items can become valid or invalid without any menu
      // being used: send the states that changed, so the menu bar shows them
      // when it is opened.
      [[NSNotificationCenter defaultCenter]
        addObserver:self
           selector:@selector(applicationDidUpdate:)
               name:NSApplicationDidUpdateNotification
             object:nil];

      NSDebugLog(@"GBMenuClient: GNUstep menu IPC initialized (Menu.app %@)",
             menuServerAvailable ? @"available" : @"unavailable");
    }
  return self;
}

void GBTakeDownInAppMenuBar(NSMenu *mainMenu)
{
  if (mainMenu == nil)
    {
      return;
    }
  /* Closing alone is not enough: NSMenu -display, which runs again each
     time the app becomes active, orders the bar's window front with the
     frame it has.  A frame at the origin makes -display ask the theme for
     the geometry again, and the theme now answers with NSZeroRect, just
     as for an app that found Menu.app at its start. */
  [mainMenu close];
  [[mainMenu window] setFrame: NSZeroRect display: NO];
}

/* The in-window menu GSTheme installs by default; used whenever Menu.app
   cannot take the menu, exactly where the theme used to call super. */
- (void)_setStandardMenu:(NSMenu *)m forWindow:(NSWindow *)w
{
  [[GSTheme theme] gb_setMenu: m forWindow: w];
}

- (void)blinkMenuTitle:(NSString *)title
{
  if ([title length] > 0 && [self hidesInAppMenuBarForMenu: [NSApp mainMenu]])
    {
      [serverLink blinkMenuTitle: title];
    }
}

- (BOOL)hidesInAppMenuBarForMenu:(NSMenu *)menu
{
  return (menuServerAvailable || gForceExternalMenuByEnv) && ([NSApp mainMenu] == menu);
}

- (NSString *)_menuClientName
{
  if (menuClientName == nil)
    {
      pid_t pid = [[NSProcessInfo processInfo] processIdentifier];
      menuClientName = [[NSString alloc] initWithFormat:@"%@.%d", GBMenuClientNamePrefix, pid];
    }
  return menuClientName;
}

/* Checking the name costs a name server round trip, so only the periodic
   verification asks for it. */
- (BOOL)_ensureMenuClientRegistered: (BOOL)verify
{
  if (menuClientConnection != nil && !verify)
    {
      return YES;
    }
  if (menuClientConnection != nil)
    {
      /* The connection object is alive, but a name-server restart (gdnc) can
         wipe the whole names registry while leaving the connection "valid" -
         then Menu.app can no longer resolve our MenuClient.<pid> and shows no
         app menu.  Verify the name still resolves; if it does not, drop the
         stale connection so we register fresh below. */
      if ([self _menuClientNameRegistered])
        {
          return YES;
        }
      NSDebugLog(@"GBMenuClient: Menu client registration lost - re-registering");
      [self _teardownMenuClientConnection];
    }

  menuClientConnection = [[NSConnection alloc] init];
  [menuClientConnection setRootObject:self];
  /* The menu bar also works while a modal panel is open: without this mode
     an item chosen there (Quit, or Paste into a save panel) would wait and
     act once the panel is closed. */
  [menuClientConnection addRequestMode:NSModalPanelRunLoopMode];
  menuClientReceivePort = [menuClientConnection receivePort];
  
  // Don't manually add the port to the runloop - [registerName:] handles this.
  // Manual addPort: creates redundant socket fd polling on every event loop
  // iteration, wasting CPU.

  NSString *clientName = [self _menuClientName];
  BOOL registered = [menuClientConnection registerName:clientName];
  if (!registered)
    {
      NSDebugLog(@"GBMenuClient: Failed to register GNUstep menu client name: %@", clientName);
      if (menuClientReceivePort != nil)
        {
          menuClientReceivePort = nil;
        }
      menuClientConnection = nil;
      return NO;
    }

  // NSDebugLog(@"GBMenuClient: Registered GNUstep menu client as %@ with receive port %@", clientName, [menuClientConnection receivePort]);
  // NSDebugLog(@"GBMenuClient: Registered GNUstep menu client as %@ with receive port added to run loop", clientName);
  [[NSNotificationCenter defaultCenter] removeObserver:self name:NSConnectionDidDieNotification object:menuClientConnection];
  [[NSNotificationCenter defaultCenter] addObserver:self
                                           selector:@selector(_menuClientConnectionDidDie:)
                                               name:NSConnectionDidDieNotification
                                             object:menuClientConnection];
  return YES;
}

/* Does our MenuClient name still resolve on the DO name server? */
- (BOOL)_menuClientNameRegistered
{
  @try {
    NSConnection *found = [NSConnection connectionWithRegisteredName: [self _menuClientName]
                                                                host: nil];
    if (found)
      {
        [found invalidate];
        return YES;
      }
  } @catch (NSException *e) {
    /* Name server may be restarting; treat as not registered. */
  }
  return NO;
}

/* Drop the client connection state so the next _ensureMenuClientRegistered
   creates and registers a fresh connection. */
- (void)_teardownMenuClientConnection
{
  [[NSNotificationCenter defaultCenter] removeObserver:self
                                                 name:NSConnectionDidDieNotification
                                               object:menuClientConnection];
  if (menuClientReceivePort != nil)
    {
      [[NSRunLoop currentRunLoop] removePort:menuClientReceivePort
                                     forMode:NSDefaultRunLoopMode];
      [[NSRunLoop currentRunLoop] removePort:menuClientReceivePort
                                     forMode:NSModalPanelRunLoopMode];
      [[NSRunLoop currentRunLoop] removePort:menuClientReceivePort
                                     forMode:NSEventTrackingRunLoopMode];
      [[NSRunLoop currentRunLoop] removePort:menuClientReceivePort
                                     forMode:NSRunLoopCommonModes];
      menuClientReceivePort = nil;
    }
  [menuClientConnection invalidate];
  menuClientConnection = nil;
}

/* Periodic check that our MenuClient.<pid> registration still exists.  A
   name-server restart (gdnc) wipes the names registry but the NSConnection
   stays "valid", so _ensureMenuClientRegistered would normally return early.
   The self-resolve check catches the loss and re-registers. */
/* One repeating timer, not a fresh delayed perform every half minute.  A
   delayed perform adds a timer to every mode it is given, and the run loop
   only drops a fired timer from a mode when that mode next runs: the modal
   panel mode hardly ever runs, so each round left one more dead timer in
   its list, in every application, for as long as the session lasted.  A
   repeating timer in the default mode is scheduled once and keeps its place. */
- (void)scheduleMenuClientVerification
{
  if (menuClientVerifyTimer != nil)
    return;

  menuClientVerifyTimer =
    [NSTimer scheduledTimerWithTimeInterval: 30.0
                                     target: self
                                   selector: @selector(verifyMenuClientRegistration)
                                   userInfo: nil
                                    repeats: YES];
}

- (void)verifyMenuClientRegistration
{
  [self _ensureMenuClientRegistered: YES];
  /* A windowless app (no key window ever) has no setMenu:forWindow: call to
     trigger a server connection.  This push lets a link that lost Menu.app
     reconnect so the app menu reaches a Menu.app that was started again -
     the app-level push is Menu.app's only way to learn about such apps.
     Before the link has connected for the first time it looks for Menu.app
     by itself, and nothing is pushed. */
  [self _requestPushOfApplicationMenu: YES window: nil];
}

/* Called by the link on the main thread whenever it (re)connected.  What
   Menu.app got before, or what was dropped while it did not answer, may be
   gone: push the application menu and the key window's menu again. */
- (void)menuServerLinkDidConnect: (GBMenuServerLink *)link
{
  (void)link;
  BOOL wasAvailable = menuServerAvailable;
  menuServerAvailable = YES;
  awaitingMenuServer = NO;
  if (!wasAvailable)
    {
      /* An app that started before Menu.app answered (Workspace starts
         with it at login) has already put up its own bar; Menu.app now
         shows the same titles, so the app's copy has to go. */
      GBTakeDownInAppMenuBar([NSApp mainMenu]);
    }
  gPushWantsApplicationMenu = YES;
  NSWindow *keyWindow = [NSApp keyWindow];
  NSMenu *mainMenu = [NSApp mainMenu];
  if (keyWindow != nil && mainMenu != nil && [mainMenu numberOfItems] > 0)
    {
      [self setMenu: mainMenu forWindow: keyWindow];
    }
  /* Menu.app shows nothing for this application until it has the menus:
     both go now, from one serialization. */
  [self gb_sendPendingMenus];
}

- (NSNumber *)_windowIdentifierForWindow:(NSWindow *)window
{
  GSDisplayServer *server = GSServerForWindow(window);
  if (server == nil)
    {
      return nil;
    }

  int internalNumber = [window windowNumber];
  uint32_t deviceId = (uint32_t)(uintptr_t)[server windowDevice:internalNumber];

  return [NSNumber numberWithUnsignedInt:deviceId];
}

/* Menu.app draws the menus it shows itself, so an item's icon and a state
   image of its own travel with the menu as PNG data.  An icon is drawn no
   larger than the theme's icon box, so it is sent no larger either; the data
   is kept for each image, since the same menu is sent again and again. */
static const CGFloat GBMenuIconSide = 18.0;

static NSData *GBMenuImageData(NSImage *image, CGFloat maxSide)
{
  static NSMapTable *cache;
  NSData *data;
  NSSize size;
  CGFloat scale;
  NSBitmapImageRep *rep;
  NSImage *canvas;

  if (image == nil)
    {
      return nil;
    }
  if (cache == nil)
    {
      cache = [NSMapTable weakToStrongObjectsMapTable];
    }
  data = [cache objectForKey: image];
  if (data != nil)
    {
      return data;
    }
  size = [image size];
  if (size.width < 1.0 || size.height < 1.0)
    {
      return nil;
    }
  scale = MIN(1.0, maxSide / MAX(size.width, size.height));
  size = NSMakeSize(ceil(size.width * scale), ceil(size.height * scale));
  canvas = [[NSImage alloc] initWithSize: size];
  [canvas lockFocus];
  [image drawInRect: NSMakeRect(0, 0, size.width, size.height)
           fromRect: NSZeroRect
          operation: NSCompositeSourceOver
           fraction: 1.0];
  rep = [[NSBitmapImageRep alloc]
          initWithFocusedViewRect: NSMakeRect(0, 0, size.width, size.height)];
  [canvas unlockFocus];
  if (rep == nil)
    {
      return nil;
    }
  data = [rep representationUsingType: NSPNGFileType properties: @{}];
  if (data != nil)
    {
      [cache setObject: data forKey: image];
    }
  return data;
}

- (NSDictionary *)_serializeMenuItem:(NSMenuItem *)item
{
  if (item == nil)
    {
      return nil;
    }

  if ([item isSeparatorItem])
    {
      return [NSDictionary dictionaryWithObject:[NSNumber numberWithBool:YES]
                                         forKey:@"isSeparator"];
    }

  NSMutableDictionary *dict = [NSMutableDictionary dictionary];
  [dict setObject:([item title] ?: @"") forKey:@"title"];
  [dict setObject:[NSNumber numberWithBool:[item isEnabled]] forKey:@"enabled"];
  [dict setObject:[NSNumber numberWithInteger:[item state]] forKey:@"state"];
  [dict setObject:([item keyEquivalent] ?: @"") forKey:@"keyEquivalent"];
  [dict setObject:[NSNumber numberWithUnsignedInteger:[item keyEquivalentModifierMask]]
           forKey:@"keyEquivalentModifierMask"];

  NSData *imageData = GBMenuImageData([item image], GBMenuIconSide);
  if (imageData != nil)
    {
      [dict setObject:imageData forKey:@"image"];
    }
  /* The standard check and dash are Menu.app's own; only an image an
     application chose for itself is sent. */
  if ([item onStateImage] != [NSImage imageNamed:@"NSMenuCheckmark"])
    {
      NSData *data = GBMenuImageData([item onStateImage], GBMenuIconSide);
      if (data != nil)
        {
          [dict setObject:data forKey:@"onStateImage"];
        }
    }
  if ([item mixedStateImage] != [NSImage imageNamed:@"NSMenuMixedState"])
    {
      NSData *data = GBMenuImageData([item mixedStateImage], GBMenuIconSide);
      if (data != nil)
        {
          [dict setObject:data forKey:@"mixedStateImage"];
        }
    }
  NSData *offData = GBMenuImageData([item offStateImage], GBMenuIconSide);
  if (offData != nil)
    {
      [dict setObject:offData forKey:@"offStateImage"];
    }

  if ([item hasSubmenu])
    {
      NSDictionary *submenu = [self _serializeMenu:[item submenu]];
      if (submenu != nil)
        {
          [dict setObject:submenu forKey:@"submenu"];
        }
    }

  return dict;
}

- (NSDictionary *)_serializeMenu:(NSMenu *)menu
{
  NSDictionary *result = nil;

  if (menu == nil)
    {
      return nil;
    }

  /* Validating the items changes their enabled state, and every change
     reaches macintoshMenuDidChange:, which would start another full
     serialization and push to Menu.app from inside this one - one whole
     menu per changed item.  The depth lets that handler
     ignore the changes we cause here, and lets the submenus serialized
     through _serializeMenuItem: skip validating a tree the outermost call
     has already validated. */
  gSerializeDepth++;
  @try
    {
      if (gSerializeDepth == 1)
        {
          gFullSerializations++;
          [self _recursiveMenuUpdate:menu];
        }

      NSMutableArray *items = [NSMutableArray array];
      NSArray *itemArray = [menu itemArray];
      NSUInteger count = [itemArray count];

      for (NSUInteger i = 0; i < count; i++)
        {
          NSMenuItem *item = [itemArray objectAtIndex:i];
          NSDictionary *serialized = [self _serializeMenuItem:item];
          if (serialized != nil)
            {
              [items addObject:serialized];
            }
        }

      result = [NSDictionary dictionaryWithObjectsAndKeys:
                          ([menu title] ?: @""), @"title",
                          items, @"items",
                          nil];
    }
  @finally
    {
      gSerializeDepth--;
    }

  return result;
}

// Helper: serialize menu with index-paths so remote clients can refer to specific
// menu items deterministically.
- (NSDictionary *)_serializeMenuWithIndexPaths:(NSMenu *)menu
{
  if (menu == nil) return nil;
  NSMutableArray *items = [NSMutableArray array];
  NSArray *itemArray = [menu itemArray];
  for (NSUInteger i = 0; i < [itemArray count]; i++) {
    NSMenuItem *item = itemArray[i];
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    d[@"title"] = ([item title] ?: @"");
    d[@"enabled"] = @([item isEnabled]);
    d[@"state"] = @([item state]);
    d[@"isSeparator"] = @([item isSeparatorItem]);
    d[@"indexPath"] = @[@(i)];
    if ([item hasSubmenu]) {
      d[@"submenu"] = [self _serializeMenuWithIndexPaths:[item submenu]];
    }
    [items addObject:d];
  }
  return @{ @"title": ([menu title] ?: @""), @"items": items };
}

// Helper: walk a serialized menu item tree and generate a unique ID for each
// item. Format: menuitem:<windowId>:<idx0>.<idx1>...
- (NSString *)_menuItemIDForWindow:(NSNumber *)windowId indexPath:(NSArray *)indexPath
{
  NSMutableArray *parts = [NSMutableArray array];
  for (NSNumber *n in indexPath) [parts addObject:[n stringValue]];
  NSString *path = [parts componentsJoinedByString:@"."];
  return [NSString stringWithFormat:@"menuitem:%@:%@", windowId ?: @0, path ?: @"0"];
}

- (void)_menuClientConnectionDidDie:(NSNotification *)notification
{
  NSDebugLog(@"GBMenuClient: Menu client connection died");
  [self _teardownMenuClientConnection];
  /* Re-register so Menu.app keeps seeing this app's menu after a name-server
     restart. */
  [self _ensureMenuClientRegistered: NO];
}

/* An application may open a modal panel before its run loop ever ran in the
   default mode (a question at launch); Menu.app would show no menus until
   that panel is answered. */
static NSArray *GBMenuPushModes(void)
{
  return @[NSDefaultRunLoopMode, NSModalPanelRunLoopMode];
}

/* Every push of a whole menu goes through here.  While an application
   starts, its main menu is set, its window becomes key, it becomes active
   and its items change one after the other, and opening a window changes
   many items at once: a push for each of these validated and serialized the
   same menu again and again (three times in every launch, once per changed
   item before the pushes were first coalesced, which stalled the app for
   seconds).  The requests are collected instead and sent together by
   -gb_sendPendingMenus.  A request made after that starts the next push, so
   the last state always goes out.

   A window's menu goes a moment after the first request for a window, as
   it always did: which window is key by then (the document, or the sheet
   that has come down on it meanwhile) decides which of them Menu.app gets a
   menu for, and that must not depend on when the application's own menu
   happened to be asked for.  The application's menu goes with it, or a
   moment after its own first request when no window is waiting. */
- (void) _requestPushOfApplicationMenu: (BOOL)application window: (NSWindow *)window
{
  if (awaitingMenuServer)
    {
      /* Nobody to send to, and -menuServerLinkDidConnect: pushes the
         application's menu and the key window's when there is. */
      return;
    }
  if (window != nil)
    {
      /* As before, of several windows only the last one asked for is sent;
         the others get theirs when they become key. */
      gPendingMenuWindow = window;
      if (!gWindowPushScheduled)
        {
          gWindowPushScheduled = YES;
          [self performSelector: @selector(gb_sendPendingMenus)
                     withObject: nil
                     afterDelay: 0.1
                        inModes: GBMenuPushModes()];
        }
    }
  if (application)
    {
      gPushWantsApplicationMenu = YES;
      if (!gApplicationPushScheduled && !gWindowPushScheduled)
        {
          gApplicationPushScheduled = YES;
          [self performSelector: @selector(gb_sendPendingApplicationMenu)
                     withObject: nil
                     afterDelay: 0.1
                        inModes: GBMenuPushModes()];
        }
    }
}

- (void) gb_sendPendingApplicationMenu
{
  gApplicationPushScheduled = NO;
  if (gWindowPushScheduled)
    {
      /* A window's menu is about to go, at most as much later as this was
         waited for: the application's menu goes with it, from the same
         validation and serialization. */
      return;
    }
  [self gb_sendPendingMenus];
}

- (void) gb_sendPendingMenus
{
  BOOL application = gPushWantsApplicationMenu;
  NSWindow *window = gPendingMenuWindow;

  /* Called ahead of a delayed perform (Menu.app asked, or has just
     answered), that one would otherwise fire with nothing left to send. */
  if (gWindowPushScheduled)
    {
      [NSObject cancelPreviousPerformRequestsWithTarget: self
                                               selector: @selector(gb_sendPendingMenus)
                                                 object: nil];
    }
  if (gApplicationPushScheduled)
    {
      [NSObject cancelPreviousPerformRequestsWithTarget: self
                                               selector: @selector(gb_sendPendingApplicationMenu)
                                                 object: nil];
    }
  gWindowPushScheduled = NO;
  gApplicationPushScheduled = NO;
  gPushWantsApplicationMenu = NO;
  gPendingMenuWindow = nil;
  if (awaitingMenuServer)
    {
      return;
    }

  NSMenu *applicationMenu = nil;
  if (application)
    {
      NSMenu *mainMenu = [NSApp mainMenu];
      if (mainMenu != nil && [mainMenu numberOfItems] > 0
          && [self _ensureMenuClientRegistered: NO])
        {
          applicationMenu = mainMenu;
        }
    }
  NSNumber *windowId = (window != nil) ? [self _windowIdentifierForWindow: window] : nil;
  NSMenu *windowMenu = (windowId != nil) ? [menuByWindowId objectForKey: windowId] : nil;

  /* The window's menu is the application's main menu, so one validation
     and one serialization serve both. */
  NSDictionary *applicationData = nil;
  NSDictionary *windowData = nil;
  if (applicationMenu != nil)
    {
      applicationData = [self _serializeMenu: applicationMenu];
    }
  if (windowMenu != nil)
    {
      windowData = (windowMenu == applicationMenu)
        ? applicationData : [self _serializeMenu: windowMenu];
    }

  if (applicationData != nil)
    {
      [serverLink updateApplicationMenu: applicationData];
    }
  if (windowData != nil)
    {
      [serverLink updateMenu: windowData forWindow: windowId];
      [self _statesWereSentWithMenu: windowMenu
                          forWindow: windowId
               withApplicationMenu: (applicationData != nil)];
    }
}

/* A whole menu carries its states.  They used to be forgotten here, which
   made the check after the next events validate the menu twice and send
   every state once more.  The tree was validated a moment ago by
   _serializeMenu:, so the states are read off it as they were sent, and the
   check sends only what changes from now on. */
- (void) _statesWereSentWithMenu: (NSMenu *)menu
                       forWindow: (NSNumber *)windowId
            withApplicationMenu: (BOOL)applicationMenuSent
{
  NSDictionary *states = [self _serializeMenuWithIndexPaths: menu];

  gLastStates = states;
  gLastStatesWindow = windowId;
  /* The states push that followed every whole menu also refreshed the
     application-level menu, which shows the same items when the app has no
     window; it still gets them when it was not sent itself just now. */
  if (!applicationMenuSent && states != nil && menu == [NSApp mainMenu])
    {
      [serverLink updateApplicationStates: states];
    }
  if ([windowId isEqual: [self _keyWindowIdentifier]])
    {
      /* What the pending check would validate was validated and sent just
         now; the next events schedule it again. */
      [NSObject cancelPreviousPerformRequestsWithTarget: self
                                               selector: @selector(_pushMenuEnabledStatesIfChanged)
                                                 object: nil];
    }
}

- (NSNumber *) _keyWindowIdentifier
{
  NSWindow *keyWindow = [NSApp keyWindow];

  return (keyWindow != nil) ? [self _windowIdentifierForWindow: keyWindow] : nil;
}

- (void) macintoshMenuDidChange: (NSNotification*)notification
{
  NSMenu *menu = [notification object];

  if (gSerializeDepth > 0)
    {
      /* Caused by the validation in _serializeMenu:, whose result already
         carries the new state. */
      return;
    }

  if ([NSApp mainMenu] == menu)
    {
      NSWindow *keyWindow = [NSApp keyWindow];
      if (keyWindow != nil)
        {
          NSDebugLog(@"GBMenuClient: Syncing GNUstep menu for key window: %@", keyWindow);
          [self setMenu: menu forWindow: keyWindow];
        }
      else
        {
          NSDebugLog(@"GBMenuClient: No key window available for menu change notification");
        }
      /* Always keep the application-level menu in sync too.  This is what the
         menu bar shows when the app is frontmost but has no window (windowless
         app, or the last window closed). */
      [self _requestPushOfApplicationMenu: YES window: nil];
    }
}

- (void) applicationDidBecomeActive: (NSNotification*)notification
{
  (void)notification;
  /* A windowless app can become the active application (e.g. via Alt-Tab or
     the app launcher) without any window becoming key.  Re-push the app menu
     so Menu.app is guaranteed to show it.  It goes with whatever else the
     activation brings (a window that becomes key, items that change),
     where it used to be validated and serialized on its own first. */
  [self _requestPushOfApplicationMenu: YES window: nil];
}

- (void) applicationWillTerminate: (NSNotification*)notification
{
  (void)notification;
  [serverLink unregisterApplication];
  /* The link thread dies with the process; give the last message a moment
     without letting a hung Menu.app hold up quitting. */
  [serverLink flushWaitingAtMost: 0.25];
}

- (void) windowDidBecomeKey: (NSNotification*)notification
{
  NSWindow *window = [notification object];
  
  // When a window becomes key, send its menu to Menu.app
  // This ensures menus are available when the Menu component scans after window activation
  NSMenu *mainMenu = [NSApp mainMenu];

  if (mainMenu != nil && [mainMenu numberOfItems] > 0)
    {
      NSDebugLog(@"GBMenuClient: Window became key, syncing GNUstep menu: %@", window);
      [self setMenu: mainMenu forWindow: window];
    }
  else
    {
      NSDebugLog(@"GBMenuClient: Window became key but no main menu available: %@", window);
    }
}

/* Menu.app asks the client to re-push its application-level menu (startup
   recovery, or after the app's last window closed). */
- (oneway void)requestApplicationMenuUpdate
{
  NSDebugLog(@"GBMenuClient: requestApplicationMenuUpdate called");

  if (![NSThread isMainThread])
    {
      dispatch_async(dispatch_get_main_queue(), ^{
        [self requestApplicationMenuUpdate];
      });
      return;
    }

  /* Menu.app is waiting for it: sent now, with whatever else is pending. */
  gPushWantsApplicationMenu = YES;
  [self gb_sendPendingMenus];
}

- (oneway void)menuBarDidBeginTracking
{
  /* Observers touch windows, so post on the main thread.  Not through
     dispatch_get_main_queue(): GNUstep's run loop drains it only when some
     other event wakes it, which can be long after the press. */
  if (![NSThread isMainThread])
    {
      [self performSelectorOnMainThread: _cmd
                             withObject: nil
                          waitUntilDone: NO
                                  modes: @[NSDefaultRunLoopMode,
                                           NSEventTrackingRunLoopMode,
                                           NSModalPanelRunLoopMode]];
      return;
    }
  [[NSNotificationCenter defaultCenter]
    postNotificationName: GBMenuBarDidBeginTrackingNotification
                  object: nil];
}

#pragma mark - Menu state push

// Push only the enabled/state values for the current key window's menu to
// Menu.app without a full menu rebuild.  This is called after menu tracking
// ends so that PostScript/Paste/Select All etc. immediately update the menu
// bar when the user next looks at it.
- (void)_pushMenuEnabledStates
{
  [self _pushMenuEnabledStatesValidated: nil ofMenu: nil];
}

/* With states, the ones the caller has just validated and read off the given
   menu, which are then sent as they are instead of being validated and
   serialized a second time. */
- (void)_pushMenuEnabledStatesValidated:(NSDictionary *)states ofMenu:(NSMenu *)statesMenu
{
  NSDictionary *windowData = nil;
  NSMenu *windowMenu = nil;
  NSNumber *windowId = [self _keyWindowIdentifier];

  if (awaitingMenuServer)
    {
      /* Nobody to send to; the whole menus go when Menu.app answers. */
      return;
    }

  /* Choosing an item in Menu.app can leave the application without a key
     window; the menu bar still shows the menu of the window it acted for. */
  if (windowId == nil)
    {
      windowId = lastActionWindowId;
    }

  if (windowId != nil)
    {
      windowMenu = [menuByWindowId objectForKey:windowId];
    }
  if (windowMenu != nil)
    {
      if (states != nil && statesMenu == windowMenu)
        {
          windowData = states;
        }
      else
        {
          // Recursively validate ALL items (visible and hidden) before we push
          // states to Menu.app.  Without this, submenu items retain stale
          // enabled/state values.
          [self _recursiveMenuUpdate:windowMenu];
          windowData = [self _serializeMenuWithIndexPaths:windowMenu];
        }
      if (windowData != nil)
        {
          [serverLink updateStates: windowData forWindow: windowId];
          gLastStates = windowData;
          gLastStatesWindow = windowId;
        }
    }

  /* Also refresh the application-level menu's enabled/state values so a
     windowless frontmost app sees fresh states in the menu bar.  It is
     usually the same menu as the window's, already validated above. */
  NSMenu *mainMenu = [NSApp mainMenu];
  if (mainMenu != nil && [mainMenu numberOfItems] > 0)
    {
      NSDictionary *appData = windowData;
      if (mainMenu != windowMenu || appData == nil)
        {
          [self _recursiveMenuUpdate:mainMenu];
          appData = [self _serializeMenuWithIndexPaths:mainMenu];
        }
      if (appData != nil)
        {
          [serverLink updateApplicationStates: appData];
        }
    }
}

// Recursively call [menu update] on the given menu and ALL its submenus,
// regardless of visibility.  GNUstep's built-in [NSMenu update] only calls
// _autoenableItem: on items in visible menus (via _updateSubmenu); hidden
// submenus keep stale enabled states.  This helper ensures every item in the
// tree gets fresh validation before we push states to Menu.app.
/* Pushes the states once the action that changed them has run.  Not through
   dispatch_get_main_queue(): GNUstep's run loop drains it only when some
   other event wakes it, so Paste stayed disabled after a Copy chosen in the
   menu bar until the pointer moved.  Requests made in one pass of the run
   loop are pushed once.  Called on the main thread. */
- (void)_schedulePushMenuEnabledStates
{
  [NSObject cancelPreviousPerformRequestsWithTarget:self
                                           selector:@selector(_pushMenuEnabledStates)
                                             object:nil];
  [self performSelector:@selector(_pushMenuEnabledStates)
             withObject:nil
             afterDelay:0
                inModes:@[NSDefaultRunLoopMode, NSEventTrackingRunLoopMode,
                          NSModalPanelRunLoopMode]];
}

/* The application handled events: once they pause, the states of the key
   window's menu are validated again and sent if any changed.  Waiting for the
   pause keeps a drag or fast typing from validating the menus at every
   event. */
- (void)applicationDidUpdate:(NSNotification *)note
{
  (void)note;
  [NSObject cancelPreviousPerformRequestsWithTarget:self
                                           selector:@selector(_pushMenuEnabledStatesIfChanged)
                                             object:nil];
  [self performSelector:@selector(_pushMenuEnabledStatesIfChanged)
             withObject:nil
             afterDelay:0.15
                inModes:GBMenuPushModes()];
}

- (void)_pushMenuEnabledStatesIfChanged
{
  if (awaitingMenuServer)
    {
      /* Nobody to send a change to. */
      return;
    }
  NSNumber *windowId = [self _keyWindowIdentifier];
  NSMenu *windowMenu = windowId ? [menuByWindowId objectForKey:windowId] : nil;
  if (windowMenu == nil)
    {
      return;
    }
  [self _recursiveMenuUpdate:windowMenu];
  NSDictionary *states = [self _serializeMenuWithIndexPaths:windowMenu];
  if (states == nil
      || ([windowId isEqual:gLastStatesWindow] && [states isEqual:gLastStates]))
    {
      return;
    }
  [self _pushMenuEnabledStatesValidated: states ofMenu: windowMenu];
}

- (void)_recursiveMenuUpdate:(NSMenu *)menu
{
  if (!menu) return;
  [menu update];
  for (NSMenuItem *item in [menu itemArray])
    {
      if ([item hasSubmenu])
        {
          [self _recursiveMenuUpdate:[item submenu]];
        }
    }
}

// NSMenuDidSendActionNotification - fired after ANY action is sent through a
// menu item, including keyboard shortcuts that match menu items.  We push
// updated enabled/state to Menu.app so the menu bar is always current.
// This is more efficient than a polling timer - we only push when something
// might have changed.
- (void)menuDidSendAction:(NSNotification *)note
{
  (void)note;
  [self _schedulePushMenuEnabledStates];
}

// NSMenuDidEndTrackingNotification - fired after any menu tracking session
// finishes.  Extra safety net for cases where the action is sent outside
// the menu item path.
- (void)menuDidEndTracking:(NSNotification *)note
{
  (void)note;
  [self _schedulePushMenuEnabledStates];
}

- (void) setMenu:(NSMenu*)m forWindow:(NSWindow*)w
{
  NSNumber *windowId = [self _windowIdentifierForWindow:w];
  if (windowId == nil)
    {
      NSDebugLog(@"GBMenuClient: Could not resolve window identifier, using standard menu for window: %@", w);
      NSDebugLog(@"GBMenuClient: Could not resolve window identifier, using standard menu for window: %@", w);
      if (!gForceExternalMenuByEnv)
        {
          [self _setStandardMenu: m forWindow: w];
        }
      return;
    }

  if (m == nil || [m numberOfItems] == 0)
    {
      NSDebugLog(@"GBMenuClient: Menu is nil or empty (items=%ld)", (long)[m numberOfItems]);
      BOOL hadMenu = ([menuByWindowId objectForKey:windowId] != nil);
      [menuByWindowId removeObjectForKey:windowId];

      if (hadMenu)
        {
          [serverLink unregisterWindow: windowId];
        }

      NSDebugLog(@"GBMenuClient: Menu is nil or empty, using standard menu for window: %@", w);
      if (!gForceExternalMenuByEnv)
        {
          [self _setStandardMenu: m forWindow: w];
        }
      return;
    }

  // NSDebugLog(@"GBMenuClient: Storing menu in cache for windowId=%@, menu has %ld items", windowId, (long)[m numberOfItems]);
  // TOM: i believe this is redundant
  // [m update];

  [menuByWindowId setObject:m forKey:windowId];

  if (![self _ensureMenuClientRegistered: NO])
    {
      NSDebugLog(@"GBMenuClient: Failed to register GNUstep menu client, using standard menu for window: %@", w);
      NSDebugLog(@"GBMenuClient: Failed to register GNUstep menu client, using standard menu for window: %@", w);
      if (!gForceExternalMenuByEnv)
        {
          [self _setStandardMenu: m forWindow: w];
        }
      return;
    }

  [self _requestPushOfApplicationMenu: NO window: w];
}

- (void)_performMenuActionFromIPC:(NSDictionary *)info
{
  NSNumber *windowId = [info objectForKey:@"windowId"];
  NSArray *indexPath = [info objectForKey:@"indexPath"];

  /* Each early return below drops a menu action sent by Menu.app; log them,
     since a dropped action otherwise leaves no trace at all. */
  if (windowId == nil || indexPath == nil)
    {
      NSLog(@"GBMenuClient: dropping menu action: window %@, index path %@", windowId, indexPath);
      return;
    }

  NSMenu *menu = [menuByWindowId objectForKey:windowId];
  if (menu == nil)
    {
      if ([menuByWindowId count] == 1)
        {
          menu = [[menuByWindowId allValues] firstObject];
        }
      else if ([menuByWindowId count] > 0)
        {
          menu = [[menuByWindowId allValues] firstObject];
        }

      if (menu == nil)
        {
          menu = [NSApp mainMenu];
        }

      if (menu == nil)
        {
          NSLog(@"GBMenuClient: dropping menu action %@: no menu for window %@", indexPath, windowId);
          return;
        }
    }

  NSMenuItem *menuItem = GBMenuItemForIndexPath(menu, indexPath);
  lastActionWindowId = windowId;
  if (menuItem == nil)
    {
      NSLog(@"GBMenuClient: dropping menu action: no item at %@ in the menu of window %@", indexPath, windowId);
      return;
    }

  /* Clicking Menu.app's bar can deactivate the application, which resigns
     its key and main windows.  An action sent to the first responder would
     then be validated against no window at all and dropped as disabled.
     The click chose this application's menu, so it is active again, which
     gives the window that was key before the click its status back. */
  if (![NSApp isActive])
    {
      [NSApp activateIgnoringOtherApps:YES];
    }

  /* The enabled flag is only as fresh as the last validation, which AppKit
     runs after X events.  An action that arrived over DO (e.g. Select All from
     Menu.app) changes the state without such an event, so a Copy chosen right
     after it would be dropped as disabled. */
  [[menuItem menu] update];
  if (![menuItem isEnabled])
    {
      NSLog(@"GBMenuClient: dropping menu action '%@': item is disabled", [menuItem title]);
      return;
    }

  SEL action = [menuItem action];
  id target = [menuItem target];

  if (action == NULL)
    {
      NSLog(@"GBMenuClient: dropping menu action '%@': item has no action", [menuItem title]);
      return;
    }

  [NSApp sendAction:action to:target from:menuItem];

  /* -sendAction:to:from: posts no NSMenuDidSendActionNotification. */
  [self _schedulePushMenuEnabledStates];
}

- (bycopy id)refreshedMenuDataForWindow:(NSNumber *)windowId
{
  /* NSMenu items are not created on demand, so there is nothing to refresh. */
  return nil;
}

- (oneway void)activateMenuItemAtPath:(NSArray *)indexPath forWindow:(NSNumber *)windowId
{
  NSDebugLog(@"GBMenuClient: activateMenuItemAtPath called - indexPath: %@, windowId: %@", indexPath, windowId);
  NSDebugLog(@"GBMenuClient: activateMenuItemAtPath called - indexPath: %@, windowId: %@", indexPath, windowId);
  
  NSDictionary *payload = [NSDictionary dictionaryWithObjectsAndKeys:
                           indexPath ?: [NSArray array], @"indexPath",
                           windowId ?: [NSNumber numberWithUnsignedInt:0], @"windowId",
                           nil];

  if (![NSThread isMainThread])
    {
      /* Logged because the action then depends on the libdispatch main
         queue being drained by the run loop; if it never runs, this line is
         the only trace. */
      NSLog(@"GBMenuClient: menu action %@ arrived off the main thread, handing it to the main queue", indexPath);
      dispatch_async(dispatch_get_main_queue(), ^{
        [self _performMenuActionFromIPC:payload];
      });
      return;
    }

  NSDebugLog(@"GBMenuClient: On main thread, calling _performMenuActionFromIPC directly");
  [self _performMenuActionFromIPC:payload];
}

// Recursively collect @[title, enabled, state] triples from a menu tree.
// Returns a flat NSArray - no nested dictionaries - so it copies over DO
// in a single batch regardless of bycopy support.
- (NSArray *)_collectFlatStates:(NSMenu *)menu
{
  NSMutableArray *result = [NSMutableArray array];
  for (NSMenuItem *item in [menu itemArray]) {
    if ([item isSeparatorItem]) continue;
    NSString *title = [item title];
    if (!title || [title length] == 0) continue;
    NSArray *entry = @[ title, @([item isEnabled]), @([item state]) ];
    [result addObject:[[GBCopiedArray alloc] initWithItems: entry]];
    if ([item hasSubmenu]) {
      [result addObjectsFromArray:[self _collectFlatStates:[item submenu]]];
    }
  }
  return result;
}

- (bycopy id)validateMenuStateForWindow:(NSNumber *)windowId
{
  NSDebugLog(@"GBMenuClient: validateMenuStateForWindow called - windowId: %@", windowId);

  if (![NSThread isMainThread])
    {
      __block id result = nil;
      dispatch_sync(dispatch_get_main_queue(), ^{
        result = [self validateMenuStateForWindow:windowId];
      });
      return result;
    }

  // Find the menu for this window
  NSMenu *menu = nil;
  if (windowId)
    {
      menu = [menuByWindowId objectForKey:windowId];
    }

  // Fallback: use key window's menu
  if (!menu)
    {
      NSWindow *keyWindow = [NSApp keyWindow];
      if (keyWindow)
        {
          NSNumber *keyWinId = [self _windowIdentifierForWindow:keyWindow];
          if (keyWinId)
            {
              menu = [menuByWindowId objectForKey:keyWinId];
            }
        }
    }

  // Last resort: first cached menu
  if (!menu && [menuByWindowId count] > 0)
    {
      menu = [[menuByWindowId allValues] firstObject];
    }

  // Final fallback: the application's main menu (windowless app, or the
  // menu was never associated with a window).
  if (!menu)
    {
      menu = [NSApp mainMenu];
    }

  if (!menu)
    {
      NSDebugLog(@"GBMenuClient: validateMenuStateForWindow: no menu found for window %@", windowId);
      return nil;
    }

  // Recursively validate ALL items before collecting states
  [self _recursiveMenuUpdate:menu];

  // Return a flat array of @[title, enabled, state] triples.
  // No nested dictionaries - copies over DO in one batch instantly.
  NSArray *flat = [[GBCopiedArray alloc] initWithItems: [self _collectFlatStates:menu]];
  NSDebugLog(@"GBMenuClient: validateMenuStateForWindow: returning %lu flat items for window %@",
         (unsigned long)[flat count], windowId);
  return flat;
}

- (oneway void)requestMenuUpdateForWindow:(NSNumber *)windowId
{
  NSDebugLog(@"GBMenuClient: requestMenuUpdateForWindow called - windowId: %@", windowId);
  NSDebugLog(@"GBMenuClient: requestMenuUpdateForWindow called - windowId: %@", windowId);

  if (![NSThread isMainThread])
    {
      dispatch_async(dispatch_get_main_queue(), ^{
        [self requestMenuUpdateForWindow:windowId];
      });
      return;
    }

  // Find the window and push its menu to Menu.app
  NSWindow *targetWindow = nil;
  for (NSWindow *w in [NSApp windows])
    {
      NSNumber *wid = [self _windowIdentifierForWindow:w];
      if (wid && [wid isEqualToNumber:windowId])
        {
          targetWindow = w;
          break;
        }
    }

  if (!targetWindow)
    {
      // Fallback: use key window
      targetWindow = [NSApp keyWindow];
    }

  if (targetWindow)
    {
      NSDebugLog(@"GBMenuClient: requestMenuUpdateForWindow: pushing menu for window %@", windowId);
      [self setMenu:[NSApp mainMenu] forWindow:targetWindow];
    }
  else
    {
      NSDebugLog(@"GBMenuClient: requestMenuUpdateForWindow: no window found for %@, cannot push", windowId);
    }
}

@end
