/* GBMenuClient.h - this app's side of the Menu.app global menu bar
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

#import <AppKit/AppKit.h>
#import "GBMenuServerLink.h"

@protocol GSGNUstepMenuClient <NSObject>
- (oneway void)activateMenuItemAtPath:(NSArray *)indexPath
                            forWindow:(NSNumber *)windowId;
// Async push: Menu.app asks the client to send its current menu.
- (oneway void)requestMenuUpdateForWindow:(NSNumber *)windowId;
// Sync pull: Menu.app asks for fresh enabled/state data right before a submenu opens.
- (bycopy id)validateMenuStateForWindow:(NSNumber *)windowId;
// Async push: Menu.app asks the client to send its application-level menu.
- (oneway void)requestApplicationMenuUpdate;
// Sync pull of submenus that are filled when used; nil because AppKit menus are not.
- (bycopy id)refreshedMenuDataForWindow:(NSNumber *)windowId;
// Async notice: the user pressed the menu bar, which lives in Menu.app.
- (oneway void)menuBarDidBeginTracking;
@end

/* Posted on the main thread (object nil) when the user presses Menu.app's menu
 * bar.  That press is a click outside every window of this app that neither
 * reaches it nor makes it resign key or active, so whatever an outside click
 * dismisses has to listen for this as well. */
extern NSString *const GBMenuBarDidBeginTrackingNotification;

/* Takes the app's own menu bar off the screen for good once Menu.app shows
 * the menus instead, and keeps it off when the app becomes active again. */
void GBTakeDownInAppMenuBar(NSMenu *mainMenu);

@protocol GSGNUstepMenuServer <NSObject>
- (oneway void)updateMenuForWindow:(bycopy NSNumber *)windowId
                          menuData:(bycopy NSDictionary *)menuData
                        clientName:(bycopy NSString *)clientName;
- (oneway void)unregisterWindow:(bycopy NSNumber *)windowId
                     clientName:(bycopy NSString *)clientName;
// Lightweight: patches only enabled/state on the existing NSMenu without rebuilding.
- (oneway void)updateMenuEnabledStatesForWindow:(bycopy NSNumber *)windowId
                                       menuData:(bycopy NSDictionary *)menuData
                                     clientName:(bycopy NSString *)clientName;
// Application-level (frontmost-app) menu, keyed by clientName, not window.
- (oneway void)updateMenuForApplication:(bycopy NSDictionary *)menuData
                             clientName:(bycopy NSString *)clientName;
- (oneway void)unregisterApplication:(bycopy NSString *)clientName;
- (oneway void)updateApplicationMenuEnabledStates:(bycopy NSDictionary *)menuData
                                       clientName:(bycopy NSString *)clientName;
// A key equivalent chose an item of the top-level menu with this title.
- (oneway void)blinkMenuTitle:(bycopy NSString *)title
                   clientName:(bycopy NSString *)clientName;
@end

/* Registers this app as MenuClient.<pid> over Distributed Objects, connects
 * to io.github.gershwin-desktop.MenuServer and keeps Menu.app's copy of the menus
 * in sync.  It used to live on the Eau theme object; as a singleton it works
 * under any theme.  Started when the bundle finishes loading, which is inside
 * -[NSApplication _init] (before the theme loads and before any main menu
 * exists), so it sees every later menu change. */
@interface GBMenuClient : NSObject <GSGNUstepMenuClient, GBMenuServerLinkDelegate>
{
  NSMutableDictionary *menuByWindowId;
  NSString *menuClientName;
  NSConnection *menuClientConnection;
  NSPort *menuClientReceivePort;
  GBMenuServerLink *serverLink;
  BOOL menuServerAvailable;
  NSTimer *menuClientVerifyTimer;
  /* The window Menu.app last sent an action for: the one whose menu it
     shows, also while the application has no key window. */
  NSNumber *lastActionWindowId;
  /* YES from -init until the link to Menu.app connects for the first time.
     Whatever is pushed until then is dropped by the link, which keeps
     looking for Menu.app by itself, and everything is pushed when it
     connects, so until then no menu is validated or serialized at all. */
  BOOL awaitingMenuServer;
}

+ (GBMenuClient *)sharedClient;

/* How many times a whole menu was validated and serialized for Menu.app
 * since the process started; for the tests of how pushes are coalesced. */
+ (NSUInteger)fullSerializationCount;

/* YES when Menu.app shows the menu bar (or the environment forces external
 * menus), so the in-app menu bar for the main menu must stay hidden. */
- (BOOL)hidesInAppMenuBarForMenu:(NSMenu *)menu;

/* Called for -[GSTheme setMenu:forWindow:]: hands the menu to Menu.app, or
 * installs the standard in-window menu when Menu.app cannot take it. */
- (void)setMenu:(NSMenu *)m forWindow:(NSWindow *)w;

/* A key equivalent chose an item of the main menu: Menu.app highlights the
 * title of its top-level menu for a moment. */
- (void)blinkMenuTitle:(NSString *)title;

@end
