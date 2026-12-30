#import "Pulse.h"

Pulse *app;

@implementation Pulse
- (void)emit:(NSString *)command index:(NSUInteger)index {
    if (([command isEqual:@"draw"] || [command isEqual:@"layout"]) && [self.events.lastObject.firstObject isEqual:command]) return;
    [self.events addObject:@[command, @(index)]];
    if (self.events.count == 1) {
        [NSApp postEvent:[NSEvent otherEventWithType:NSEventTypeApplicationDefined location:NSZeroPoint
            modifierFlags:0 timestamp:0 windowNumber:0 context:nil subtype:0 data1:0 data2:0] atStart:NO];
    }
}

- (void)showDrawer:(BOOL)open {
    BOOL docked = self.menuButton.hidden;
    BOOL visible = !docked && open;
    self.dismissButton.hidden = !visible;
    self.rail.hidden = !(visible || docked);
    self.menuButton.accessibilityValue = visible ? @"Открыто" : @"Закрыто";
    if (visible) [self.window makeFirstResponder:nil];
}

- (void)clicked:(ActionButton *)sender {
    if ([sender.command isEqual:@"drawer"]) {
        [self showDrawer:self.dismissButton.hidden];
        return;
    }
    if ([sender isDescendantOf:self.sidebar]) [self showDrawer:NO];
    if (sender == self.account && self.signedIn && !self.challengeView) { [self accountMenu]; return; }
    if ([sender.command isEqual:@"reveal"] || [sender.command isEqual:@"playerMenu"]) {
        [self showTrackMenu:sender hover:NO];
        return;
    }
    [self emit:sender.command index:sender.tag];
}

- (void)openOfficialLink:(NSMenuItem *)item {
    [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:item.representedObject]];
}

- (void)aboutPulse:(id)sender {
    NSAlert *notice = [NSAlert new];
    notice.messageText = [NSString stringWithFormat:@"Пульс %@", NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"]];
    notice.informativeText = @"Бесплатный фан-проект с открытым кодом. Автор не получает дохода и не собирает данные пользователей.\n\nСервис принадлежит ООО «Звук». Проект независим от Звука и Сбера. Музыка и обложки принадлежат правообладателям. Вход и воспроизведение обслуживает Звук.";
    [notice addButtonWithTitle:@"Закрыть"];
    [notice addButtonWithTitle:@"Звук ↗"];
    [notice addButtonWithTitle:@"Сбер ↗"];
    [notice addButtonWithTitle:@"Права и лицензии"];
    [notice beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse result) {
        NSURL *url = nil;
        if (result == NSAlertSecondButtonReturn) url = [NSURL URLWithString:@"https://zvuk.com/"];
        if (result == NSAlertThirdButtonReturn) url = [NSURL URLWithString:@"https://www.sberbank.ru/ru/person"];
        if (result == NSAlertFirstButtonReturn + 3) url = [NSBundle.mainBundle URLForResource:@"NOTICE" withExtension:@"md"];
        if (url) [NSWorkspace.sharedWorkspace openURL:url];
    }];
}

- (void)manageLogin:(id)sender {
    if (!self.catalogue.configuration.websiteDataStore.persistent) {
        [self emit:@"home" index:0];
        [self emit:@"manageLogin" index:0];
    } else [self site:@"profile"];
}

- (void)accountMenu {
    NSMenu *menu = [NSMenu new];
    [menu addItemWithTitle:@"Вход в Звук выполнен" action:nil keyEquivalent:@""];
    [menu addItem:NSMenuItem.separatorItem];
    [menu addItemWithTitle:@"Управление входом…" action:@selector(manageLogin:) keyEquivalent:@""].target = self;
    [menu addItemWithTitle:@"Настройки Пульса…" action:@selector(showPreferences:) keyEquivalent:@""].target = self;
    [menu addItemWithTitle:@"О Пульсе…" action:@selector(aboutPulse:) keyEquivalent:@""].target = self;
    [menu addItem:NSMenuItem.separatorItem];
    for (NSArray *link in @[@[@"Официальный Звук ↗", @"https://zvuk.com/"],
                           @[@"Условия Звука ↗", @"https://zvuk.com/terms"],
                           @[@"Конфиденциальность ↗", @"https://zvuk.com/privacy-policy"]]) {
        NSMenuItem *item = [menu addItemWithTitle:link[0] action:@selector(openOfficialLink:) keyEquivalent:@""];
        item.target = self;
        item.representedObject = link[1];
    }
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0,0) inView:self.account];
}

- (void)submit:(NSSearchField *)field {
    if ([field.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length) {
        [self.window makeFirstResponder:nil];
        [self emit:@"search" index:0];
    }
}

- (void)sliderChanged:(NSSlider *)slider {
    [self emit:slider == self.progress ? @"seek" : @"volume" index:lround(10000 * slider.doubleValue)];
}

- (void)flowSliderChanged:(NSSlider *)slider {
    [self emit:@"flowPopularity" index:lround(1000 * slider.doubleValue)];
}

- (void)toggleThird:(id)sender {
    if (self.window.styleMask & NSWindowStyleMaskFullScreen || self.window.attachedSheet) return;
    if (self.mini.visible) [self toggleMini];
    NSRect screen = self.window.screen.visibleFrame;
    NSRect frame = self.window.frame;
    if (NSEqualRects(frame,self.thirdFrame) && NSIntersectsRect(screen,self.previousFrame)) {
        [self.window setFrame:self.previousFrame display:YES];
        self.thirdFrame = NSZeroRect;
    } else {
        self.previousFrame = frame;
        CGFloat width = MAX(self.window.minSize.width,round(NSWidth(screen)/3));
        [self.window setFrame:NSMakeRect(NSMaxX(screen)-width,NSMinY(screen),width,NSHeight(screen)) display:YES];
        self.thirdFrame = self.window.frame;
    }
}

- (void)setupMenu {
    NSMenu *bar = [NSMenu new];
    NSMenu *main = [NSMenu new];
    [bar addItemWithTitle:@"" action:nil keyEquivalent:@""].submenu = main;
    [main addItemWithTitle:@"О Пульсе" action:@selector(aboutPulse:) keyEquivalent:@""].target = self;
    [main addItemWithTitle:@"Настройки…" action:@selector(showPreferences:) keyEquivalent:@","].target = self;
    [main addItem:NSMenuItem.separatorItem];
    [main addItemWithTitle:@"Скрыть Пульс" action:@selector(hide:) keyEquivalent:@"h"];
    [main addItemWithTitle:@"Завершить Пульс" action:@selector(terminate:) keyEquivalent:@"q"];
    NSMenu *edit = [[NSMenu alloc] initWithTitle:@"Правка"];
    [bar addItemWithTitle:@"Правка" action:nil keyEquivalent:@""].submenu = edit;
    [edit addItemWithTitle:@"Отменить" action:@selector(undo:) keyEquivalent:@"z"];
    [edit addItemWithTitle:@"Вырезать" action:@selector(cut:) keyEquivalent:@"x"];
    [edit addItemWithTitle:@"Копировать" action:@selector(copy:) keyEquivalent:@"c"];
    [edit addItemWithTitle:@"Вставить" action:@selector(paste:) keyEquivalent:@"v"];
    [edit addItemWithTitle:@"Выбрать всё" action:@selector(selectAll:) keyEquivalent:@"a"];
    NSMenu *window = [[NSMenu alloc] initWithTitle:@"Окно"];
    [bar addItemWithTitle:@"Окно" action:nil keyEquivalent:@""].submenu = window;
    [window addItemWithTitle:@"Свернуть" action:@selector(performMiniaturize:) keyEquivalent:@"m"];
    [window addItemWithTitle:@"Закрыть" action:@selector(performClose:) keyEquivalent:@"w"];
    NSMenuItem *third = [window addItemWithTitle:@"Правая треть экрана / вернуть размер" action:@selector(toggleThird:) keyEquivalent:@"1"];
    third.target = self;
    third.keyEquivalentModifierMask = NSEventModifierFlagOption | NSEventModifierFlagCommand;
    NSApp.mainMenu = bar;
    NSApp.windowsMenu = window;
}

- (void)setup {
    self.events = [NSMutableArray new];
    [NSUserDefaults.standardUserDefaults registerDefaults:@{@"logging": @YES}];
    PulseLog(PulseStarted, [NSBundle.mainBundle.infoDictionary[@"CFBundleVersion"] integerValue]);
    [self setupService];
    [self setupMenu];
    NSRect screen = NSScreen.mainScreen.visibleFrame;
    NSRect rect = NSMakeRect(0, 0, MIN(1210, screen.size.width - 55), MIN(842, screen.size.height - 44));
    self.window = [[NSWindow alloc] initWithContentRect:rect
        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskResizable |
                  NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskFullSizeContentView
        backing:NSBackingStoreBuffered defer:NO];
    self.window.title = @"Пульс — Звук";
    self.window.titleVisibility = NSWindowTitleHidden;
    self.window.titlebarAppearsTransparent = YES;
    self.window.titlebarSeparatorStyle = NSTitlebarSeparatorStyleNone;
    self.window.minSize = NSMakeSize(320, 360);
    self.window.releasedWhenClosed = NO;
    self.window.backgroundColor = Color(0x0b1410);
    [self.window center];
    [self.window setFrameAutosaveName:@"PulseWindow"];
    self.root = Panel(nil, self.window.contentView.bounds, 0x0b1410);
    self.window.contentView = self.root;
    self.tabs = Panel(self.root, NSZeroRect, 0x112019);
    self.header = Panel(self.root, NSZeroRect, 0x16291f);
    self.player = Panel(self.root, NSZeroRect, 0x16291f);
    self.scroll = [[NSScrollView alloc] initWithFrame:NSZeroRect];
    self.scroll.drawsBackground = YES;
    self.scroll.backgroundColor = Color(0x0b1410);
    self.scroll.hasVerticalScroller = YES;
    self.scroll.scrollerStyle = NSScrollerStyleOverlay;
    self.scroll.automaticallyAdjustsContentInsets = NO;
    self.document = Panel(nil, NSZeroRect, 0x0b1410);
    self.scroll.documentView = self.document;
    self.scroll.contentView.postsBoundsChangedNotifications = YES;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(catalogueScrolled:)
        name:NSViewBoundsDidChangeNotification object:self.scroll.contentView];
    self.stage = Panel(self.root, NSZeroRect, 0x0b1410);
    self.stage.layer.masksToBounds = YES;
    [self.root addSubview:self.scroll];
    self.headerDivider = Panel(self.root,NSZeroRect,0x30483a);
    self.playerDivider = Panel(self.root,NSZeroRect,0x30483a);
    self.tabsDivider = Panel(self.root,NSZeroRect,0x30483a);

    self.dismissButton = Button(self.root,NSZeroRect,@"",@"Закрыть меню",@"drawer",0,@"overlay");
    self.dismissButton.restColor = self.dismissButton.overColor = [NSColor.blackColor colorWithAlphaComponent:.48];
    self.dismissButton.layer.backgroundColor = self.dismissButton.restColor.CGColor;
    self.dismissButton.layer.cornerRadius = 0;
    self.dismissButton.hidden = YES;
    self.rail = Panel(self.root,NSZeroRect,0x112019);
    self.navigation = [[NSScrollView alloc] initWithFrame:NSZeroRect];
    self.navigation.drawsBackground = NO;
    self.navigation.hasVerticalScroller = YES;
    self.navigation.scrollerStyle = NSScrollerStyleOverlay;
    self.navigation.automaticallyAdjustsContentInsets = NO;
    self.sidebar = Panel(nil,NSZeroRect,0x112019);
    self.navigation.documentView = self.sidebar;
    [self.rail addSubview:self.navigation];

    self.menuButton = Button(self.header,NSZeroRect,@"line.3.horizontal",@"Меню",@"drawer",0,@"icon");
    self.backButton = Button(self.header, NSMakeRect(24, 21, 34, 34), @"xmark", @"Закрыть веб-страницу  ⌘[", @"back", 0, @"icon");
    self.refreshButton = Button(self.header, NSMakeRect(60, 21, 34, 34), @"arrow.clockwise", @"Обновить  ⌘R", @"refresh", 0, @"icon");
    self.search = [[NSSearchField alloc] initWithFrame:NSMakeRect(108,20,390,36)];
    self.search.placeholderString = @"Треки, исполнители, альбомы";
    self.search.toolTip = @"Поиск  ⌘F";
    self.search.font = [NSFont systemFontOfSize:15];
    self.search.controlSize = NSControlSizeLarge;
    self.search.sendsWholeSearchString = YES;
    self.search.focusRingType = NSFocusRingTypeExterior;
    self.search.target = self;
    self.search.action = @selector(submit:);
    self.search.accessibilityLabel = @"Поиск в Звуке";
    [self.header addSubview:self.search];
    self.notifications = Button(self.header, NSZeroRect, @"bell", @"Уведомления", @"notifications", 0, @"icon");
    self.account = Button(self.header, NSMakeRect(0,20,116,36), @"person.crop.circle", @"Войти", @"login", 0, @"account");
    self.window.delegate = self;
    [self layout];
    [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown handler:^NSEvent *(NSEvent *e) {
        if (e.window != app.window && e.window != app.mini) return e;
        if (e.window == app.window && !app.dismissButton.hidden && (e.keyCode == 53 || e.modifierFlags & NSEventModifierFlagCommand)) {
            [app showDrawer:NO];
            if (e.keyCode == 53) return nil;
        }
        NSString *key = e.charactersIgnoringModifiers.lowercaseString;
        NSString *action = nil;
        if (e.modifierFlags & NSEventModifierFlagCommand) {
            if (e.keyCode == 3 || e.keyCode == 37) action = @"focus";
            if (e.keyCode == 33) action = @"back";
            if (e.keyCode == 15) action = @"refresh";
            if (e.keyCode == 46 && e.modifierFlags & NSEventModifierFlagShift) action = @"mini";
            if (![e.window.firstResponder isKindOfClass:NSTextView.class] && !app.web) {
                if (e.keyCode == 123) action = @"previous";
                if (e.keyCode == 124) action = @"next";
            }
        } else if (e.keyCode == 53 && app.web) action = @"hideSite";
        else if (![e.window.firstResponder isKindOfClass:NSTextView.class] && !app.web && [key isEqual:@" "]) action = @"toggle";
        if (!action) return e;
        [app emit:action index:0];
        return nil;
    }];
    [self.window makeKeyAndOrderFront:nil];
    [self.window makeFirstResponder:nil];
    [NSApp activateIgnoringOtherApps:YES];
}

- (void)catalogueScrolled:(NSNotification *)note {
    [self updatePlaybackHighlights];
    NSRect visible = self.scroll.documentVisibleRect;
    BOOL down = visible.origin.y > self.lastScrollY;
    self.lastScrollY = visible.origin.y;
    if (!down || self.scrollTop || self.web || self.loading || self.paging || !self.more ||
        ![self.route isEqual:self.catalogueRoute]) return;
    if (NSHeight(self.document.bounds) - NSMaxY(visible) < 300) {
        self.paging = YES;
        [self send:@"later" to:self.catalogue key:nil value:0];
    }
}

- (void)layout {
    CGFloat w = self.root.bounds.size.width, h = self.root.bounds.size.height;
    BOOL docked = w >= 890;
    CGFloat inset = docked ? 208 : 0;
    CGFloat header = docked ? 84 : 80;
    CGFloat player = w < 760 ? 132 : 86;
    BOOL verifying = self.web && self.challengeView && self.presented == self.challengeView;
    BOOL hidePlayer = verifying && !self.playback;
    CGFloat tabs = w < 640 && h >= 580 && !verifying ? 58 : 0;
    CGFloat bottom = h - (hidePlayer ? 0 : player) - tabs;

    self.header.frame = NSMakeRect(inset,0,w-inset,header);
    self.menuButton.hidden = docked;
    self.menuButton.frame = NSMakeRect(7,37,34,34);
    self.backButton.hidden = !self.web;
    self.backButton.frame = docked ? NSMakeRect(24,27,34,34) : NSMakeRect(41,37,32,34);
    CGFloat extra = self.web ? (docked ? 36 : 32) : 0;
    self.refreshButton.frame = docked ? NSMakeRect(24+extra,27,34,34) : NSMakeRect(41+extra,37,32,34);
    self.search.placeholderString = w < 530 ? @"Поиск" : @"Треки, исполнители, альбомы";
    self.search.frame = docked ? NSMakeRect(72+extra,26,MIN(470,w-512-extra),36) : NSMakeRect(78+extra,36,MIN(470,w-166-extra),36);
    self.notifications.frame = docked ? NSMakeRect(w-402,26,36,36) : NSMakeRect(w-83,36,36,36);
    self.account.frame = docked ? NSMakeRect(w-356,26,116,36) : NSMakeRect(w-45,36,36,36);
    self.account.title = docked ? (self.signedIn ? @"  Профиль" : @"  Войти") : @"";
    self.account.imagePosition = docked ? NSImageLeft : NSImageOnly;

    self.player.frame = NSMakeRect(0,bottom,w,player);
    self.player.hidden = hidePlayer;
    self.tabs.frame = NSMakeRect(0,h-tabs,w,tabs);
    self.tabs.hidden = !tabs;
    self.scroll.frame = NSMakeRect(inset,header,w-inset,bottom-header);
    self.stage.frame = self.scroll.frame;
    self.headerDivider.frame = NSMakeRect(inset,header-1,w-inset,1);
    self.playerDivider.frame = NSMakeRect(0,bottom,w,1);
    self.playerDivider.hidden = hidePlayer;
    self.tabsDivider.frame = NSMakeRect(0,h-tabs,w,1);
    self.tabsDivider.hidden = !tabs;
    self.dismissButton.frame = self.root.bounds;
    self.rail.frame = NSMakeRect(0,0,208,docked ? bottom : h);
    self.navigation.frame = NSMakeRect(0,28,208,NSHeight(self.rail.bounds)-28);
    [self showDrawer:!self.dismissButton.hidden];
    if (self.toast) {
        CGFloat width = MIN(530,w-48);
        self.toast.frame = NSMakeRect((w-width)/2,bottom-48,width,35);
    }
}

- (void)windowDidResize:(NSNotification *)note {
    if (note.object != self.window) return;
    [self layout];
    if (!self.window.inLiveResize) [self emit:@"layout" index:0];
}
- (void)windowDidEndLiveResize:(NSNotification *)note { [self emit:@"layout" index:0]; }
- (BOOL)windowShouldClose:(NSWindow *)window {
    if (window == self.mini) { [self toggleMini]; return NO; }
    if (window == self.window) { [window orderOut:nil]; return NO; }
    return YES;
}
- (BOOL)applicationShouldHandleReopen:(NSApplication *)sender hasVisibleWindows:(BOOL)visible {
    if (self.mini.visible) [self toggleMini];
    else [self.window makeKeyAndOrderFront:nil];
    return YES;
}
- (void)toggleMini {
    if (self.mini.visible) {
        [self.mini orderOut:nil];
        [self.window makeKeyAndOrderFront:nil];
        return;
    }
    if (!self.mini) {
        self.mini = [[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,434,88)
            styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskFullSizeContentView | NSWindowStyleMaskClosable
            backing:NSBackingStoreBuffered defer:NO];
        self.mini.titleVisibility = NSWindowTitleHidden;
        self.mini.titlebarAppearsTransparent = YES;
        self.mini.movableByWindowBackground = YES;
        self.mini.level = NSFloatingWindowLevel;
        self.mini.releasedWhenClosed = NO;
        self.mini.delegate = self;
        [self.mini center];
        [self.mini setFrameAutosaveName:@"PulseMini"];
        Canvas *content = Panel(nil, self.mini.contentView.bounds, 0x193124);
        self.mini.contentView = content;
        self.miniCover = Art(content, NSMakeRect(16, 29, 46, 46), 8);
        self.miniTitle = Label(content, NSMakeRect(75, 31, 175, 20), @"", 15, @"bold");
        self.miniArtist = Label(content, NSMakeRect(75, 53, 175, 20), @"", 13, @"muted");
        Button(content, NSMakeRect(254,31,34,40), @"backward.fill", @"Предыдущий", @"previous", 0, @"icon");
        self.miniToggle = Button(content, NSMakeRect(293,31,40,40), @"play.fill", @"Пауза или воспроизведение", @"toggle", 0, @"play");
        Button(content, NSMakeRect(338,31,34,40), @"forward.fill", @"Следующий", @"next", 0, @"icon");
        Button(content, NSMakeRect(388,31,32,40), @"arrow.up.left.and.arrow.down.right", @"Развернуть", @"mini", 0, @"icon");
    }
    [self updateTransport];
    [self.window orderOut:nil];
    [self.mini makeKeyAndOrderFront:nil];
}
@end

void pulse_open(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
        NSApp.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
        app = [Pulse new];
        NSApp.delegate = app;
        [NSApp finishLaunching];
        NSURL *icon = [NSBundle.mainBundle URLForResource:@"Pulse" withExtension:@"icns"];
        if (icon) NSApp.applicationIconImage = [[NSImage alloc] initWithContentsOfURL:icon];
        [app setup];
    }
}

// Block in AppKit between events, including while a network request is in flight.
uint64_t pulse_event(void *dest, size_t capacity) {
    for (;;) {
        @autoreleasepool {
            [NSApp updateWindows];
            if (app.events.count) {
                NSArray *event = app.events.firstObject;
                [app.events removeObjectAtIndex:0];
                app.argument = [event[1] unsignedIntegerValue];
                NSData *data = [event[0] dataUsingEncoding:NSUTF8StringEncoding];
                if (data.length > capacity) continue;
                memcpy(dest, data.bytes, data.length);
                return data.length;
            }
            NSEvent *event = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:NSDate.distantFuture
                inMode:NSDefaultRunLoopMode dequeue:YES];
            if (event) [NSApp sendEvent:event];
        }
    }
}
uint64_t pulse_argument(void) { return app.argument; }
double pulse_width(void) { return app.root.bounds.size.width; }
double pulse_content_width(void) { return NSWidth(app.scroll.bounds); }
double pulse_nav_height(void) { return NSHeight(app.navigation.bounds); }
bool pulse_docked(void) { return app.menuButton.hidden; }
bool pulse_stacked(void) { return NSHeight(app.player.bounds) > 86; }
double pulse_height(void) { return app.root.bounds.size.height; }
uint64_t pulse_status(void) { return app.audio != nil; }
uint64_t pulse_total(void) { return app.favoritesTotal; }
bool pulse_paging(void) { return app.paging; }
uint64_t pulse_count(void) { return app.entries.count; }
uint64_t pulse_kind(uint64_t index) { return [app.entries[index][@"kind"] unsignedIntegerValue]; }
uint64_t pulse_current(void) { return [app.route[@"page"] unsignedIntegerValue]; }

void pulse_local(const void *p, size_t n, uint64_t index) {
    @autoreleasepool {
        NSString *command = Text(p,n);
        if ([command isEqual:@"focus"]) {
            if (app.mini.visible) [app toggleMini];
            [app.window makeFirstResponder:app.search];
            [app.search selectText:nil];
        } else if ([command isEqual:@"mini"]) [app toggleMini];
        else if ([command isEqual:@"preferences"]) [app showPreferences:nil];
        else if ([command isEqual:@"refresh"]) [app refresh];
        else if ([command hasPrefix:@"flow"] && [app.route[@"page"] integerValue] == 0) {
            [app flowAction:command index:index];
        }
        else if ([command isEqual:@"noticeTab"] && [app.route[@"page"] integerValue] == 12 && index <= 4) {
            if (index != app.notificationTab) [app send:command to:app.catalogue key:nil value:index];
        }
        else if ([command isEqual:@"likeDetail"] && app.detailLike) {
            [app changeLike:@{@"path":app.route[@"path"], @"like":@(app.detailLike)} inView:app.catalogue];
        }
        else if ([command isEqual:@"like"] && index < app.entries.count) {
            [app changeLike:app.entries[index] inView:app.catalogue];
        }
    }
}
