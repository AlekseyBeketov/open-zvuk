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
        [app emit:@"save" index:0];
        [app emit:@"play" index:0];
    });
    after(2.1, ^{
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
        exit(0);
    });
}
