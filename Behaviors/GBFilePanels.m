/* GBFilePanels.m - open and save panels with a sidebar, folder popup,
 * history and column/list views
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSTheme.h>
#import <objc/runtime.h>

#import "GBFileDialogChrome.h"
#import "GBFileDialogDefaults.h"
#import "GBSheet.h"

/* The stock panels keep what matters: OK validation, delegate calls, the
 * overwrite and extension alerts, the browser as the model of the current
 * path.  These subclasses only put GBFileDialogChrome around that browser.
 * What the panel looks like is the theme's business (the controls are plain
 * AppKit ones); where things go and how they behave is decided here.
 *
 * TODO: Upstream to GNUstep - NSSavePanel should expose the private hooks
 * used below (-_initWithoutGModel, -_selectTextInColumn:,
 * -_setupForDirectory:file:, -_reloadBrowser) so a theme can supply a
 * different file panel layout without subclassing around them. */
@interface NSSavePanel (GBPrivate)
- (id)_initWithoutGModel;
- (void)_selectTextInColumn:(int)column;
- (void)_setupForDirectory:(NSString *)path file:(NSString *)filename;
- (void)_reloadBrowser;
- (void)_updateDefaultDirectory;
- (void)_resetDefaults;
- (void)controlTextDidChange:(NSNotification *)note;
@end


/* NSFormCell fills -textBackgroundColor over -drawingRectForBounds: after
 * the theme drew the bezel, and the field editor takes that rect too.  The
 * rect it computes leaves the text at the top of a block that reaches over
 * the bezel; this cell returns the text field cell's rect, cut down to one
 * centered line, so the fill and the editor stay inside the bezel.
 *
 * TODO: Upstream to GNUstep - NSFormCell should not paint over the bezel
 * the theme drew. */
@interface GBNameFormCell : NSFormCell
@end

@implementation GBNameFormCell

- (NSRect)drawingRectForBounds:(NSRect)bounds
{
  typedef NSRect (*RectFn)(id, SEL, NSRect);
  RectFn rect = (RectFn)class_getMethodImplementation([NSTextFieldCell class], _cmd);
  NSRect r = rect(self, _cmd, bounds);
  /* The form cell draws its bezel 3 pt in from the left (where a title would
   * end) and then fills this rect, so the fill starts past that bezel line and
   * stops short of the right one; it also gives the text some air. */
  r.origin.x += 5;
  r.size.width -= 7;
  /* The form cell leaves the text at the top of the rect; the field editor
   * takes this rect too, so shrinking it to one line centers both. */
  NSFont *font = [self font];
  CGFloat line = ceil([font ascender] - [font descender]);
  if (line > 0 && line < NSHeight(r))
    {
      r.origin.y += floor((NSHeight(r) - line) / 2);
      r.size.height = line;
    }
  return r;
}

@end

/* NSForm creates its cells from its class method, not from -setCellClass:. */
@interface GBNameForm : NSForm
@end

@implementation GBNameForm

+ (Class)cellClass
{
  return [GBNameFormCell class];
}

@end

/* TODO: Upstream to GNUstep - -[NSSavePanel setPrompt:] should name the button
 * that accepts the panel; it renames the label of the name field, which has
 * -setNameFieldLabel: for that. */
@interface NSSavePanel (GBFileDialogHost) <GBFileDialogHost>
- (GBFileDialogChrome *)gbMakeChrome;
- (NSString *)gbPrompt;
- (void)gbSetPrompt:(NSString *)prompt orDefault:(NSString *)title chrome:(GBFileDialogChrome *)chrome;
- (void)gbShowFolderWithName:(NSString *)name;
- (void)gbCloseAsCancel:(id)sender;
@end

@implementation NSSavePanel (GBFileDialogHost)

- (NSString *)gbCurrentDirectory
{
  NSString *path = [_browser path];
  BOOL dir = NO;
  /* A selected leaf is a file to the panel even when it is a directory on
   * the disk, as an application bundle is: the panel stays in the folder
   * around it. */
  BOOL leaf = [_browser selectedColumn] == [_browser lastColumn] && [[_browser selectedCell] isLeaf];
  if (leaf || ![[NSFileManager defaultManager] fileExistsAtPath: path isDirectory: &dir] || !dir)
    {
      path = [path stringByDeletingLastPathComponent];
    }
  return path;
}

- (void)gbNavigateToDirectory:(NSString *)path
{
  [self setDirectory: path];
  [self _selectTextInColumn: [_browser lastColumn]];
}

- (void)gbSelectFileAtPath:(NSString *)path
{
  [self _setupForDirectory: [path stringByDeletingLastPathComponent]
                      file: [path lastPathComponent]];
}

- (void)gbAccept
{
  [_okButton performClick: nil];
}

/* Swaps the stock name form for one whose cell draws like a text field. */
- (void)gbReplaceNameForm
{
  __unsafe_unretained NSForm *old = _form;
  NSString *title = [[old cellAtIndex: 0] title];
  NSForm *form = [[GBNameForm alloc] initWithFrame: [old frame]];
  [form addEntry: title];
  [[form cellAtIndex: 0] setTitleWidth: 0];
  [form setInterlineSpacing: 0];
  [form setAutosizesCells: YES];
  [form setDrawsBackground: NO];
  [form setTag: NSFileHandlingPanelForm];
  [form setAutoresizingMask: [old autoresizingMask]];
  [form setDelegate: self];
  [form setNextKeyView: [old nextKeyView]];
  [_browser setNextKeyView: form];
  [[old superview] replaceSubview: old with: form];
  /* The panel does not retain its form (the superview owns it); a plain
   * assignment would release the old form a second time. */
  object_setIvar(self, class_getInstanceVariable([NSSavePanel class], "_form"), form);
  [self setInitialFirstResponder: form];
}

- (GBFileDialogChrome *)gbMakeChrome
{
  /* libs-gui makes the panel without a close button, yet the window manager
   * still offers to close it; a closable panel gets WM_DELETE_WINDOW and the
   * title bar button, and -gbCloseAsCancel: gives both a meaning. */
  [self gb_sheetSetStyleMask: [self styleMask] | NSClosableWindowMask];
  [self gbReplaceNameForm];
  return [[GBFileDialogChrome alloc] initWithPanel: self
                                               host: self
                                            topView: _topView
                                         bottomView: _bottomView
                                            browser: _browser
                                               form: _form
                                           okButton: _okButton];
}

- (NSString *)gbPrompt
{
  return [_okButton title];
}

- (void)gbSetPrompt:(NSString *)prompt orDefault:(NSString *)title chrome:(GBFileDialogChrome *)chrome
{
  [_okButton setTitle: [prompt length] > 0 ? prompt : title];
  [chrome okButtonTitleDidChange];
}

/* libs-gui sets the panel up only in the calls that take a folder; shown
 * with a block, the panel had no folder at all until the user picked one.
 *
 * TODO: Upstream to GNUstep - -beginSheetModalForWindow:completionHandler:
 * and -beginWithCompletionHandler: should set the panel up for its
 * -directory like -runModal does. */
- (void)gbShowFolderWithName:(NSString *)name
{
  NSString *folder = [self directory];

  [self _setupForDirectory: [folder length] > 0 ? folder : nil file: name];
  [_okButton setEnabled: [name length] > 0];
}

/* Closing the panel from its title bar or the window manager must end the
 * modal session or sheet like Cancel does; a plain close would leave the
 * caller's modal loop running behind a panel that is gone. */
- (void)gbCloseAsCancel:(id)sender
{
  /* Same rule as any window with a sheet on it: the sheet answers first. */
  if (GBSheetActiveSheetOf(self) != nil)
    {
      NSBeep();
      return;
    }
  [self cancel: sender];
}

@end

@interface GBSavePanel : NSSavePanel
@end

@implementation GBSavePanel
{
  GBFileDialogChrome *_chrome;
}

- (id)_initWithoutGModel
{
  if ((self = [super _initWithoutGModel]))
    {
      _chrome = [self gbMakeChrome];
      [self setPrompt: nil];
    }
  return self;
}

/* libs-gui titles the button OK; the button says what it does. */
- (void)setPrompt:(NSString *)prompt
{
  [self gbSetPrompt: prompt orDefault: NSLocalizedString(@"Save", @"") chrome: _chrome];
}

- (NSString *)prompt
{
  return [self gbPrompt];
}

/* libs-gui's defaults set the label of the name field as the prompt. */
- (void)_resetDefaults
{
  [super _resetDefaults];
  [self setNameFieldLabel: NSLocalizedString(@"Name:", @"")];
  [self setPrompt: nil];
}

/* The name the panel offers when it comes up.  The name without its extension
 * is selected once the panel's session runs: bringing the panel up makes the
 * form first responder, which selects the whole field. */
- (NSString *)gbOfferName:(NSString *)filename
{
  [self performSelector: @selector(gbSelectOfferedName)
             withObject: nil
             afterDelay: 0
                inModes: @[NSDefaultRunLoopMode, NSModalPanelRunLoopMode]];
  return GBDefaultSaveName(filename, [self requiredFileType]);
}

/* The two block-based calls take the folder and the name the panel holds
 * instead of ones passed in. */
- (void)gbOfferNameInField
{
  [self gbShowFolderWithName: [self gbOfferName: [self nameFieldStringValue]]];
}

- (void)gbSelectOfferedName
{
  [_form selectTextAtIndex: 0];
  id editor = [self firstResponder];
  if ([editor isKindOfClass: [NSTextView class]])
    {
      [editor setSelectedRange: GBSaveNameSelection([self nameFieldStringValue])];
    }
}

- (NSInteger)runModalForDirectory:(NSString *)path file:(NSString *)filename
{
  return [super runModalForDirectory: path file: [self gbOfferName: filename]];
}

- (NSInteger)runModalForDirectory:(NSString *)path
                             file:(NSString *)filename
                 relativeToWindow:(NSWindow *)window
{
  return [super runModalForDirectory: path file: [self gbOfferName: filename]
                    relativeToWindow: window];
}

- (void)beginSheetForDirectory:(NSString *)path
                          file:(NSString *)filename
                modalForWindow:(NSWindow *)docWindow
                 modalDelegate:(id)delegate
                didEndSelector:(SEL)didEndSelector
                   contextInfo:(void *)contextInfo
{
  [super beginSheetForDirectory: path
                           file: [self gbOfferName: filename]
                 modalForWindow: docWindow
                  modalDelegate: delegate
                 didEndSelector: didEndSelector
                    contextInfo: contextInfo];
}

- (void)beginSheetModalForWindow:(NSWindow *)window
               completionHandler:(GSSavePanelCompletionHandler)handler
{
  [self gbOfferNameInField];
  [super beginSheetModalForWindow: window completionHandler: handler];
}

- (void)beginWithCompletionHandler:(GSSavePanelCompletionHandler)handler
{
  [self gbOfferNameInField];
  [super beginWithCompletionHandler: handler];
}

- (void)_selectTextInColumn:(int)column
{
  [super _selectTextInColumn: column];
  [_chrome directoryDidChange];
}

- (void)_setupForDirectory:(NSString *)path file:(NSString *)filename
{
  [super _setupForDirectory: path file: filename];
  /* The panel is shared: a Go to row left open belongs to its last run. */
  [_chrome closeGoToFolderRow];
  [_chrome directoryDidChange];
  [_chrome settingsDidChange];
  [_chrome nameWasSet];
}

- (void)setNameFieldStringValue:(NSString *)value
{
  [super setNameFieldStringValue: value];
  [_chrome nameWasSet];
}

/* Save with a path or a folder typed as the name goes there first. */
- (void)ok:(id)sender
{
  if ([_chrome acceptTypedName])
    {
      return;
    }
  [super ok: sender];
}

/* The stock panel shows every absolute path while it is typed, a folder
 * per keystroke; a path now waits for Return. */
- (void)controlTextDidChange:(NSNotification *)note
{
  NSString *text = [[[note userInfo] objectForKey: @"NSFieldEditor"] string];
  [_chrome nameTextDidChange: text];
  if ([text rangeOfString: @"/"].location != NSNotFound || [text hasPrefix: @"~"])
    {
      [_okButton setEnabled: YES];
      return;
    }
  [super controlTextDidChange: note];
}

- (void)_reloadBrowser
{
  [super _reloadBrowser];
  [_chrome settingsDidChange];
}

- (void)setNameFieldLabel:(NSString *)label
{
  [super setNameFieldLabel: label];
  [_chrome nameFieldLabelDidChange];
}

- (BOOL)performKeyEquivalent:(NSEvent *)event
{
  return [_chrome performKeyEquivalent: event] || [super performKeyEquivalent: event];
}

/* The panel is shared: a Go to row left open belongs to this run only. */
- (void)orderOut:(id)sender
{
  [_chrome closeGoToFolderRow];
  [super orderOut: sender];
}

- (void)sendEvent:(NSEvent *)event
{
  if ([_chrome handleEvent: event])
    {
      return;
    }
  [super sendEvent: event];
}

- (void)setAccessoryView:(NSView *)view
{
  [super setAccessoryView: view];
  [_chrome accessoryViewDidChange];
}

- (void)setDirectory:(NSString *)path
{
  [super setDirectory: path];
  [_chrome directoryDidChange];
}

- (void)performClose:(id)sender
{
  [self gbCloseAsCancel: sender];
}

@end

@interface GBOpenPanel : NSOpenPanel
@end

@implementation GBOpenPanel
{
  GBFileDialogChrome *_chrome;
  /* The folder the last run answered, which the next run shows selected
   * in the folder around it. */
  NSString *_chosenFolder;
}

- (id)_initWithoutGModel
{
  if ((self = [super _initWithoutGModel]))
    {
      _chrome = [self gbMakeChrome];
      [self setPrompt: nil];
    }
  return self;
}

/* libs-gui titles the button OK; the button says what it does. */
- (void)setPrompt:(NSString *)prompt
{
  [self gbSetPrompt: prompt orDefault: NSLocalizedString(@"Open", @"") chrome: _chrome];
}

- (NSString *)prompt
{
  return [self gbPrompt];
}

/* libs-gui's defaults set the label of the name field as the prompt. */
- (void)_resetDefaults
{
  [super _resetDefaults];
  [self setPrompt: nil];
}

- (void)beginSheetModalForWindow:(NSWindow *)window
               completionHandler:(GSSavePanelCompletionHandler)handler
{
  [self gbShowFolderWithName: @""];
  [super beginSheetModalForWindow: window completionHandler: handler];
}

- (void)beginWithCompletionHandler:(GSSavePanelCompletionHandler)handler
{
  [self gbShowFolderWithName: @""];
  [super beginWithCompletionHandler: handler];
}

/* The stock panel knows only what its browser has selected, and a folder
 * selected in the list is not selected there: Open would answer the folder
 * shown.  The browser is taken into the folder first, which is how the
 * stock panel has a folder chosen; a panel that only chooses files stays
 * there, as a double click would have taken it. */
- (void)ok:(id)sender
{
  NSString *folder = [_chrome selectedFolder];
  if (folder != nil)
    {
      [_chrome enterFolder: folder];
      if (![self canChooseDirectories])
        {
          return;
        }
      /* With no name the stock panel answers the folder its browser shows,
       * not a file picked there before. */
      [[_form cellAtIndex: 0] setStringValue: @""];
    }
  [super ok: sender];
}

- (void)_selectTextInColumn:(int)column
{
  [super _selectTextInColumn: column];
  [_chrome directoryDidChange];
}

/* The stock panel remembers the folder of its answer as the one to open
 * next; when a folder is the answer, that is inside it, where the user
 * never was.  The folder around it is remembered instead. */
- (void)_updateDefaultDirectory
{
  if ([self canChooseDirectories] && [_browser selectedColumn] != [_browser lastColumn])
    {
      _chosenFolder = [_directory copy];
      [[NSUserDefaults standardUserDefaults]
        setObject: [_chosenFolder stringByDeletingLastPathComponent]
           forKey: @"NSDefaultOpenDirectory"];
      return;
    }
  _chosenFolder = nil;
  [super _updateDefaultDirectory];
}

- (void)_setupForDirectory:(NSString *)path file:(NSString *)filename
{
  NSString *select = nil;
  if (_chosenFolder != nil && [filename length] == 0)
    {
      /* A run that names no folder, or the one around the last answer,
       * opens there with the answer selected.  This panel object keeps the
       * answer as its folder, a new one from +openPanel the folder around. */
      NSString *around = [_chosenFolder stringByDeletingLastPathComponent];
      if (path == nil || [[path stringByStandardizingPath] isEqual: around])
        {
          path = around;
          select = [_chosenFolder lastPathComponent];
        }
    }
  _chosenFolder = nil;
  [super _setupForDirectory: path file: filename];
  /* The panel is shared: a Go to row left open belongs to its last run. */
  [_chrome closeGoToFolderRow];
  [_chrome directoryDidChange];
  [_chrome settingsDidChange];
  if (select != nil)
    {
      [_chrome selectEntryNamed: select];
    }
}

- (void)_reloadBrowser
{
  [super _reloadBrowser];
  [_chrome settingsDidChange];
}

- (void)setNameFieldLabel:(NSString *)label
{
  [super setNameFieldLabel: label];
  [_chrome nameFieldLabelDidChange];
}

- (BOOL)performKeyEquivalent:(NSEvent *)event
{
  return [_chrome performKeyEquivalent: event] || [super performKeyEquivalent: event];
}

/* The panel is shared: a Go to row left open belongs to this run only. */
- (void)orderOut:(id)sender
{
  [_chrome closeGoToFolderRow];
  [super orderOut: sender];
}

- (void)sendEvent:(NSEvent *)event
{
  if ([_chrome handleEvent: event])
    {
      return;
    }
  [super sendEvent: event];
}

- (void)setAccessoryView:(NSView *)view
{
  [super setAccessoryView: view];
  [_chrome accessoryViewDidChange];
}

- (void)setDirectory:(NSString *)path
{
  [super setDirectory: path];
  [_chrome directoryDidChange];
}

- (void)performClose:(id)sender
{
  [self gbCloseAsCancel: sender];
}

@end

/* libs-gui asks the active theme which classes make the shared panels.  The
 * layout is not a look, so the GSTheme base implementations are swizzled
 * here and hold under every theme that does not override them without
 * calling super. */
@implementation GSTheme (GBFilePanels)

- (Class)gb_openPanelClass
{
  return [GBOpenPanel class];
}

- (Class)gb_savePanelClass
{
  return [GBSavePanel class];
}

+ (void)load
{
  Class c = objc_getClass("GSTheme");
  Method m = class_getInstanceMethod(c, @selector(openPanelClass));
  Method g = class_getInstanceMethod(c, @selector(gb_openPanelClass));
  method_exchangeImplementations(m, g);
  m = class_getInstanceMethod(c, @selector(savePanelClass));
  g = class_getInstanceMethod(c, @selector(gb_savePanelClass));
  method_exchangeImplementations(m, g);
}

@end
