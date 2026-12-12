/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

/* ObjectTesting coverage for GBFileListing: what the open/save dialogs list
 * for a folder (hidden files, allowed types, packages, sorting) and how a
 * path breaks into the folder popup's components. */

#import <Foundation/Foundation.h>
#import "Testing.h"
#import "GBFileListing.h"

static NSString *root;

static void touch(NSString *rel, NSString *content)
{
  NSString *p = [root stringByAppendingPathComponent: rel];
  [[NSFileManager defaultManager] createDirectoryAtPath: [p stringByDeletingLastPathComponent]
                            withIntermediateDirectories: YES attributes: nil error: NULL];
  [[content dataUsingEncoding: NSUTF8StringEncoding] writeToFile: p atomically: NO];
}

static NSArray *names(NSArray *entries)
{
  NSMutableArray *r = [NSMutableArray array];
  NSUInteger i;
  for (i = 0; i < [entries count]; i++)
    {
      [r addObject: [[entries objectAtIndex: i] name]];
    }
  return r;
}

static GBFileEntry *entryNamed(NSArray *entries, NSString *name)
{
  NSUInteger i;
  for (i = 0; i < [entries count]; i++)
    {
      if ([[[entries objectAtIndex: i] name] isEqual: name])
        {
          return [entries objectAtIndex: i];
        }
    }
  return nil;
}

int main(void)
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  root = [[NSTemporaryDirectory() stringByAppendingPathComponent:
    [NSString stringWithFormat: @"gbfl-%d", (int)getpid()]] retain];

  touch(@"b.txt", @"bb");
  touch(@"A.txt", @"a");
  touch(@"c.png", @"cccc");
  touch(@".hidden", @"h");
  touch(@"folder/inner.txt", @"i");
  touch(@"Thing.app/Contents/x", @"x");

  GBFileListing *l = [[GBFileListing alloc] init];
  [l setDirectory: root];

  NSArray *e = [l entries];
  PASS(![names(e) containsObject: @".hidden"], "hidden files are not listed by default");
  PASS([[names(e) objectAtIndex: 0] isEqual: @"A.txt"], "name sort ignores case");
  PASS([names(e) isEqual: ([NSArray arrayWithObjects:
    @"A.txt", @"b.txt", @"c.png", @"folder", @"Thing.app", nil])],
       "default order is by name, folders mixed in");

  [l setShowsHiddenFiles: YES];
  PASS([names([l entries]) containsObject: @".hidden"], "hidden files listed when asked");
  [l setShowsHiddenFiles: NO];

  GBFileEntry *folder = entryNamed([l entries], @"folder");
  PASS([folder isDirectory] && ![folder isPackage], "plain folder is a directory");
  PASS([folder isEnabled], "folders are always enabled");

  GBFileEntry *app = entryNamed([l entries], @"Thing.app");
  PASS([app isPackage], "bundle with a package extension is a package");
  PASS([app isDirectory], "a package is still a directory on disk");
  PASS(![app isNavigable], "a package is not entered by default");
  [l setTreatsFilePackagesAsDirectories: YES];
  PASS([entryNamed([l entries], @"Thing.app") isNavigable],
       "a package is entered when packages count as folders");
  [l setTreatsFilePackagesAsDirectories: NO];

  [l setAllowedFileTypes: [NSArray arrayWithObject: @"txt"]];
  e = [l entries];
  PASS([[entryNamed(e, @"b.txt") description] length] > 0 && [entryNamed(e, @"b.txt") isEnabled],
       "file with an allowed extension is enabled");
  PASS(![entryNamed(e, @"c.png") isEnabled], "other files are listed but disabled");
  PASS([entryNamed(e, @"folder") isEnabled], "folders stay enabled with a type filter");
  [l setAllowsOtherFileTypes: YES];
  PASS([entryNamed([l entries], @"c.png") isEnabled], "allowsOtherFileTypes enables the rest");
  [l setAllowsOtherFileTypes: NO];
  [l setAllowedFileTypes: [NSArray arrayWithObject: @".TXT"]];
  PASS([entryNamed([l entries], @"b.txt") isEnabled],
       "type match ignores case and a leading dot");
  [l setAllowedFileTypes: nil];
  PASS([entryNamed([l entries], @"c.png") isEnabled], "no type filter enables everything");

  [l setSortKey: GBFileSortSize ascending: NO];
  PASS([[[[l entries] objectAtIndex: 0] name] isEqual: @"c.png"] ||
       [[[[l entries] objectAtIndex: 0] name] isEqual: @"Thing.app"] ||
       [[[[l entries] objectAtIndex: 0] name] isEqual: @"folder"],
       "size sort descending puts the largest first");
  GBFileEntry *c = entryNamed([l entries], @"c.png");
  PASS([c size] == 4, "size is the file size in bytes");

  [l setSortKey: GBFileSortName ascending: NO];
  PASS([[names([l entries]) objectAtIndex: 0] isEqual: @"Thing.app"],
       "name sort descending reverses");

  touch(@"num/file10", @"");
  touch(@"num/file2", @"");
  touch(@"num/File3", @"");
  [l setSortKey: GBFileSortName ascending: YES];
  [l setDirectory: [root stringByAppendingPathComponent: @"num"]];
  PASS([names([l entries]) isEqual: ([NSArray arrayWithObjects:
    @"file2", @"File3", @"file10", nil])],
       "names sort numbers by value and ignore case together");
  [l setDirectory: root];

  [l setFilter: @"png"];
  PASS([names([l entries]) isEqual: [NSArray arrayWithObject: @"c.png"]],
       "search filter keeps names that contain the text, any case");
  [l setFilter: nil];

  [l setFilter: @"*.TXT"];
  PASS([names([l entries]) isEqual: ([NSArray arrayWithObjects:
    @"A.txt", @"b.txt", @"folder", @"num", nil])],
       "a pattern keeps the names it matches, any case, and the folders (%s)",
       [[names([l entries]) description] UTF8String]);
  [l setFilter: @"*.png; *.app"];
  PASS([names([l entries]) isEqual: ([NSArray arrayWithObjects:
    @"c.png", @"folder", @"num", @"Thing.app", nil])],
       "patterns separated by ; each match, a package is matched like a file");
  [l setFilter: @"?.txt"];
  PASS([names([l entries]) isEqual: ([NSArray arrayWithObjects:
    @"A.txt", @"b.txt", @"folder", @"num", nil])], "? stands for one character");
  [l setFilter: @"*.none"];
  PASS([names([l entries]) isEqual: ([NSArray arrayWithObjects: @"folder", @"num", nil])],
       "a pattern nothing matches still shows the folders");
  [l setFilter: nil];
  PASS([GBFileListing isFilterPattern: @"*.txt"] && [GBFileListing isFilterPattern: @"a?"]
       && [GBFileListing isFilterPattern: @"[ab].txt"] && ![GBFileListing isFilterPattern: @"a.txt"],
       "wildcards make a pattern");

  PASS([[GBFileListing completionForTypedPath: @"fo" base: root] isEqual: @"lder/"],
       "a folder name is completed with /");
  PASS([[GBFileListing completionForTypedPath: @"folder" base: root] isEqual: @"/"],
       "a whole folder name gets its /");
  PASS([[GBFileListing completionForTypedPath: @"folder/in" base: root] isEqual: @"ner.txt"],
       "a name inside a folder typed is completed");
  PASS([[GBFileListing completionForTypedPath:
          [root stringByAppendingPathComponent: @"c."] base: @"/"] isEqual: @"png"],
       "an absolute path is completed");
  PASS([GBFileListing completionForTypedPath: @"b.txt" base: root] == nil,
       "a whole file name needs nothing more");
  PASS([GBFileListing completionForTypedPath: @"x" base: root] == nil, "no match, no completion");
  PASS([GBFileListing completionForTypedPath: @"folder/" base: root] == nil,
       "nothing is offered before a name is started");
  PASS([GBFileListing completionForTypedPath: @"*.t" base: root] == nil, "patterns are not completed");
  PASS([[GBFileListing completionForTypedPath: @".h" base: root] isEqual: @"idden"],
       "hidden names only for a name started with a dot");
  PASS([[GBFileListing completionForTypedPath: @"~" base: root] isEqual: @"/"], "~ gets its /");
  touch(@"Archive/x", @"x");
  PASS([[GBFileListing completionForTypedPath: @"A" base: root] isEqual: @".txt"],
       "the first name in sorted order wins");

  [l setDirectory: [root stringByAppendingPathComponent: @"nonexistent"]];
  PASS([[l entries] count] == 0, "a missing folder lists nothing");

  NSArray *pc = [GBFileListing pathComponentsForPath: @"/usr/local/bin"];
  PASS([pc isEqual: ([NSArray arrayWithObjects:
    @"/usr/local/bin", @"/usr/local", @"/usr", @"/", nil])],
       "path components run from the folder up to the root");
  PASS([[GBFileListing pathComponentsForPath: @"/"] isEqual: [NSArray arrayWithObject: @"/"]],
       "root has one component");

  PASS([[GBFileListing displayNameForPath: @"/"] length] > 0, "root has a display name");
  PASS([[GBFileListing displayNameForPath: @"/usr/bin"] isEqual: @"bin"],
       "display name is the last component");

  PASS([GBFileListing kindOfPath: @"/usr"] != nil, "every path has a kind");

  [[NSFileManager defaultManager] removeItemAtPath: root error: NULL];
  [pool release];
  return 0;
}
