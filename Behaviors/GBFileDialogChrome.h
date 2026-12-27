/* GBFileDialogChrome.h - sidebar, folder popup, history, column/list views
 * around the stock open/save panel
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

#import <AppKit/AppKit.h>

/* What the chrome needs from the panel that owns it.  The panel keeps the
 * stock logic (OK validation, delegate calls, overwrite alerts); the chrome
 * only adds the navigation around it and talks back through these methods. */
@protocol GBFileDialogHost <NSObject>
/* The folder the column browser currently shows. */
- (NSString *)gbCurrentDirectory;
- (void)gbNavigateToDirectory:(NSString *)path;
/* Makes the file the panel's selection (fills the name field, enables OK). */
- (void)gbSelectFileAtPath:(NSString *)path;
- (void)gbAccept;
@end

@interface GBFileDialogChrome : NSObject <NSTableViewDataSource, NSTableViewDelegate, NSTextFieldDelegate>

- (instancetype)initWithPanel:(NSSavePanel *)panel
                         host:(id<GBFileDialogHost>)host
                      topView:(NSView *)topView
                   bottomView:(NSView *)bottomView
                      browser:(NSView *)browser
                         form:(NSView *)form
                     okButton:(NSButton *)okButton;

/* The panel calls this whenever the browser's folder or selection changed. */
- (void)directoryDidChange;
/* The panel's hidden-files flag or allowed types changed. */
- (void)settingsDidChange;
/* The panel's name field label was set (the stock form holds the title). */
- (void)nameFieldLabelDidChange;
/* The title of the button that accepts the panel was set. */
- (void)okButtonTitleDidChange;
/* The panel's accessory view was set or removed. */
- (void)accessoryViewDidChange;
/* Command-key shortcuts; YES when one was handled. */
- (BOOL)performKeyEquivalent:(NSEvent *)event;
/* Keys the panel's own buttons must not get first (Return and Escape while
 * the Go to row is shown); YES when the key was handled. */
- (BOOL)handleKeyDown:(NSEvent *)event;
/* Every event of the panel, before the panel handles it: clicks put the
 * grey typeahead away, keys go to -handleKeyDown:.  YES: used up. */
- (BOOL)handleEvent:(NSEvent *)event;
/* Puts the toolbar back if the Go to row is shown; the panel calls it
 * when it is set up for another run. */
- (void)closeGoToFolderRow;
/* YES while a panel that is a sheet asks for a path in its toolbar row. */
- (BOOL)isShowingGoToFolderRow;

/* The save panel's name field: a name set by the panel rather than typed,
 * the text after each change, and Save pressed.  -acceptTypedName answers
 * YES when it has dealt with the text (went to the folder typed, or beeped
 * at a folder that does not exist); NO leaves the save to the panel, with
 * the folder of a path typed already shown and only the name left in the
 * field. */
- (void)nameWasSet;
- (void)nameTextDidChange:(NSString *)text;
- (BOOL)acceptTypedName;
/* The folder selected in the list of files, which Open chooses (when
 * folders may be chosen) or goes into; nil while the list is not shown or
 * no folder is selected in it. */
- (NSString *)selectedFolder;
/* Selects the file or folder of that name in the list and scrolls to it. */
- (void)selectEntryNamed:(NSString *)name;
/* Shows the folder, as a double click on it does. */
- (void)enterFolder:(NSString *)path;
/* Re-reads the mounted volumes shown under Devices. */
- (void)reloadSidebar;
@end
