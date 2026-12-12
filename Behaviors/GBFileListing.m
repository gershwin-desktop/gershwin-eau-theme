/* GBFileListing.m - what an open/save dialog lists for one folder
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

#import "GBFileListing.h"
#include <fnmatch.h>

/* Directories that applications are normally opened as one file. */
static NSSet *PackageExtensions(void)
{
  static NSSet *set;
  @synchronized ([GBFileListing class])
    {
      if (set == nil)
        {
          set = [NSSet setWithObjects: @"app", @"bundle", @"framework", @"gorm", @"nib",
                 @"palette", @"prefpane", @"theme", @"service", @"rtfd", @"gsmenuextra",
                 @"plugin", @"appimage", nil];
        }
    }
  return set;
}

static NSString *NormalizedType(NSString *t)
{
  if ([t hasPrefix: @"."])
    {
      t = [t substringFromIndex: 1];
    }
  return [t lowercaseString];
}

/* The locale names are collated in: the user's language and region without
 * the variant. The C locale maps to en_US_POSIX, whose collation orders by
 * code point, so every uppercase name would sort before every lowercase one
 * whatever the case-insensitive flag says. */
static NSLocale *NameCollationLocale(void)
{
  static NSLocale *locale;
  @synchronized ([GBFileListing class])
    {
      if (locale == nil)
        {
          NSLocale *current = [NSLocale currentLocale];
          NSMutableDictionary *parts = [NSMutableDictionary dictionary];
          [parts setObject: [current objectForKey: NSLocaleLanguageCode]
                    forKey: NSLocaleLanguageCode];
          if ([current objectForKey: NSLocaleCountryCode] != nil)
            {
              [parts setObject: [current objectForKey: NSLocaleCountryCode]
                        forKey: NSLocaleCountryCode];
            }
          locale = [[NSLocale alloc] initWithLocaleIdentifier:
                      [NSLocale localeIdentifierFromComponents: parts]];
        }
    }
  return locale;
}

@interface GBFileEntry ()
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *path;
@property (nonatomic, copy) NSString *kind;
@property (nonatomic, copy) NSDate *modified;
@property (nonatomic) unsigned long long size;
@property (nonatomic) BOOL isDirectory;
@property (nonatomic) BOOL isPackage;
@property (nonatomic) BOOL isEnabled;
@property (nonatomic) BOOL isNavigable;
@end

@implementation GBFileEntry
@end

@implementation GBFileListing

- (instancetype)init
{
  if ((self = [super init]))
    {
      _sortKey = GBFileSortName;
      _sortAscending = YES;
    }
  return self;
}

- (void)setSortKey:(GBFileSortKey)key ascending:(BOOL)ascending
{
  _sortKey = key;
  _sortAscending = ascending;
}

+ (BOOL)isPackageAtPath:(NSString *)path
{
  return [PackageExtensions() containsObject: [[path pathExtension] lowercaseString]];
}

+ (NSString *)kindOfPath:(NSString *)path
{
  BOOL dir = NO;
  [[NSFileManager defaultManager] fileExistsAtPath: path isDirectory: &dir];
  NSString *ext = [[path pathExtension] lowercaseString];
  if (dir)
    {
      return [self isPackageAtPath: path] ? [ext capitalizedString] : @"Folder";
    }
  if ([ext length] == 0)
    {
      return @"Document";
    }
  return [NSString stringWithFormat: @"%@ document", [ext uppercaseString]];
}

+ (NSString *)displayNameForPath:(NSString *)path
{
  if ([path isEqual: @"/"])
    {
      return @"/";
    }
  return [path lastPathComponent];
}

+ (NSArray *)pathComponentsForPath:(NSString *)path
{
  NSMutableArray *r = [NSMutableArray array];
  NSString *p = [path stringByStandardizingPath];
  while (YES)
    {
      [r addObject: p];
      NSString *parent = [p stringByDeletingLastPathComponent];
      if ([p isEqual: @"/"] || [parent isEqual: p] || [parent length] == 0)
        {
          break;
        }
      p = parent;
    }
  if (![[r lastObject] isEqual: @"/"])
    {
      [r addObject: @"/"];
    }
  return r;
}

- (BOOL)typeAllowed:(NSString *)name
{
  if ([_allowedFileTypes count] == 0 || _allowsOtherFileTypes)
    {
      return YES;
    }
  NSString *ext = NormalizedType([name pathExtension]);
  NSUInteger i;
  for (i = 0; i < [_allowedFileTypes count]; i++)
    {
      if ([NormalizedType([_allowedFileTypes objectAtIndex: i]) isEqual: ext])
        {
          return YES;
        }
    }
  return NO;
}

- (NSArray *)entries
{
  NSFileManager *fm = [NSFileManager defaultManager];
  NSArray *names = [fm contentsOfDirectoryAtPath: _directory error: NULL];
  NSMutableArray *r = [NSMutableArray array];
  NSUInteger i;
  for (i = 0; i < [names count]; i++)
    {
      NSString *name = [names objectAtIndex: i];
      if (!_showsHiddenFiles && [name hasPrefix: @"."])
        {
          continue;
        }
      NSString *path = [_directory stringByAppendingPathComponent: name];
      NSDictionary *attrs = [fm attributesOfItemAtPath: path error: NULL];
      if (attrs == nil)
        {
          continue;
        }
      GBFileEntry *e = [[GBFileEntry alloc] init];
      e.name = name;
      e.path = path;
      e.modified = [attrs fileModificationDate];
      e.size = [attrs fileSize];
      e.isDirectory = [[attrs fileType] isEqual: NSFileTypeDirectory];
      e.isPackage = e.isDirectory && [GBFileListing isPackageAtPath: path];
      e.isNavigable = e.isDirectory && (!e.isPackage || _treatsFilePackagesAsDirectories);
      e.isEnabled = e.isDirectory || [self typeAllowed: name];
      e.kind = [GBFileListing kindOfPath: path];
      if ([_filter length] > 0 && ![GBFileListing name: name matchesFilter: _filter]
          && !([GBFileListing isFilterPattern: _filter] && e.isNavigable))
        {
          continue;
        }
      [r addObject: e];
    }

  BOOL asc = _sortAscending;
  GBFileSortKey key = _sortKey;
  NSLocale *collation = NameCollationLocale();
  [r sortUsingComparator: ^NSComparisonResult(GBFileEntry *a, GBFileEntry *b) {
    NSComparisonResult c = NSOrderedSame;
    switch (key)
      {
      case GBFileSortDate:
        c = [a.modified compare: b.modified];
        break;
      case GBFileSortSize:
        c = a.size < b.size ? NSOrderedAscending : (a.size > b.size ? NSOrderedDescending : NSOrderedSame);
        break;
      case GBFileSortKind:
        c = [a.kind caseInsensitiveCompare: b.kind];
        break;
      case GBFileSortName:
        break;
      }
    if (c == NSOrderedSame)
      {
        /* Numbers by value, so file2 comes before file10. */
        c = [a.name compare: b.name
                    options: NSCaseInsensitiveSearch | NSNumericSearch
                      range: NSMakeRange(0, [a.name length])
                     locale: collation];
      }
    return asc ? c : (NSComparisonResult)-c;
  }];
  return r;
}

+ (BOOL)isFilterPattern:(NSString *)text
{
  return [text rangeOfCharacterFromSet:
           [NSCharacterSet characterSetWithCharactersInString: @"*?["]].location != NSNotFound;
}

+ (BOOL)name:(NSString *)name matchesFilter:(NSString *)filter
{
  if (![self isFilterPattern: filter])
    {
      return [name rangeOfString: filter options: NSCaseInsensitiveSearch].location != NSNotFound;
    }
  /* Both sides lower case: FNM_CASEFOLD is not on every system. */
  const char *n = [[name lowercaseString] fileSystemRepresentation];
  NSString *pattern;
  for (pattern in [[filter lowercaseString] componentsSeparatedByString: @";"])
    {
      pattern = [pattern stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceCharacterSet]];
      if ([pattern length] > 0 && fnmatch([pattern fileSystemRepresentation], n, 0) == 0)
        {
          return YES;
        }
    }
  return NO;
}

+ (NSString *)completionForTypedPath:(NSString *)text base:(NSString *)base
{
  if ([text length] == 0 || [self isFilterPattern: text])
    {
      return nil;
    }
  if ([text isEqual: @"~"])
    {
      return @"/";
    }
  NSRange slash = [text rangeOfString: @"/" options: NSBackwardsSearch];
  NSString *folderPart = slash.location == NSNotFound ? @"" : [text substringToIndex: NSMaxRange(slash)];
  NSString *prefix = slash.location == NSNotFound ? text : [text substringFromIndex: NSMaxRange(slash)];
  if ([prefix length] == 0)
    {
      return nil;
    }
  NSString *folder = [folderPart stringByExpandingTildeInPath];
  if ([folder length] == 0)
    {
      folder = base;
    }
  else if (![folder isAbsolutePath])
    {
      folder = [base stringByAppendingPathComponent: folder];
    }
  if (folder == nil)
    {
      return nil;
    }
  NSFileManager *fm = [NSFileManager defaultManager];
  NSArray *names = [[fm contentsOfDirectoryAtPath: folder error: NULL]
                     sortedArrayUsingSelector: @selector(caseInsensitiveCompare:)];
  BOOL hidden = [prefix hasPrefix: @"."];
  NSString *name;
  for (name in names)
    {
      if ((!hidden && [name hasPrefix: @"."]) || ![name hasPrefix: prefix])
        {
          continue;
        }
      BOOL dir = NO;
      [fm fileExistsAtPath: [folder stringByAppendingPathComponent: name] isDirectory: &dir];
      NSString *rest = [name substringFromIndex: [prefix length]];
      if (dir)
        {
          rest = [rest stringByAppendingString: @"/"];
        }
      if ([rest length] > 0)
        {
          return rest;
        }
    }
  return nil;
}

@end
