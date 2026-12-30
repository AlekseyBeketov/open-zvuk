static void after(double s, dispatch_block_t callback) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(s*NSEC_PER_SEC)),dispatch_get_main_queue(),callback);
}
static void check(BOOL condition,NSString *message) {
    NSLog(@"%@ %@",condition ? @"PASS" : @"FAIL",message);
    if (!condition) exit(3);
}
static void startTests(void) {
    [NSUserDefaults.standardUserDefaults removeObjectForKey:@"saved"];
    app.saved = @[];
    after(1.2, ^{
        check(app.entries.count == 2, @"local catalogue");
        WKWebView *firstPage = app.catalogue;
        [app openRoute:app.route push:YES];
        check(app.catalogue == firstPage && !app.loading && !app.history.count, @"repeat route without reload");
        check(firstPage.configuration.websiteDataStore.persistent, @"persistent WebKit session");
        [app showPreferences:nil];
        check(app.preferences.visible, @"native preferences");
        NSButton *switcher = [NSButton new];
        switcher.state = NSControlStateValueOn;
        [app changeLogging:switcher];
        NSData *logged = [NSData dataWithContentsOfURL:PulseLogFile()];
        check(logged.length > 0, @"diagnostics written in test profile");
        switcher.state = NSControlStateValueOff;
        [app changeLogging:switcher];
        PulseLog(LoadFailed, -9876);
        check([logged isEqual:[NSData dataWithContentsOfURL:PulseLogFile()]], @"disabled logging writes nothing");
        NSButton *kids = nil;
        for (NSView *v in app.preferences.contentView.subviews)
            if ([v.identifier isEqual:@"kids"]) kids = (NSButton *)v;
        check(kids != nil, @"sidebar settings");
        kids.state = NSControlStateValueOff;
        [app changeSection:kids];
        [app.preferences close];
        [app emit:@"save" index:0];
        [app emit:@"play" index:0];
    });
    after(2.1, ^{
        check(![[app.sidebar.subviews filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(id v, NSDictionary *bindings) {
            return [v isKindOfClass:ActionButton.class] && [[v command] isEqual:@"kids"];
        }]] count], @"hidden sidebar entry collapses");
        [app showPreferences:nil];
        for (NSView *v in app.preferences.contentView.subviews) {
            if ([v.identifier isEqual:@"kids"]) {
                NSButton *button = (NSButton *)v;
                check(!button.state, @"hidden section persisted");
                button.state = NSControlStateValueOn;
                [app changeSection:button];
            }
        }
        [app.preferences close];
        check(app.saved.count == 1, @"local bookmark");
        check([app.playback[@"playing"] boolValue], @"native play command and playing event");
        [app emit:@"seek" index:5000];
        [app emit:@"volume" index:3000];
        [app emit:@"toggle" index:0];
    });
    after(2.7, ^{
        check(fabs([app.playback[@"time"] doubleValue] - 6) < .3, @"seek");
        check(fabs([app.playback[@"volume"] doubleValue]-.3)<.001, @"volume");
        check(![app.playback[@"playing"] boolValue], @"pause");
        [app emit:@"next" index:0];
        [app emit:@"previous" index:0];
        [app emit:@"toggle" index:0];
    });
    after(3.5, ^{
        check([app.playback[@"playing"] boolValue], @"resume");
        [app.audio evaluateJavaScript:@"document.body.dataset.steps" completionHandler:^(id n,NSError *error) {
            check([n isEqual:@"nextprevious"], @"next and previous");
            [app emit:@"mute" index:0];
            [app emit:@"saved" index:0];
        }];
    });
    after(4.1, ^{
        check([app.playback[@"volume"] doubleValue] == 0, @"mute");
        [app emit:@"mute" index:0];
        check([app.route[@"page"] integerValue]==4 && app.entries.count==1,@"saved list");
        [app emit:@"save" index:0];
    });
    after(4.7, ^{
        check(!app.saved.count && !app.entries.count,@"remove bookmark");
        check(app.audio != nil && [app.playback[@"playing"] boolValue],@"player retained on navigation");
        check(fabs([app.playback[@"volume"] doubleValue] - .3)<.001, @"unmute");
        check(!app.web, @"all controls stay native");
        [app emit:@"mini" index:0];
    });
    after(5.1, ^{
        check(app.mini.visible && [app.miniTitle.stringValue isEqual:@"Fixture one"], @"mini player");
        [app emit:@"mini" index:0];
        [app emit:@"toggle" index:0];
    });
    after(5.6, ^{
        check(![app.playback[@"playing"] boolValue] && !app.mini.visible, @"pause after navigation");
        [app emit:@"home" index:0];
    });
    after(6.1, ^{
        check(app.catalogue == app.audio && app.entries.count == 2, @"reuse player after local screen");
        [app.catalogue evaluateJavaScript:@"document.body.insertAdjacentHTML('beforeend', '<button id=challenge>Пройдите проверку, чтобы получить доступ</button>')" completionHandler:nil];
    });
    after(6.7, ^{
        check(app.web && app.challengeView == app.catalogue, @"verification shown in original view");
        NSUInteger generation = app.generation;
        [app refresh];
        check(app.generation == generation, @"verification never retried automatically");
        [app.catalogue evaluateJavaScript:@"document.querySelector('#challenge').remove()" completionHandler:nil];
    });
    after(7.4, ^{
        check(!app.web && !app.challengeView && !app.errorText, @"return to native screen after verification");
        [app emit:@"notifications" index:0];
    });
    after(8.4, ^{
        check(!app.web && app.entries.count == 1 && [app.entries.firstObject[@"group"] isEqual:@"В этом месяце"], @"native notifications group");
        [app emit:@"like" index:0];
    });
    after(9.1, ^{
        check([app.entries.firstObject[@"like"] integerValue] == 2, @"like confirmed by fixture");
        [app emit:@"noticeTab" index:2];
    });
    after(9.9, ^{
        check(!app.web && app.notificationTab == 2 && [app.entries.firstObject[@"kind"] integerValue] == 5, @"filter notifications");
        exit(0);
    });
}
