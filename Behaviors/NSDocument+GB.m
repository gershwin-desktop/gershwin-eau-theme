/*
 * NSDocument+GB.m
 *
 * The save panel of a document asks for the file type only when there is more
 * than one to choose from.  libs-gui always puts its "File Type" box there.
 *
 * TODO: Upstream to GNUstep - -[NSDocument shouldRunSavePanelWithAccessoryView]
 * should be NO by default for a document with one writable type.
 *
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

#import "GBRuntime.h"
#import <AppKit/AppKit.h>

@interface NSDocument (GBSaveTypes)
- (BOOL)gb_shouldRunSavePanelWithAccessoryView;
@end

@implementation NSDocument (GBSaveTypes)

+ (void)load
{
  GBSwizzleMethod(objc_getClass("NSDocument"), @selector(shouldRunSavePanelWithAccessoryView),
                  @selector(gb_shouldRunSavePanelWithAccessoryView));
}

- (BOOL)gb_shouldRunSavePanelWithAccessoryView
{
  return [self gb_shouldRunSavePanelWithAccessoryView] &&
         [[self writableTypesForSaveOperation:NSSaveAsOperation] count] > 1;
}

@end
