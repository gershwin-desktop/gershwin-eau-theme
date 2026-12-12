/* GBFileListing.h - what an open/save dialog lists for one folder
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

#import <Foundation/Foundation.h>

typedef enum {
  GBFileSortName,
  GBFileSortDate,
  GBFileSortSize,
  GBFileSortKind
} GBFileSortKey;

/* One row of a folder listing. */
@interface GBFileEntry : NSObject
@property (nonatomic, readonly, copy) NSString *name;
@property (nonatomic, readonly, copy) NSString *path;
@property (nonatomic, readonly, copy) NSString *kind;
@property (nonatomic, readonly, copy) NSDate *modified;
@property (nonatomic, readonly) unsigned long long size;
@property (nonatomic, readonly) BOOL isDirectory;
@property (nonatomic, readonly) BOOL isPackage;
/* Folders always, files only when the allowed types match. */
@property (nonatomic, readonly) BOOL isEnabled;
/* A directory the dialog may open: not a package unless packages count as folders. */
@property (nonatomic, readonly) BOOL isNavigable;
@end

/* Pure model (no AppKit): reads a folder and applies the panel's settings.
 * The view asks for -entries again whenever a setting changes. */
@interface GBFileListing : NSObject
@property (nonatomic, copy) NSString *directory;
@property (nonatomic) BOOL showsHiddenFiles;
@property (nonatomic) BOOL treatsFilePackagesAsDirectories;
@property (nonatomic) BOOL allowsOtherFileTypes;
/* Extensions with or without a leading dot, any case; nil or empty means all. */
@property (nonatomic, copy) NSArray *allowedFileTypes;
/* Search text: entries whose name contains it, any case; nil shows all.
 * A pattern such as "*.txt" (several separated by ";") shows the names it
 * matches, any case, and every folder, to go on looking in. */
@property (nonatomic, copy) NSString *filter;
@property (nonatomic, readonly) GBFileSortKey sortKey;
@property (nonatomic, readonly) BOOL sortAscending;

- (void)setSortKey:(GBFileSortKey)key ascending:(BOOL)ascending;
- (NSArray *)entries;

/* The folder and every parent up to "/", nearest first (the folder popup). */
+ (NSArray *)pathComponentsForPath:(NSString *)path;
+ (NSString *)displayNameForPath:(NSString *)path;
+ (NSString *)kindOfPath:(NSString *)path;
+ (BOOL)isPackageAtPath:(NSString *)path;

/* YES for text with a wildcard ("*", "?" or "[") in it. */
+ (BOOL)isFilterPattern:(NSString *)text;
/* The search above, for one name. */
+ (BOOL)name:(NSString *)name matchesFilter:(NSString *)filter;
/* What completes a path being typed, or nil: the rest of the first name
 * (sorted, hidden ones only for a name started with ".") in the folder
 * typed that begins with the last part typed, with "/" after a folder.
 * Relative paths start in base; "~" is the home folder. */
+ (NSString *)completionForTypedPath:(NSString *)text base:(NSString *)base;
@end
