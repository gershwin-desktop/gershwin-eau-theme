/* GBFileDialogDefaults.h - what the open and save panels start with
 *
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

#import <Foundation/Foundation.h>

/* The name a save panel offers.  An app that passes no name gets "Untitled",
 * with the extension the panel requires, so the user can type over a word
 * instead of facing an empty field and a disabled Save button. */
NSString *GBDefaultSaveName(NSString *given, NSString *requiredType);

/* The part of the offered name to select: everything but the extension, so
 * typing replaces the name and keeps the type. */
NSRange GBSaveNameSelection(NSString *name);

/* The width of the list's Name column when the other columns keep theirs and
 * all of them together fill the visible width exactly. */
CGFloat GBNameColumnWidth(CGFloat available, CGFloat others, CGFloat minWidth);
