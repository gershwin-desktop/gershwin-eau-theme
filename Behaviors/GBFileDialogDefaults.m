/* GBFileDialogDefaults.m - what the open and save panels start with
 *
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

#import "GBFileDialogDefaults.h"

NSString *GBDefaultSaveName(NSString *given, NSString *requiredType)
{
  if ([given length] > 0)
    {
      return given;
    }
  NSString *name = NSLocalizedString(@"Untitled", @"");
  if ([requiredType length] > 0)
    {
      name = [name stringByAppendingPathExtension: requiredType];
    }
  return name;
}

NSRange GBSaveNameSelection(NSString *name)
{
  NSString *extension = [name pathExtension];
  NSUInteger length = [name length];
  /* A name that is only an extension (".profile") is all name. */
  if ([extension length] > 0 && [extension length] + 1 < length)
    {
      length -= [extension length] + 1;
    }
  return NSMakeRange(0, length);
}

CGFloat GBNameColumnWidth(CGFloat available, CGFloat others, CGFloat minWidth)
{
  return MAX(minWidth, floor(available - others));
}
