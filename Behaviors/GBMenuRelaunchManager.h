#import <Foundation/Foundation.h>

@interface GBMenuRelaunchManager : NSObject
+ (instancetype)sharedManager;
- (BOOL)captureMenuProcessSnapshotIfAvailable;
/* Whether a process named Menu of this user runs, answering or not: the
   menu bar is Menu's from the moment it starts, before its server is
   registered, so no application may put up its own bar meanwhile. */
- (BOOL)menuProcessIsRunning;
- (void)relaunchMenuProcessIfSnapshotAvailable;

@end
