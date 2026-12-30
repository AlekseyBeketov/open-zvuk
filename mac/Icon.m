#import <AppKit/AppKit.h>

int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc != 2) return 1;
        for (int size = 16; size <= 1024; size *= 2) {
            NSBitmapImageRep *bitmap = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
                pixelsWide:size pixelsHigh:size bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES
                isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:32];
            [NSGraphicsContext saveGraphicsState];
            NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithBitmapImageRep:bitmap];
            NSAffineTransform *transform = [NSAffineTransform transform];
            [transform scaleBy:size / 1024.0];
            [transform concat];
            NSBezierPath *path = [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(70,70,884,884) xRadius:208 yRadius:208];
            NSGradient *gradient = [[NSGradient alloc] initWithColors:@[
                [NSColor colorWithSRGBRed:.018 green:.25 blue:.21 alpha:1],
                [NSColor colorWithSRGBRed:.025 green:.62 blue:.36 alpha:1],
                [NSColor colorWithSRGBRed:.51 green:.91 blue:.35 alpha:1]]];
            [gradient drawInBezierPath:path angle:56];
            [NSColor.whiteColor setFill];
            CGFloat peaks[] = {144,326,540,290,430,210,110};
            for (int i=0; i<7; i++) {
                NSRect rect = NSMakeRect(209+90*i, 512-peaks[i]/2, 66, peaks[i]);
                [[NSBezierPath bezierPathWithRoundedRect:rect xRadius:33 yRadius:33] fill];
            }
            [NSGraphicsContext restoreGraphicsState];
            NSData *png = [bitmap representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
            for (int scale = 1; scale<=2; scale++) {
                int points = size/scale;
                if (points == 8 || points == 64 || points > 512) continue;
                NSString *file = [NSString stringWithFormat:@"%s/icon_%dx%d%@.png", argv[1], points, points, scale==2?@"@2x":@""];
                if (![png writeToFile:file atomically:YES]) return 2;
            }
        }
    }
    return 0;
}
