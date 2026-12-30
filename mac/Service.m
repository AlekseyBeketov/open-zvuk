#import "Pulse.h"
#import <math.h>

static NSString *const Base = @"https://zvuk.com";
static NSString *String(id value) {
    return [value isKindOfClass:NSString.class] && [value length] <= 1024 ? value : @"";
}
static BOOL ServiceURL(NSURL *url) {
    return [url.scheme isEqual:@"https"] && [url.host isEqual:@"zvuk.com"] && !url.port && !url.user && !url.password;
}
static NSArray *ReadEntries(id values) {
    if (![values isKindOfClass:NSArray.class]) return @[];
    NSMutableArray *out = [NSMutableArray new];
    for (id row in values) {
        if (![row isKindOfClass:NSDictionary.class] || ![row[@"kind"] isKindOfClass:NSNumber.class]) continue;
        NSInteger kind = [row[@"kind"] integerValue];
        NSString *path = String(row[@"path"]), *title = String(row[@"title"]);
        if (kind < 1 || kind > 7 || !title.length) continue;
        if (kind == 6) {
            if (![path hasPrefix:[@"radio:" stringByAppendingString:title]]) continue;
        } else if (kind == 7) {
            if ([path rangeOfString:@"^/(genres|discovery|book-genre)/[a-zA-Z0-9_-]+/?$"
                options:NSRegularExpressionSearch].location == NSNotFound) continue;
        } else if ([path rangeOfString:@"^/(track|release|artist|playlist|abook|podcast)/(synthesis/)?[0-9]+/?(#chapter-[0-9]+)?$"
                              options:NSRegularExpressionSearch].location == NSNotFound) continue;
        [out addObject:@{@"kind":@(kind), @"title":title, @"path":path, @"subtitle":String(row[@"subtitle"]),
                        @"image":String(row[@"image"]), @"duration":String(row[@"duration"]),
                        @"group":String(row[@"group"]), @"age":String(row[@"age"]), @"playable":@([row[@"playable"] isEqual:@YES]),
                        @"like":[row[@"like"] isKindOfClass:NSNumber.class] ? @([row[@"like"] integerValue]) : @0}];
    }
    return out;
}

static NSArray *Updated(NSArray *list, NSDictionary *item, BOOL add) {
    NSMutableArray *result = [NSMutableArray new];
    if (add) [result addObject:item];
    for (NSDictionary *entry in list) {
        if (![entry[@"path"] isEqual:item[@"path"]]) [result addObject:entry];
    }
    return result;
}

@implementation Pulse (Service)
- (void)setupService {
    self.world = [WKContentWorld worldWithName:@"Pulse"];
    NSURL *script = [NSBundle.mainBundle URLForResource:@"Service" withExtension:@"js"];
    self.script = [NSString stringWithContentsOfURL:script encoding:NSUTF8StringEncoding error:nil];
    NSURL *flow = [NSBundle.mainBundle URLForResource:@"Flow" withExtension:@"js"];
    NSString *flowCode = [NSString stringWithContentsOfURL:flow encoding:NSUTF8StringEncoding error:nil];
    NSURL *actions = [NSBundle.mainBundle URLForResource:@"TrackMenu" withExtension:@"js"];
    NSString *menuCode = [NSString stringWithContentsOfURL:actions encoding:NSUTF8StringEncoding error:nil];
    self.script = [NSString stringWithFormat:@"%@\n%@\n%@", flowCode,menuCode,self.script];
    NSURL *playback = [NSBundle.mainBundle URLForResource:@"Playback" withExtension:@"js"];
    NSURL *equalizer = [NSBundle.mainBundle URLForResource:@"Equalizer" withExtension:@"js"];
    NSString *eq = [NSString stringWithContentsOfURL:equalizer encoding:NSUTF8StringEncoding error:nil];
    self.playbackScript = [NSString stringWithFormat:@"(() => { %@\n%@\n})();",eq,
        [NSString stringWithContentsOfURL:playback encoding:NSUTF8StringEncoding error:nil]];
    [self loadEqualizer];
    self.pages = [NSCache new];
    self.pages.countLimit = 12;
    NSArray *home = ReadEntries([NSUserDefaults.standardUserDefaults arrayForKey:@"home"]);
    if (home.count) [self.pages setObject:home forKey:@"/"];
    self.history = [NSMutableArray new];
    self.recent = ReadEntries([NSUserDefaults.standardUserDefaults arrayForKey:@"recent"]);
}

- (WKWebView *)makePage {
    WKWebViewConfiguration *config = [WKWebViewConfiguration new];
    // The signed-in catalogue currently redirects the books index to /404.
    // Read the public index only. Individual books open with the usual account.
    if ([self.route[@"page"] integerValue] == 3) {
        if (!self.bookStore) self.bookStore = WKWebsiteDataStore.nonPersistentDataStore;
        config.websiteDataStore = self.bookStore;
    } else config.websiteDataStore = WKWebsiteDataStore.defaultDataStore;
    config.mediaTypesRequiringUserActionForPlayback = WKAudiovisualMediaTypeNone;
    WKUserContentController *bridge = config.userContentController;
    [bridge addScriptMessageHandler:self contentWorld:self.world name:@"pulse"];
    [bridge addUserScript:[[WKUserScript alloc] initWithSource:self.playbackScript
        injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:YES inContentWorld:WKContentWorld.pageWorld]];
    [bridge addUserScript:[[WKUserScript alloc] initWithSource:self.script
        injectionTime:WKUserScriptInjectionTimeAtDocumentEnd forMainFrameOnly:YES inContentWorld:self.world]];
    WKWebView *view = [[WKWebView alloc] initWithFrame:NSMakeRect(0,0,1440,960) configuration:config];
    view.UIDelegate = self;
    view.navigationDelegate = self;
    view.underPageBackgroundColor = Color(0x0b1410);
    return view;
}

- (void)remember:(NSDictionary *)item {
    if (!item) return;
    NSArray *updated = Updated(self.recent, item, YES);
    self.recent = [updated subarrayWithRange:NSMakeRange(0, MIN(80, updated.count))];
    [NSUserDefaults.standardUserDefaults setObject:self.recent forKey:@"recent"];
}

- (void)notify:(NSString *)message {
    [self.toast removeFromSuperview];
    CGFloat width = MIN(530, NSWidth(self.root.bounds) - 48);
    NSTextField *toast = Label(self.root, NSMakeRect((NSWidth(self.root.bounds)-width)/2,NSMinY(self.player.frame)-48,width,35),
        message, 14, @"title");
    toast.alignment = NSTextAlignmentCenter;
    toast.wantsLayer = YES;
    toast.layer.backgroundColor = Color(0x244d37).CGColor;
    toast.layer.cornerRadius = 11;
    toast.layer.masksToBounds = YES;
    self.toast = toast;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3*NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        [toast removeFromSuperview];
        if (self.toast == toast) self.toast = nil;
    });
}

- (void)changeLike:(NSDictionary *)entry inView:(WKWebView *)view {
    if (!self.signedIn) { [self notify:@"Войди в Звук, чтобы менять «Любимое»"]; return; }
    NSString *path = entry[@"path"];
    if (![path hasPrefix:@"/"]) return;
    if (view == self.catalogue && (![entry[@"like"] integerValue] || [self.route[@"page"] integerValue] == 5)) {
        // Cards without an inline control can only be changed on their own page.
        NSUInteger index = [self.entries indexOfObjectIdenticalTo:entry];
        if (index == NSNotFound) return;
        self.likedDetail = entry;
        [self emit:@"open" index:index];
        return;
    }
    [self send:@"like" to:view key:path value:[entry[@"like"] integerValue] == 2 ? 1 : 2];
}

- (void)serviceError:(NSString *)message {
    self.errorText = message;
    self.loading = NO;
    self.requestedItem = nil;
    self.waitingForPlayer = NO;
    [self updateTransport];
    [self emit:@"draw" index:0];
}

- (void)openRoute:(NSDictionary *)route push:(BOOL)push {
    [self openRoute:route push:push reload:NO];
}

- (void)openRoute:(NSDictionary *)route push:(BOOL)push reload:(BOOL)reload {
    NSUInteger page = [route[@"page"] unsignedIntegerValue];
    BOOL local = page == 5 || page == 16;
    if (!local && self.challengeView) {
        [self showWeb:self.challengeView];
        return;
    }
    if (!reload && !self.errorText && [self.route isEqual:route]) {
        [self site:@"close"];
        self.scrollTop = YES;
        return;
    }
    if (push && self.route && ![self.route isEqual:route]) {
        [self.history addObject:self.route];
        if (self.history.count > 80) [self.history removeObjectAtIndex:0];
    }
    [self site:@"close"];
    self.route = route;
    self.detailLike = 0;
    if (![self.likedDetail[@"path"] isEqual:route[@"path"]]) self.likedDetail = nil;
    [self closeFlow];
    self.flowSettings = nil;
    self.requestedItem = nil;
    self.errorText = nil;
    self.scrollTop = YES;
    self.loading = NO;
    self.generation++;
    self.pendingSection = [route[@"section"] unsignedIntegerValue];
    self.more = NO;
    self.shelfOffsets = [NSMutableDictionary new];
    self.paging = NO;
    self.backButton.enabled = self.history.count > 0;
    self.search.stringValue = route[@"query"] ?: @"";
    if (local) {
        self.entries = page == 5 ? self.recent : @[];
        return;
    }
    NSString *path = route[@"path"];
    if (!reload && self.catalogueItems && ([self.catalogueRoute isEqual:route] ||
        ([path isEqual:@"/"] && [self.catalogueRoute[@"path"] isEqual:path]))) {
        self.catalogueRoute = route;
        PulseLog(PageReused, page);
        self.entries = self.catalogueItems;
        self.pendingSection = 0;
        [self send:@"snapshot" to:self.catalogue key:nil value:0];
        return;
    }
    self.entries = self.pendingSection ? @[] : [self.pages objectForKey:path] ?: @[];
    self.loading = YES;
    self.notificationTab = 0;
    self.catalogueRoute = route;
    self.catalogueItems = nil;
    BOOL persistent = page != 3;
    BOOL reuse = self.catalogue && self.catalogue != self.audio &&
        self.catalogue.configuration.websiteDataStore.persistent == persistent;
    if (!reuse) {
        if (self.catalogue != self.audio) {
            [self.catalogue stopLoading];
            [self.catalogue removeFromSuperview];
        }
        self.catalogue = [self makePage];
        // Detached pages can stall before playback. Keep the player mounted.
        [self.stage addSubview:self.catalogue];
    }
    NSURL *url = [NSURL URLWithString:[Base stringByAppendingString:path]];
    WKBackForwardListItem *cached = nil;
    if (reuse && !reload && !self.pendingSection && page != 7 && page != 8 && page != 12 &&
        ![self.catalogue.URL isEqual:url]) {
        for (WKBackForwardListItem *entry in self.catalogue.backForwardList.backList.reverseObjectEnumerator) {
            if ([entry.URL isEqual:url]) { cached = entry; break; }
        }
    }
    PulseLog(cached ? HistoryRestored : PageLoaded, page);
    if (cached) [self.catalogue goToBackForwardListItem:cached];
    else [self.catalogue loadRequest:[NSURLRequest requestWithURL:url]];
    NSUInteger generation = self.generation;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 12 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (generation == self.generation && self.loading) {
            self.loading = NO;
            self.requestedItem = nil;
            PulseLog(LoadTimedOut, page);
            self.errorText = @"Звук долго отвечает";
            [self emit:@"draw" index:0];
        }
    });
}

- (void)refresh {
    if (self.challengeView) [self showWeb:self.challengeView];
    else if (self.web) [self.presented reload];
    else {
        [self openRoute:self.route push:NO reload:YES];
        [self emit:@"draw" index:0];
    }
}

- (void)showWeb:(WKWebView *)view {
    if (!view) return;
    [self closeFlow];
    if (self.mini.visible) [self toggleMini];
    if (self.presented != view) {
        self.presented.autoresizingMask = NSViewNotSizable;
        self.presented.frame = NSMakeRect(0,0,1440,960);
    }
    self.presented = view;
    self.web = YES;
    self.scroll.hidden = YES;
    [self layout];
    self.backButton.enabled = YES;
    view.frame = self.stage.bounds;
    view.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [self.stage addSubview:view positioned:NSWindowAbove relativeTo:nil];
    [self emit:@"showSite" index:0];
}

- (void)send:(NSString *)command to:(WKWebView *)view key:(NSString *)key value:(double)value {
    if (self.challengeView == view && view) { [self showWeb:view]; return; }
    if (!view || !ServiceURL(view.URL)) { [self serviceError:@"Дождись загрузки Звука"]; return; }
    [view callAsyncJavaScript:@"return (await globalThis.pulseCommand?.(cmd,key,value)) === true"
        arguments:@{@"cmd":command,@"key":key ?: @"",@"value":@(value)}
        inFrame:nil inContentWorld:self.world completionHandler:^(id result, NSError *error) {
            if (view != self.catalogue && view != self.audio) return;
            if (error || ![result isEqual:@YES]) {
                PulseLog(CommandUnavailable, error.code);
                if (([command hasPrefix:@"flow"] || [command isEqual:@"settings"]) && view == self.catalogue) {
                    self.pendingFlow = NO;
                    self.flowError = @"Звук не принял настройку. Попробуй ещё раз.";
                    [self.flowEdits removeAllObjects];
                    if (self.flowPanel) [self renderFlow];
                    else [self notify:self.flowError];
                    self.waitingForPlayer = NO;
                    [self updateTransport];
                    return;
                }
                if ([command isEqual:@"later"]) { self.paging = NO; self.more = NO; return; }
                if ([@[@"shuffle",@"repeat",@"playerLike"] containsObject:command]) {
                    [self notify:@"Действие недоступно для текущей записи"];
                    return;
                }
                if ([command isEqual:@"like"]) [self notify:@"Звук пока не позволяет изменить отметку этой записи"];
                else [self serviceError:@"Команда пока недоступна в Звуке"];
            }
        }];
}

- (void)site:(NSString *)mode {
    self.pendingSite = nil;
    if ([mode isEqual:@"close"]) {
        self.web = NO;
        self.scroll.hidden = NO;
        [self layout];
        self.backButton.enabled = self.history.count > 0;
        self.presented.autoresizingMask = NSViewNotSizable;
        self.presented.frame = NSMakeRect(0,0,1440,960);
        self.presented = nil;
        return;
    }
    if (![mode isEqual:@"login"] && ![mode isEqual:@"profile"]) return;
    if (self.challengeView) { [self showWeb:self.challengeView]; return; }
    if (self.signedIn && [mode isEqual:@"login"]) { [self accountMenu]; return; }
    [self showWeb:self.catalogue];
    if (self.loading) self.pendingSite = mode;
    else [self send:mode to:self.catalogue key:nil value:0];
}

- (void)play:(NSString *)command index:(NSUInteger)index {
    if (![command isEqual:@"play"] && ![command isEqual:@"flow"]) {
        if (self.audio) [self send:command to:self.audio key:[command isEqual:@"playerLike"] ? self.playback[@"path"] : nil value:MIN(1.0, index / 10000.0)];
        return;
    }
    NSDictionary *item = nil;
    if ([command isEqual:@"play"]) {
        if (index >= self.entries.count) return;
        item = self.entries[index];
    }
    if (self.loading) {
        self.requestedItem = item ?: @{};
        return;
    }
    [self startItem:item];
}

- (void)startItem:(NSDictionary *)item {
    if (!self.catalogue) return;
    if (self.catalogue == self.audio && self.playback && [item[@"path"] isEqual:self.selected[@"path"]] &&
        (![self.playback[@"title"] length] || [item[@"title"] isEqual:self.playback[@"title"]])) {
        [self send:@"toggle" to:self.audio key:nil value:0];
        return;
    }
    if (self.audio && self.audio != self.catalogue) {
        [self.audio pauseAllMediaPlaybackWithCompletionHandler:nil];
        [self.audio removeFromSuperview];
    }
    self.audio = self.catalogue;
    NSString *context = self.route[@"path"];
    self.playbackContext = item && ([context hasPrefix:@"/playlist/"] || [context hasPrefix:@"/release/"]) ? context : nil;
    self.selected = item ?: @{@"title":@"Мой поток", @"subtitle":@"Звук"};
    self.playback = nil;
    self.waitingForPlayer = YES;
    NSUInteger request = ++self.playRequest;
    [self updateTransport];
    NSString *play = item ? @"play" : (self.flowSettings ? @"flowStart" : @"flow");
    [self send:play to:self.audio key:item[@"path"] value:0];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 9 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (request == self.playRequest && self.waitingForPlayer) {
            self.waitingForPlayer = NO;
            [self updateTransport];
            PulseLog(PlaybackTimedOut, 0);
            [self serviceError:@"Звук не подтвердил запуск плеера"];
        }
    });
}

- (void)userContentController:(WKUserContentController *)controller didReceiveScriptMessage:(WKScriptMessage *)message {
    WKWebView *view = message.webView;
    if (!message.frameInfo.mainFrame || !ServiceURL(message.frameInfo.request.URL) ||
        ![message.body isKindOfClass:NSDictionary.class] || (view != self.catalogue && view != self.audio)) return;
    NSDictionary *data = message.body;
    NSString *type = String(data[@"type"]);
    if ([type isEqual:@"album"] && !self.web && !self.challengeView) {
        NSString *path = String(data[@"path"]);
        if ([path rangeOfString:@"^/release/[0-9]+/?$" options:NSRegularExpressionSearch].location != NSNotFound) {
            self.albumPath = path;
            [self emit:@"album" index:0];
        }
        return;
    }
    if ([type isEqual:@"modes"] && view == self.audio && self.playback) {
        NSMutableDictionary *state = self.playback.mutableCopy;
        state[@"shuffle"] = @([data[@"shuffle"] isEqual:@YES]);
        state[@"repeat"] = @([data[@"repeat"] isEqual:@YES]);
        if ([String(data[@"path"]) isEqual:state[@"path"]])
            state[@"like"] = [data[@"like"] isEqual:@2] ? @2 : [data[@"like"] isEqual:@1] ? @1 : @0;
        self.playback = state;
        [self updateTransport];
        return;
    }
    if ([type isEqual:@"heartPage"] && view == self.catalogue && [self.route isEqual:self.catalogueRoute]) {
        NSString *path = String(data[@"path"]);
        NSUInteger i = [[self.entries valueForKey:@"path"] indexOfObject:path];
        if (i < self.entries.count && ![self.route[@"path"] isEqual:path]) {
            self.likedDetail = self.entries[i];
            [self emit:@"open" index:i];
        }
        return;
    }
    if ([type isEqual:@"likeRejected"]) {
        [self notify:@"Звук не подтвердил изменение «Любимого»"];
        return;
    }
    if ([type isEqual:@"heart"]) {
        NSString *path = String(data[@"path"]);
        NSNumber *like = data[@"like"];
        if (!path.length || (![like isEqual:@1] && ![like isEqual:@2])) return;
        if ([path hasPrefix:@"/track/"] && self.favoritesTotal)
            self.favoritesTotal = like.integerValue == 2 ? self.favoritesTotal + 1 : self.favoritesTotal - 1;
        [self.pages removeAllObjects];
        if ([path isEqual:self.route[@"path"]]) self.detailLike = like.integerValue;
        for (NSString *list in @[@"entries", @"recent"]) {
            if ([list isEqual:@"entries"] && ![self.route isEqual:self.catalogueRoute] && ![self.route[@"page"] isEqual:@5]) continue;
            NSMutableArray *items = [[self valueForKey:list] mutableCopy];
            NSUInteger i = [[items valueForKey:@"path"] indexOfObject:path];
            if (items && i != NSNotFound) {
                NSMutableDictionary *row = [items[i] mutableCopy];
                row[@"like"] = like;
                items[i] = row;
                [self setValue:items forKey:list];
                if ([list isEqual:@"recent"]) [NSUserDefaults.standardUserDefaults setObject:items forKey:@"recent"];
                else if ([self.route isEqual:self.catalogueRoute]) self.catalogueItems = items;
            }
        }
        [self emit:@"draw" index:0];
        return;
    }
    if ([type isEqual:@"flowClosed"] && view == self.catalogue && [self.route[@"page"] integerValue] == 0) {
        if ([self.flowSettings[@"modal"] boolValue]) {
            self.flowSettings = nil;
            [self closeFlow];
            [self emit:@"draw" index:0];
        }
        return;
    }
    if ([type isEqual:@"flowRejected"] && view == self.catalogue && [self.route[@"page"] integerValue] == 0) {
        PulseLog(CommandUnavailable, 16);
        self.pendingFlow = NO;
        self.flowError = @"Звук не подтвердил изменение. Повтори выбор.";
        [self.flowEdits removeAllObjects];
        if (self.flowPanel) [self renderFlow];
        else [self notify:self.flowError];
        return;
    }
    if ([type isEqual:@"flowSettings"]) {
        if (view != self.catalogue || [self.route[@"page"] integerValue] != 0) return;
        for (NSString *key in @[@"x", @"y", @"popularity", @"pad", @"slider", @"modal", @"expand"]) {
            NSNumber *v = data[key];
            if (![v isKindOfClass:NSNumber.class] || !isfinite(v.doubleValue) || v.doubleValue < 0 || v.doubleValue > 1) return;
        }
        if (![data[@"steps"] isKindOfClass:NSNumber.class] || [data[@"steps"] unsignedIntegerValue] > 30) return;
        NSArray *options = data[@"options"];
        if (![options isKindOfClass:NSArray.class] || (!options.count && ![data[@"expand"] boolValue]) || options.count > 48) return;
        for (NSDictionary *option in options) {
            if (![option isKindOfClass:NSDictionary.class] || !String(option[@"name"]).length ||
                [option[@"name"] length] > 45 || ![option[@"language"] isKindOfClass:NSNumber.class] ||
                ![option[@"selected"] isKindOfClass:NSNumber.class]) return;
        }
        self.flowSettings = data;
        self.flowError = nil;
        self.pendingFlow = NO;
        NSArray *edits = self.flowEdits.copy;
        [self.flowEdits removeAllObjects];
        for (NSArray *edit in edits) [self flowAction:edit[0] index:[edit[1] unsignedIntegerValue]];
        [self renderFlow];
        [self emit:@"draw" index:0];
        return;
    }
    if ([type isEqual:@"verification"]) {
        PulseLog(VerificationRequired, 0);
        self.challengeView = view;
        self.pendingSite = nil;
        [self serviceError:@"Звук просит подтвердить вход"];
        [self showWeb:view];
        return;
    }
    if ([type isEqual:@"catalog"]) {
        if (view == self.challengeView) {
            PulseLog(VerificationCompleted, 0);
            self.challengeView = nil;
            if (self.presented == view) [self emit:@"hideSite" index:0];
        }
        if (view != self.catalogue || ![self.route isEqual:self.catalogueRoute]) return;
        NSString *path = self.route[@"path"];
        NSString *actual = String(data[@"path"]);
        BOOL radio = [path isEqual:@"/radio"] && [actual isEqual:@"/popular/radio"];
        NSURL *expected = [NSURL URLWithString:[Base stringByAppendingString:path]];
        if (!radio && ![actual isEqual:expected.path]) return;
        if ([actual isEqual:@"/search"] && ![String(data[@"query"]) isEqual:self.route[@"query"]]) return;
        BOOL wasSignedIn = self.signedIn;
        if ([self.route[@"page"] integerValue] != 3 && [data[@"login"] isKindOfClass:NSNumber.class]) {
            self.signedIn = ![data[@"login"] boolValue];
            self.account.title = self.menuButton.hidden ? (self.signedIn ? @"  Профиль" : @"  Войти") : @"";
            self.account.imagePosition = self.menuButton.hidden ? NSImageLeft : NSImageOnly;
            self.account.toolTip = self.account.accessibilityLabel = self.signedIn ? @"Профиль" : @"Войти";
            if (wasSignedIn != self.signedIn) {
                PulseLog(self.signedIn ? LoginConfirmed : LoginRequired, 0);
                if (self.signedIn && self.presented == view && !self.pendingSite) [self emit:@"hideSite" index:0];
                self.favoritesTotal = 0;
                [self.pages removeAllObjects];
                [NSUserDefaults.standardUserDefaults removeObjectForKey:@"home"];
            }
        }
        if ([actual isEqual:@"/collection"] && ![self.route[@"section"] boolValue] && [data[@"total"] isKindOfClass:NSNumber.class] && [data[@"total"] integerValue] > 0)
            self.favoritesTotal = [data[@"total"] unsignedIntegerValue];
        if ([actual isEqual:@"/favorites"] && [data[@"total"] isKindOfClass:NSNumber.class] && [data[@"total"] integerValue] > 0)
            self.favoritesTotal = [data[@"total"] unsignedIntegerValue];
        self.paging = [data[@"paging"] isEqual:@YES];
        self.more = [data[@"more"] isEqual:@YES];
        if ([actual isEqual:@"/notifications"] && [data[@"noticeTab"] isKindOfClass:NSNumber.class]) {
            NSUInteger tab = [data[@"noticeTab"] unsignedIntegerValue];
            if (tab > 4) return;
            if (tab != self.notificationTab) self.scrollTop = YES;
            self.notificationTab = tab;
        }
        NSArray *items = ReadEntries(data[@"entries"]);
        if ([self.route[@"page"] integerValue] == 6) {
            self.detailLike = [data[@"detailLike"] isEqual:@1] ? 1 : [data[@"detailLike"] isEqual:@2] ? 2 : 0;
            if (self.likedDetail && (self.detailLike || items.count)) {
                NSInteger before = [self.likedDetail[@"like"] integerValue];
                self.likedDetail = nil;
                if (self.detailLike) [self send:@"like" to:view key:path value:before == 2 ? 1 : 2];
                else [self notify:@"Для этой записи у Звука нет кнопки «В любимое»"];
            }
        }
        if (self.pendingSection) {
            if (!items.count) return;
            NSUInteger section = self.pendingSection;
            self.pendingSection = 0;
            [self send:@"library" to:view key:nil value:section];
            return;
        }
        BOOL didLoad = self.loading;
        self.loading = NO;
        self.errorText = nil;
        self.entries = self.catalogueItems = items;
        if (![self.route[@"section"] boolValue] && items.count <= 300) {
            if (items.count) [self.pages setObject:items forKey:path];
            else [self.pages removeObjectForKey:path];
        }
        if ([path isEqual:@"/"] && !self.signedIn && items.count) {
            [NSUserDefaults.standardUserDefaults setObject:items forKey:@"home"];
        }
        if (didLoad && self.pendingFlow && [self.route[@"page"] integerValue] == 0 && !self.flowSettings) {
            [self flowAction:@"flowLoad" index:0];
        }
        if (self.pendingSite && self.presented == view) {
            NSString *mode = self.pendingSite;
            self.pendingSite = nil;
            if (self.signedIn && [mode isEqual:@"login"]) [self emit:@"hideSite" index:0];
            else [self send:mode to:view key:nil value:0];
        }
        if (self.requestedItem && items.count) {
            NSDictionary *request = self.requestedItem;
            self.requestedItem = nil;
            [self startItem:request.count ? request : nil];
        }
        [self emit:@"draw" index:0];
    } else if ([type isEqual:@"player"]) {
        for (NSString *key in @[@"time",@"duration",@"volume",@"playing"]) {
            if (![data[key] isKindOfClass:NSNumber.class] || !isfinite([data[key] doubleValue]) || [data[key] doubleValue] < 0) return;
        }
        if ([data[@"duration"] doubleValue] > 31536000 || [data[@"time"] doubleValue] > 31536000 || [data[@"volume"] doubleValue] > 1) return;
        if (view != self.audio) {
            if (![data[@"playing"] boolValue] || self.presented != view) return;
            [self.audio pauseAllMediaPlaybackWithCompletionHandler:nil];
            [self.audio removeFromSuperview];
            self.audio = view;
            self.selected = nil;
            self.playbackContext = nil;
        }
        if ([data[@"started"] isEqual:@YES]) {
            self.eqActive = 0;
            [self applyEqualizer];
        }
        if (self.waitingForPlayer && [data[@"playing"] boolValue]) {
            self.waitingForPlayer = NO;
            if (!self.selected[@"path"]) {
                [self closeFlow];
                self.flowSettings = nil;
            }
            PulseLog(PlaybackStarted, 0);
            if (self.selected[@"path"]) [self remember:self.selected];
        }
        NSString *current = String(data[@"path"]);
        if ([current rangeOfString:@"^/(track|release|playlist)/[0-9]+/?$" options:NSRegularExpressionSearch].location == NSNotFound) current = @"";
        self.playback = @{@"path":current, @"shuffle":@([data[@"shuffle"] isEqual:@YES]), @"repeat":@([data[@"repeat"] isEqual:@YES]),
            @"like":[data[@"like"] isEqual:@2] ? @2 : [data[@"like"] isEqual:@1] ? @1 : @0, @"title":String(data[@"title"]), @"artist":String(data[@"artist"]), @"image":String(data[@"image"]),
            @"time":data[@"time"], @"duration":data[@"duration"], @"volume":data[@"volume"], @"playing":data[@"playing"]};
        [self updateTransport];
    } else if ([type isEqual:@"show"]) [self serviceError:@"Плеер не смог продолжить воспроизведение"];
}

- (void)webView:(WKWebView *)view didFailNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    if (view != self.catalogue || error.code == NSURLErrorCancelled) return;
    self.loading = NO;
    self.requestedItem = nil;
    PulseLog(LoadFailed, error.code);
    self.errorText = @"Не удалось загрузить Звук";
    [self emit:@"draw" index:0];
}

- (void)webView:(WKWebView *)view didFailProvisionalNavigation:(WKNavigation *)n withError:(NSError *)error {
    [self webView:view didFailNavigation:n withError:error];
}

- (void)webViewWebContentProcessDidTerminate:(WKWebView *)view {
    PulseLog(WebProcessTerminated, 0);
    if (view == self.challengeView) self.challengeView = nil;
    if (view == self.catalogue) {
        self.catalogueItems = nil;
        self.loading = NO;
        self.errorText = @"Страница закрылась";
        [self emit:@"draw" index:0];
    }
    if (view == self.audio) {
        if (view != self.catalogue) [view removeFromSuperview];
        self.audio = nil;
        self.selected = nil;
        self.playback = nil;
        [self updateTransport];
    }
}

- (WKWebView *)webView:(WKWebView *)view createWebViewWithConfiguration:(WKWebViewConfiguration *)config
    forNavigationAction:(WKNavigationAction *)action windowFeatures:(WKWindowFeatures *)features {
    if (self.web && !action.targetFrame && [action.request.URL.scheme isEqual:@"https"]) {
        WKWebView *child = [[WKWebView alloc] initWithFrame:NSMakeRect(0,0,540,700) configuration:config];
        child.UIDelegate = self;
        self.popup = [[NSWindow alloc] initWithContentRect:child.frame
            styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskResizable
            backing:NSBackingStoreBuffered defer:NO];
        self.popup.releasedWhenClosed = NO;
        self.popup.title = action.request.URL.host;
        self.popup.contentView = child;
        [self.popup center];
        [self.popup makeKeyAndOrderFront:nil];
        return child;
    }
    return nil;
}
- (void)webViewDidClose:(WKWebView *)view {
    if (view == self.popup.contentView) [self.popup close];
}
@end

void pulse_route(uint64_t page, const void *p, size_t n, const void *label, size_t length, uint64_t index) {
    @autoreleasepool {
        NSString *path = Text(p,n), *title = Text(label,length);
        NSString *query = @"";
        NSDictionary *requested = nil;
        if (page == 1) {
            query = [app.search.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            if (!query.length) return;
            NSString *encoded = [query stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.alphanumericCharacterSet];
            path = [@"/search?query=" stringByAppendingString:encoded];
            title = [NSString stringWithFormat:@"Поиск «%@»", query];
        }
        if (page == 6 && [path isEqual:@"album"]) {
            if (!app.albumPath) return;
            path = app.albumPath;
            app.albumPath = nil;
        } else if (page == 6) {
            if (index >= app.entries.count) return;
            NSDictionary *row = app.entries[index];
            if ([path isEqual:@"listen"]) requested = row;
            path = row[@"path"];
            title = row[@"title"];
            if ([path hasPrefix:@"radio:"]) { page = 2; path = @"/radio"; title = @"Радио"; }
            [app remember:row];
        }
        [app openRoute:@{@"page":@(page),@"path":path,@"title":title,@"query":query,@"section":@(page == 15 ? index : 0)} push:YES];
        if (requested && !app.loading && [app.route[@"path"] isEqual:path] && !app.challengeView)
            [app startItem:requested];
        else if (!app.challengeView) app.requestedItem = requested;
    }
}

bool pulse_back(void) {
    @autoreleasepool {
        NSDictionary *previous = app.history.lastObject;
        if (!previous) return false;
        [app.history removeLastObject];
        [app openRoute:previous push:NO];
        return true;
    }
}
void pulse_site(const void *p, size_t n) { @autoreleasepool { [app site:Text(p,n)]; } }
void pulse_play(const void *p, size_t n, uint64_t index) { @autoreleasepool { [app play:Text(p,n) index:index]; } }
