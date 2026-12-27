/*
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

/* ObjectTesting coverage for NSDocument+GB: the save panel asks for the file
 * type only when the document can be written as more than one. */

#import "Testing.h"
#import <AppKit/AppKit.h>

@interface Paper : NSDocument {
@public
  NSArray *types;
}
@end

@implementation Paper

- (NSArray *)writableTypesForSaveOperation:(NSSaveOperationType)operation
{
  return types;
}

@end

int main(void)
{
  @autoreleasepool {
    START_SET("file type in the save panel of a document")
    Paper *paper = [Paper new];

    paper->types = [[NSArray alloc] initWithObjects:@"Text", nil];
    PASS([paper shouldRunSavePanelWithAccessoryView] == NO, "one type is no question");
    paper->types = [[NSArray alloc] initWithObjects:@"Text", @"Rich Text", nil];
    PASS([paper shouldRunSavePanelWithAccessoryView], "two are");
    END_SET("file type in the save panel of a document")
  }
  return 0;
}
