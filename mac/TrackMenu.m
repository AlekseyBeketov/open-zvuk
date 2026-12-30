#import "Pulse.h"

static void RunAction(NSDictionary *context, NSString *action, NSInteger index) {
    WKWebView *view = context[@"view"];
    if ((view != app.audio && view != app.catalogue) || app.challengeView || app.web) return;
    if ([action isEqual:@"flow"]) app.playbackContext = nil;
    if ([action isEqual:@"flow"] && view != app.audio) {
        [app.audio pauseAllMediaPlaybackWithCompletionHandler:nil];
        [app.audio removeFromSuperview];
        app.audio = view;
        app.selected = nil;
        app.playback = nil;
    }
    [view callAsyncJavaScript:@"return await globalThis.pulseTrackAction?.(token,action,index)"
        arguments:@{@"token":context[@"token"], @"action":action, @"index":@(index)}
        inFrame:nil inContentWorld:app.world completionHandler:^(id ok, NSError *error) {
            if ([action isEqual:@"close"]) return;
            if (error || ![ok isEqual:@YES]) {
                PulseLog(CommandUnavailable, 21);
                [app notify:@"Действие недоступно. Открой меню записи заново."];
            } else if ([action isEqual:@"playlist"]) [app notify:@"Запрос на добавление отправлен в Звук"];
        }];
}

static NSMenuItem *Add(NSMenu *menu, NSString *title, NSString *icon, NSDictionary *context, NSString *action) {
    NSMenuItem *item = [menu addItemWithTitle:title action:@selector(chooseTrackAction:) keyEquivalent:@""];
    item.target = app;
    item.identifier = action;
    item.representedObject = context;
    if (icon) item.image = Symbol(icon, 14);
    return item;
}

@implementation Pulse (TrackMenu)
- (void)chooseTrackAction:(NSMenuItem *)item {
    NSDictionary *context = item.representedObject;
    NSString *action = item.identifier;
    if ([@[@"flow",@"album",@"dislike",@"playlist"] containsObject:action]) {
        RunAction(context,action,item.tag);
        return;
    }
    RunAction(context,@"close",0);
    NSString *path = context[@"path"];
    if ([action isEqual:@"report"]) {
        NSAlert *notice = [NSAlert new];
        notice.messageText = @"Сообщить о записи в Звук";
        notice.informativeText = @"Откроется официальный центр помощи Звука. Отправить обращение можно там самостоятельно.";
        [notice addButtonWithTitle:@"Открыть помощь"];
        [notice addButtonWithTitle:@"Отмена"];
        [notice beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse result) {
            if (result == NSAlertFirstButtonReturn) [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:@"https://help.zvuk.com/"]];
        }];
    } else if ([action isEqual:@"open"]) {
        NSUInteger index = [[self.entries valueForKey:@"path"] indexOfObject:path];
        if (index != NSNotFound) [self emit:@"open" index:index];
    } else if (path.length) {
        NSURL *url = [NSURL URLWithString:[@"https://zvuk.com" stringByAppendingString:path]];
        if ([action isEqual:@"share"]) {
            NSSharingServicePicker *picker = [[NSSharingServicePicker alloc] initWithItems:@[url]];
            [picker showRelativeToRect:self.player.bounds ofView:self.player preferredEdge:NSRectEdgeMinY];
        } else if ([action isEqual:@"copy"]) {
            [NSPasteboard.generalPasteboard clearContents];
            [NSPasteboard.generalPasteboard setString:url.absoluteString forType:NSPasteboardTypeString];
            [self notify:@"Ссылка Звука скопирована"];
        }
    }
}

- (NSMenu *)trackMenu:(NSDictionary *)info context:(NSDictionary *)context {
    NSMenu *menu = [NSMenu new];
    menu.autoenablesItems = NO;
    NSArray *lists = [info[@"lists"] isKindOfClass:NSArray.class] ? info[@"lists"] : @[];
    NSMenuItem *add = Add(menu,@"Добавить в плейлист",@"music.note.list",context,@"lists");
    add.submenu = [NSMenu new];
    add.submenu.autoenablesItems = NO;
    for (NSUInteger i=0; i<lists.count; i++) {
        id title = lists[i];
        if (![title isKindOfClass:NSString.class] || ![title length] || [title length] > 180) continue;
        Add(add.submenu,title,nil,context,@"playlist").tag = i;
    }
    if (!add.submenu.numberOfItems)
        Add(add.submenu,@"Нет доступных плейлистов",nil,context,@"none").enabled = NO;
    Add(menu,@"Поток по треку",@"waveform",context,@"flow").enabled = [info[@"flow"] isEqual:@YES];
    Add(menu,@"Перейти к альбому",@"opticaldisc",context,@"album").enabled = [info[@"album"] isEqual:@YES];
    if (![context[@"player"] boolValue]) Add(menu,@"Открыть трек",@"music.note",context,@"open");
    NSMenuItem *share = Add(menu,@"Поделиться",@"square.and.arrow.up",context,@"links");
    share.enabled = [context[@"path"] length] > 0;
    share.submenu = [NSMenu new];
    Add(share.submenu,@"Скопировать ссылку Звука",@"link",context,@"copy");
    Add(share.submenu,@"Поделиться через macOS…",@"square.and.arrow.up",context,@"share");
    [menu addItem:NSMenuItem.separatorItem];
    Add(menu,@"Не нравится",@"hand.thumbsdown",context,@"dislike").enabled = [info[@"dislike"] isEqual:@YES];
    Add(menu,@"Пожаловаться…",@"flag",context,@"report");
    return menu;
}

- (void)showTrackMenu:(ActionButton *)anchor hover:(BOOL)hover {
    BOOL player = [anchor.command isEqual:@"playerMenu"];
    WKWebView *view = player ? self.audio : self.catalogue;
    if (!view || self.web || self.challengeView || self.menuActive || !anchor.enabled || !anchor.window) return;
    if (!player && (NSUInteger)anchor.tag >= self.entries.count) return;
    NSString *path = player ? self.playback[@"path"] : self.entries[anchor.tag][@"path"];
    if (!path) return;
    NSUInteger request = ++self.menuRequest;
    NSDictionary *context = @{@"path":path, @"token":@(request), @"view":view, @"player":@(player)};
    [view callAsyncJavaScript:@"return await globalThis.pulseTrackMenu?.(path,player,token)"
        arguments:@{@"path":path,@"player":@(player),@"token":@(request)} inFrame:nil inContentWorld:self.world
        completionHandler:^(id data, NSError *error) {
            if (request != self.menuRequest) return;
            NSPoint point = [anchor convertPoint:anchor.window.mouseLocationOutsideOfEventStream fromView:nil];
            if (!anchor.window || (hover && !NSPointInRect(point, anchor.visibleRect)) ||
                (player && ![self.playback[@"path"] isEqual:path]) || self.web) {
                RunAction(context,@"close",0);
                return;
            }
            NSDictionary *details = !error && [data isKindOfClass:NSDictionary.class] ? data : @{};
            NSMenu *menu = [self trackMenu:details context:context];
            self.menuActive = YES;
            NSPoint origin = NSMakePoint(NSMidX(anchor.bounds),NSMidY(anchor.bounds));
            if (![menu popUpMenuPositioningItem:nil atLocation:origin inView:anchor])
                RunAction(context,@"close",0);
            self.menuActive = NO;
            [anchor clearHover];
        }];
}
@end
