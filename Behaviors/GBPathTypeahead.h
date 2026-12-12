/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#import <AppKit/AppKit.h>

/* Grey typeahead for a path typed into a text field, the way Go to Folder
 * of the file manager offers it: the rest of the first matching name shows
 * in grey after the insertion point, Tab or Right Arrow takes it, and
 * anything else typed puts it away first, so the field's own text (what
 * Return and the panel's buttons use) is always only what was typed.
 *
 * The grey text lives in the field editor's text storage only while the
 * field is edited.  The window the field is in passes its events to
 * -handleEvent: before handling them, and the field's delegate calls
 * -textDidChange after each change. */
@interface GBPathTypeahead : NSObject

- (instancetype)initWithControl:(NSControl *)control;

/* The folder relative paths are completed in. */
@property (nonatomic, copy) NSString *baseDirectory;
/* NO completes only text that is a path ("/" in it, or starting with "~"). */
@property (nonatomic) BOOL completesNames;

/* Tab or Right Arrow with a suggestion shown takes it (YES: the event is
 * used).  Any other key or a mouse press puts the suggestion away first
 * and answers NO. */
- (BOOL)handleEvent:(NSEvent *)event;
/* After the text changed: a new suggestion for it, once the change is done. */
- (void)textDidChange;
/* Takes the suggestion away, leaving what was typed. */
- (void)dropSuggestion;
/* Forgets a suggestion after the text was replaced from outside. */
- (void)reset;
/* The suggestion shown, nil for none. */
- (NSString *)suggestion;

@end
