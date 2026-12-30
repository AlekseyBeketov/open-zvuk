static void after(double s, dispatch_block_t callback) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(s*NSEC_PER_SEC)),dispatch_get_main_queue(),callback);
}
static void check(BOOL condition,NSString *message) {
    NSLog(@"%@ %@",condition ? @"PASS" : @"FAIL",message);
    if (!condition) exit(3);
}
// Schedule relative to the preceding action. The main run loop can be
// suspended when the test window is in the background.
static NSMutableArray<dispatch_block_t> *steps;
static void runNext(void) {
    if (!steps.count) return;
    dispatch_block_t next = steps.firstObject;
    [steps removeObjectAtIndex:0];
    next();
}
static void step(double delay, dispatch_block_t action) {
    [steps addObject:^{ after(delay, ^{ action(); runNext(); }); }];
}
static NSData *snapshot(NSView *view) {
    NSBitmapImageRep *bitmap = [view bitmapImageRepForCachingDisplayInRect:view.bounds];
    [view cacheDisplayInRect:view.bounds toBitmapImageRep:bitmap];
    return [bitmap representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
}
static void startTests(void) {
    __block NSView *waveToMeasure;
    __block NSData *firstFrame;
    steps = [NSMutableArray new];
    [NSUserDefaults.standardUserDefaults removeObjectForKey:@"eqBands"];
    [NSUserDefaults.standardUserDefaults removeObjectForKey:@"eqEnabled"];
    [app loadEqualizer];
    step(1.2, ^{
        [app.window setContentSize:NSMakeSize(390,750)];
        [app emit:@"layout" index:0];
    });
    step(.3, ^{
        check(!app.menuButton.hidden && app.rail.hidden && !app.tabs.hidden, @"compact menu and bottom tabs");
        for (ActionButton *tab in app.tabs.subviews)
            check(tab.imagePosition == NSImageAbove && tab.title.length && tab.accessibilityLabel.length &&
                NSEqualSizes(tab.image.size, NSMakeSize(22,22)) && fabs(tab.font.pointSize-11)<.1 &&
                fabs(NSMidY(tab.frame) - NSMidY(app.tabs.bounds)) < .1, @"centered tab has uniform glyph and caption");
        check(NSMinY(app.progress.frame) - NSMaxY(app.volume.frame) >= 16 &&
            NSHeight(app.player.bounds) - NSMaxY(app.progress.frame) >= 7, @"progress and navigation have vertical breathing room");
        check(app.backButton.hidden && CGColorEqualToColor(app.header.layer.backgroundColor,app.player.layer.backgroundColor),
            @"native header matches player green and omits the back button");
        check(app.account.title.length == 0 && app.account.imagePosition == NSImageOnly, @"compact profile icon has no clipped text");
        check(NSWidth(app.scroll.frame) == NSWidth(app.root.bounds), @"compact catalogue uses full width");
        check(NSHeight(app.header.frame)==80 && !app.headerDivider.hidden &&
            !app.playerDivider.hidden && !app.tabsDivider.hidden, @"header and player visually separated");
        NSDictionary *route = [app.route copy];
        [app.menuButton performClick:nil];
        check(!app.rail.hidden && !app.dismissButton.hidden, @"drawer opens over catalogue");
        [app.dismissButton performClick:nil];
        check(app.rail.hidden && app.dismissButton.hidden && [app.route isEqual:route], @"drawer dismissal preserves route");
        [app.window setContentSize:NSMakeSize(320,360)];
        [app emit:@"layout" index:0];
    });
    step(.3, ^{
        check(NSWidth(app.root.bounds) >= 320 && NSHeight(app.root.bounds) >= 360 && app.tabs.hidden, @"minimum compact window fits");
        check(NSWidth(app.progress.frame) > 0 && NSWidth(app.volume.frame) > 0 && NSHeight(app.scroll.frame) > 0, @"compact player controls and content fit");
        for (NSView *v in app.player.subviews)
            check(NSContainsRect(app.player.bounds,v.frame), @"player element fits minimum width");
        [app.window setContentSize:NSMakeSize(1000,700)];
        [app emit:@"layout" index:0];
    });
    step(.3, ^{
        check(app.menuButton.hidden && !app.rail.hidden && app.tabs.hidden, @"wide window restores sidebar");
        check(app.account.title.length > 0 && NSMinX(app.scroll.frame) == 208, @"wide profile and catalogue restored");
        NSRect original = app.window.frame;
        [app toggleThird:nil];
        CGFloat expected = MAX(app.window.minSize.width,round(NSWidth(app.window.screen.visibleFrame)/3));
        check(fabs(NSWidth(app.window.frame)-expected)<1 && app.menuButton.hidden == (NSWidth(app.root.bounds) >= 890), @"right third shortcut chooses responsive width");
        [app toggleThird:nil];
        check(NSEqualRects(app.window.frame,original), @"right third shortcut restores frame");
        check(app.entries.count == 2, @"local catalogue");
        NSMutableArray<ActionButton *> *rows = [NSMutableArray new];
        for (ActionButton *b in app.document.subviews)
            if ([b isKindOfClass:ActionButton.class] && [b.command isEqual:@"play"]) [rows addObject:b];
        check(rows.count == 2, @"track hit targets");
        // Scrolling can replace a tracking area before AppKit sends mouseExited.
        [rows[0] mouseEntered:nil];
        [rows[0] updateTrackingAreas];
        [rows[1] mouseEntered:nil];
        check(CGColorEqualToColor(rows[0].layer.backgroundColor, rows[0].restColor.CGColor), @"no stale row hover after scrolling");
        check(app.cover.imageScaling == NSImageScaleProportionallyUpOrDown, @"proportional artwork");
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
        [app emit:@"play" index:0];
    });
    step(0.9, ^{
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
        check([app.playback[@"playing"] boolValue], @"native play command and playing event");
        NSArray *badges = [app.document.subviews filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSView *v, NSDictionary *bindings) {
            return [v.identifier isEqual:@"playingBadge"] && !v.hidden;
        }]];
        check(badges.count == 1 && [app.entries[[(NSButton *)badges.firstObject tag]][@"path"] isEqual:app.playback[@"path"]], @"only actual playing track marked");
        check([[(NSButton *)badges.firstObject accessibilityLabel] isEqual:@"Сейчас играет · Пауза"], @"playing badge toggles playback");
        for (NSView *candidate in app.document.subviews)
            if ([candidate.identifier isEqual:@"playingBadge"] && candidate.hidden)
                check(![[candidate.subviews valueForKey:@"identifier"] containsObject:@"playingWave"], @"inactive badge allocates no animation layer");
        NSView *wave = nil;
        for (NSView *child in [badges.firstObject subviews])
            if ([child.identifier isEqual:@"playingWave"]) wave = child;
        check(wave && !wave.hidden, @"playing badge shows four decorative bars");
        BOOL reduce = NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
        check([[wave valueForKey:@"animating"] boolValue] == !reduce, @"visible bars animate unless Reduce Motion is enabled");
        app.scroll.hidden = YES;
        [app updatePlaybackHighlights];
        check(![[wave valueForKey:@"animating"] boolValue], @"hidden catalogue stops bar animation");
        app.scroll.hidden = NO;
        [app updatePlaybackHighlights];
        waveToMeasure = wave;
        firstFrame = snapshot(wave);
    });
    step(.21, ^{
        NSData *secondFrame = snapshot(waveToMeasure);
        BOOL reduce = NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
        check(firstFrame.length && secondFrame.length && [firstFrame isEqualToData:secondFrame] == reduce,
            @"rendered badge pixels change between frames only with motion enabled");
        firstFrame = nil;
        waveToMeasure = nil;
        WKWebView *audio = app.audio;
        NSDictionary *route = [app.route copy];
        [app.window setContentSize:NSMakeSize(470,943)];
        [app layout];
        check(NSHeight(app.player.frame)==132 && NSHeight(app.tabs.frame)==58, @"third-width window has spaced transport and labeled tabs");
        check(app.audio == audio && [app.playback[@"playing"] boolValue] && [app.route isEqual:route], @"resize preserves playing session and route");
        [app.window setContentSize:NSMakeSize(1000,700)];
        [app layout];
        [app.audio callAsyncJavaScript:@"return await pulseTrackMenu('/track/10',true,1)" arguments:@{}
            inFrame:nil inContentWorld:app.world completionHandler:^(NSDictionary *info, NSError *error) {
                check(!error && [info[@"lists"] count]==2 && [info[@"album"] boolValue], @"hover resolves real menu structure");
                NSMenu *menu = [app trackMenu:info context:@{@"player":@YES,@"path":@"/track/10"}];
                check([menu itemAtIndex:0].submenu.numberOfItems==2 && [menu itemAtIndex:3].submenu.numberOfItems==2,
                    @"native playlist and sharing submenus");
                [app.audio callAsyncJavaScript:@"return await pulseTrackAction(1,'playlist',1)" arguments:@{}
                    inFrame:nil inContentWorld:app.world completionHandler:^(id ok, NSError *err) {
                        check(!err && [ok isEqual:@YES],@"selected playlist dispatched");
                    }];
            }];
    });
    step(.8, ^{
        [app.audio evaluateJavaScript:@"document.body.dataset.added" completionHandler:^(id value, NSError *error) {
            check([value isEqual:@"Вечер"], @"correct destination playlist");
        }];
        [app emit:@"repeat" index:0];
        [app emit:@"shuffle" index:0];
        [app emit:@"playerLike" index:0];
    });
    step(0.7, ^{
        check([app.playback[@"repeat"] boolValue] && [app.playback[@"shuffle"] boolValue], @"repeat and shuffle states");
        check([app.entries[0][@"like"] isEqual:@2] && [app.playback[@"like"] isEqual:@2], @"player heart updates the row");
        [app.audio evaluateJavaScript:@"audio.loop" completionHandler:^(id n, NSError *e) {
            check([n isEqual:@YES], @"repeat loops this element only");
        }];
        [app emit:@"next" index:0];
    });
    step(0.4, ^{
        [app.audio evaluateJavaScript:@"document.body.dataset.random" completionHandler:^(id n, NSError *e) {
            check([n isEqual:@"11"], @"shuffle picks another track");
        }];
        [app emit:@"shuffle" index:0];
        [app emit:@"repeat" index:0];
        [app emit:@"seek" index:5000];
        [app emit:@"volume" index:3000];
        [app emit:@"toggle" index:0];
    });
    step(0.8, ^{
        check(![app.playback[@"repeat"] boolValue] && ![app.playback[@"shuffle"] boolValue], @"disable playback modes");
        check(fabs([app.playback[@"time"] doubleValue] - 6) < .3, @"seek");
        check(fabs([app.playback[@"volume"] doubleValue]-.3)<.001, @"volume");
        check(![app.playback[@"playing"] boolValue], @"pause");
        for (ActionButton *badge in app.document.subviews) {
            if (![badge.identifier isEqual:@"playingBadge"] || badge.hidden) continue;
            NSView *wave = nil;
            for (NSView *child in badge.subviews)
                if ([child.identifier isEqual:@"playingWave"]) wave = child;
            check((!wave || wave.hidden) && badge.image != nil, @"paused track uses a static play button");
            check(![[wave valueForKey:@"animating"] boolValue], @"pause stops animation");

        }
        [app emit:@"next" index:0];
        [app emit:@"previous" index:0];
        [app emit:@"toggle" index:0];
    });
    step(0.8, ^{
        check([app.playback[@"playing"] boolValue], @"resume");
        [app.audio evaluateJavaScript:@"document.body.dataset.steps" completionHandler:^(id n,NSError *error) {
            check([n isEqual:@"nextprevious"], @"next and previous");
            [app emit:@"mute" index:0];
            [app emit:@"recent" index:0];
        }];
    });
    step(0.8, ^{
        check([app.playback[@"volume"] doubleValue] == 0, @"mute");
        [app emit:@"mute" index:0];
        check([app.route[@"page"] integerValue]==5 && app.entries.count,@"recent list");
    });
    step(0.8, ^{
        check(app.audio != nil && [app.playback[@"playing"] boolValue],@"player retained on navigation");
        check(fabs([app.playback[@"volume"] doubleValue] - .3)<.001, @"unmute");
        check(!app.web, @"all controls stay native");
        [app emit:@"mini" index:0];
    });
    step(0.8, ^{
        check(app.mini.visible && [app.miniTitle.stringValue isEqual:@"Fixture two"], @"mini player follows shuffled track");
        [app emit:@"mini" index:0];
        [app emit:@"toggle" index:0];
    });
    step(0.8, ^{
        check(![app.playback[@"playing"] boolValue] && !app.mini.visible, @"pause after navigation");
        [app emit:@"home" index:0];
    });
    step(0.8, ^{
        check(app.catalogue == app.audio && app.entries.count == 2, @"reuse player after local screen");
        [app.catalogue evaluateJavaScript:@"document.body.insertAdjacentHTML('beforeend', '<button id=challenge>Пройдите проверку, чтобы получить доступ</button>')" completionHandler:nil];
    });
    step(0.8, ^{
        check(app.web && app.challengeView == app.catalogue, @"verification shown in original view");
        NSUInteger generation = app.generation;
        [app refresh];
        check(app.generation == generation, @"verification never retried automatically");
        [app.catalogue evaluateJavaScript:@"document.querySelector('#challenge').remove()" completionHandler:nil];
    });
    step(0.8, ^{
        check(!app.web && !app.challengeView && !app.errorText, @"return to native screen after verification");
        [app emit:@"favorites" index:0];
    });
    step(1.0, ^{
        check(app.entries.count == 2 && [app.entries[0][@"like"] isEqual:@2], @"filled favorite from animated icon");
        [app emit:@"like" index:0];
    });
    step(.6, ^{
        check(app.entries.count == 2 && [app.entries[0][@"like"] isEqual:@1], @"unliked track stays in place");
        [app emit:@"like" index:0];
    });
    step(.6, ^{
        check([app.entries[0][@"like"] isEqual:@2], @"restore with second click");
        [app emit:@"like" index:1];
    });
    step(.6, ^{
        check(app.entries.count == 2 && [app.entries[1][@"like"] isEqual:@1], @"keep row removed by service");
        [app.catalogue evaluateJavaScript:@"addTracks(84)" completionHandler:nil];
    });
    step(0.65, ^{
        check(app.entries.count == 30, @"initial 30 favorites");
        [app.document scrollPoint:NSMakePoint(0,NSHeight(app.document.bounds))];
    });
    step(.7, ^{
        check(app.entries.count == 60 && app.scroll.documentVisibleRect.origin.y > 0, @"append the next 30 without losing position");
        [app.document scrollPoint:NSMakePoint(0,NSHeight(app.document.bounds))];
    });
    step(.7, ^{
        check(app.entries.count == 86 && !app.more && !app.paging, @"partial final batch and end of favorites");
        NSView *list = nil;
        for (NSView *v in app.document.subviews) if ([v isKindOfClass:NSClassFromString(@"TrackList")]) list = v;
        check(list.subviews.count > 0 && list.subviews.count < 30, @"only visible rows mounted");
        [app emit:@"like" index:1];
    });
    step(1.35, ^{
        check([app.route[@"path"] isEqual:@"/track/11"] && app.detailLike == 2, @"restore detached track from native detail");
        [app emit:@"collection" index:0];
    });
    step(1.0, ^{
        NSScrollView *shelf = nil;
        for (NSView *v in app.document.subviews) if ([v isKindOfClass:NSScrollView.class]) shelf = (NSScrollView *)v;
        check(shelf && NSWidth(shelf.documentView.frame)>NSWidth(shelf.bounds), @"horizontal playlist shelf");
        [shelf.documentView scrollPoint:NSMakePoint(130,0)];
        check(shelf.documentVisibleRect.origin.x == 130, @"playlist shelf scrolls independently");
        NSUInteger playlist = [[app.entries valueForKey:@"path"] indexOfObject:@"/playlist/0"];
        check(playlist < app.entries.count && [app.entries[playlist][@"like"] isEqual:@2], @"collection playlist heart filled");
        [app emit:@"like" index:playlist];
    });
    step(1.35, ^{
        check([app.route[@"path"] isEqual:@"/playlist/0"] && app.detailLike == 1, @"playlist changes through native detail");
        [app emit:@"notifications" index:0];
    });
    step(1.0, ^{
        check(!app.web && app.entries.count == 1 && [app.entries.firstObject[@"group"] isEqual:@"В этом месяце"], @"native notifications group");
        check([app.entries.firstObject[@"kind"] integerValue] == 2 && [app.entries.firstObject[@"playable"] boolValue], @"one playable release per notification");
        [app emit:@"like" index:0];
    });
    step(0.8, ^{
        check([app.entries.firstObject[@"like"] integerValue] == 2, @"like confirmed by fixture");
        [app emit:@"noticeTab" index:2];
    });
    step(0.8, ^{
        check(!app.web && app.notificationTab == 2 && [app.entries.firstObject[@"kind"] integerValue] == 5, @"filter notifications");
        [app emit:@"home" index:0];
    });
    step(1.0, ^{
        check(!app.flowPanel && [app.route[@"page"] isEqual:@0], @"quick flow on home");
        [app emit:@"flowMood" index:300 * 1001 + 400];
        [app emit:@"flowPopularity" index:200];
    });
    step(1.0, ^{
        check(!app.flowPanel && fabs([app.flowSettings[@"x"] doubleValue]-.3)<.03 &&
            fabs([app.flowSettings[@"popularity"] doubleValue]-.2)<.01, @"quick flow edits without modal");
        [app emit:@"flowOpen" index:0];
    });
    step(1.7, ^{
        check(!app.web && app.flowPanel.visible && [app.route[@"page"] isEqual:@0] && [app.flowSettings[@"options"] count] == 4, @"native flow settings");
        [app emit:@"flowMood" index:700 * 1001 + 250];
        [app emit:@"flowPopularity" index:800];
    });
    step(0.8, ^{
        check(fabs([app.flowSettings[@"x"] doubleValue]-.7) < .02 && fabs([app.flowSettings[@"y"] doubleValue]-.25) < .02, @"mood from page");
        check(fabs([app.flowSettings[@"popularity"] doubleValue]-.8)<.01, @"popularity from page");
        [app emit:@"flowExpand" index:0];
    });
    step(0.8, ^{
        check([app.flowSettings[@"modal"] boolValue], @"open genre and language choices");
        NSView *footer = app.flowPanel.contentView.subviews.lastObject;
        check(footer.subviews.count == 2 && NSContainsRect(app.flowPanel.contentView.bounds, footer.frame),
            @"apply and reset stay visible while scrolling");
        [app emit:@"flowChoice" index:1];
    });
    step(0.8, ^{
        check([app.flowSettings[@"options"][1][@"selected"] boolValue], @"genre accepted");
        [app emit:@"flowReset" index:0];
    });
    step(0.8, ^{
        check(![app.flowSettings[@"options"][1][@"selected"] boolValue], @"reset accepted");
        [app emit:@"flowChoice" index:3];
    });
    step(0.8, ^{
        check([app.flowSettings[@"options"][3][@"selected"] boolValue], @"selected language read from nested radio button");
        [app emit:@"flowApply" index:0];
    });
    step(0.8, ^{
        check(![app.flowSettings[@"modal"] boolValue], @"apply settings before playback");
        [app emit:@"flow" index:0];
    });
    step(1.0, ^{
        check(!app.web && [app.playback[@"playing"] boolValue] && [app.route[@"page"] integerValue]==0, @"configured stream plays fixture");
        [app emit:@"settings" index:0];
    });
    step(.5, ^{
        check([app.route[@"page"] isEqual:@16] && app.audio == app.catalogue && app.eqButtons.count == 8,
            @"offline equalizer keeps the player mounted");
        [app.eqButtons[1] performClick:nil];
    });
    step(.6, ^{
        check(app.eqEnabled && app.eqActive == 1 && [app.gains[0] isEqual:@6], @"bass preset attached to playing audio");
        [app loadEqualizer];
        check(app.eqEnabled && [app.gains[0] isEqual:@6], @"preset persisted");
        app.eqSwitch.state = NSControlStateValueOff;
        [app.eqSwitch sendAction:app.eqSwitch.action to:app];
    });
    step(.6, ^{
        check(!app.eqEnabled && app.eqActive == 1 && [app.playback[@"playing"] boolValue], @"EQ bypass without stopping playback");
        NSURL *url = [NSBundle.mainBundle URLForResource:@"Equalizer" withExtension:@"js"];
        NSString *code = [[NSString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding error:nil] stringByAppendingString:
            @"async function measure(freq,db){ const ctx=new OfflineAudioContext(1,24000,48000);"
            @"const osc=ctx.createOscillator(), eq=makeEqualizer(ctx); osc.frequency.value=freq;"
            @"eq.set([db,0,0,0,0,0],true); osc.connect(eq.input); osc.start();"
            @"const buf=(await ctx.startRendering()).getChannelData(0);"
            @"return Math.sqrt(buf.slice(12000).reduce((a,v)=>a+v*v,0)/12000); }"
            @"return [await measure(30,0),await measure(30,-12),await measure(3000,-12)]"];
        [app.audio callAsyncJavaScript:code arguments:@{} inFrame:nil inContentWorld:app.world completionHandler:^(NSArray *r,NSError *error) {
            check(!error && r.count == 3, @"rendered test signal offline");
            NSLog(@"RMS: %.3f %.3f %.3f",[r[0] doubleValue],[r[1] doubleValue],[r[2] doubleValue]);
            check([r[0] doubleValue] > .69 && [r[1] doubleValue] < .24 && [r[2] doubleValue] > .69,
                @"bass cut attenuates 30 Hz and preserves 3 kHz");
            exit(0);
        }];
        after(6, ^{check(NO,@"offline render timeout");});
    });
    runNext();
}
