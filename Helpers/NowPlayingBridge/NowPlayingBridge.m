// NowPlayingBridge — loaded by /usr/bin/perl (see now-playing.pl).
// Since macOS 15.4 mediaremoted only answers Now Playing queries from
// Apple-signed clients; perl is one of them, so this small library runs inside
// it and relays MediaRemote to NotchOS as JSON lines on stdout.
#import <AppKit/AppKit.h>
#include <dlfcn.h>
#include <stdlib.h>
#include <unistd.h>

typedef void (*RegisterFn)(dispatch_queue_t);
typedef void (*GetInfoFn)(dispatch_queue_t, void (^)(NSDictionary *));
typedef void (*GetPlayingFn)(dispatch_queue_t, void (^)(bool));
typedef void (*GetClientFn)(dispatch_queue_t, void (^)(id));
typedef bool (*SendCommandFn)(int, id);
typedef void (*SetElapsedFn)(double);

static void *mediaRemote(void) {
    static void *handle;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        handle = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW);
    });
    return handle;
}

static void *symbol(const char *name) {
    void *handle = mediaRemote();
    return handle ? dlsym(handle, name) : NULL;
}

static void writeLine(NSDictionary *object) {
    NSData *json = [NSJSONSerialization dataWithJSONObject:object options:0 error:nil];
    if (!json) return;
    fwrite(json.bytes, 1, json.length, stdout);
    fputc('\n', stdout);
    fflush(stdout);
}

static NSString *lastArtworkSignature;

static void emitSnapshot(void) {
    GetInfoFn getInfo = (GetInfoFn)symbol("MRMediaRemoteGetNowPlayingInfo");
    GetPlayingFn getPlaying = (GetPlayingFn)symbol("MRMediaRemoteGetNowPlayingApplicationIsPlaying");
    GetClientFn getClient = (GetClientFn)symbol("MRMediaRemoteGetNowPlayingClient");
    if (!getInfo || !getPlaying || !getClient) {
        writeLine(@{ @"error" : @"MediaRemote unavailable" });
        return;
    }
    dispatch_queue_t queue = dispatch_get_main_queue();
    getInfo(queue, ^(NSDictionary *info) {
        getPlaying(queue, ^(bool playing) {
            getClient(queue, ^(id client) {
                NSString *title = info[@"kMRMediaRemoteNowPlayingInfoTitle"];
                if (title.length == 0) {
                    lastArtworkSignature = nil;
                    writeLine(@{ @"empty" : @YES });
                    return;
                }
                NSMutableDictionary *out = [NSMutableDictionary dictionary];
                out[@"title"] = title;
                out[@"playing"] = @(playing);
                out[@"artist"] = info[@"kMRMediaRemoteNowPlayingInfoArtist"] ?: @"";
                out[@"album"] = info[@"kMRMediaRemoteNowPlayingInfoAlbum"] ?: @"";
                out[@"duration"] = info[@"kMRMediaRemoteNowPlayingInfoDuration"] ?: @0;
                out[@"elapsed"] = info[@"kMRMediaRemoteNowPlayingInfoElapsedTime"] ?: @0;
                out[@"rate"] = info[@"kMRMediaRemoteNowPlayingInfoPlaybackRate"] ?: @0;
                NSDate *timestamp = info[@"kMRMediaRemoteNowPlayingInfoTimestamp"];
                out[@"timestamp"] = @(timestamp ? timestamp.timeIntervalSince1970 : NSDate.date.timeIntervalSince1970);
                if ([client respondsToSelector:@selector(parentApplicationBundleIdentifier)]) {
                    NSString *parent = [client performSelector:@selector(parentApplicationBundleIdentifier)];
                    if (parent.length) out[@"parentBundle"] = parent;
                }
                if ([client respondsToSelector:@selector(bundleIdentifier)]) {
                    NSString *bundle = [client performSelector:@selector(bundleIdentifier)];
                    if (bundle.length) out[@"bundle"] = bundle;
                }
                // Artwork is only sent when it changes; the app keeps the previous one.
                NSData *artwork = info[@"kMRMediaRemoteNowPlayingInfoArtworkData"];
                NSString *signature = artwork
                    ? [NSString stringWithFormat:@"%lu-%lu", (unsigned long)artwork.length, (unsigned long)artwork.hash]
                    : @"none";
                if (![signature isEqualToString:lastArtworkSignature]) {
                    lastArtworkSignature = signature;
                    out[@"artwork"] = artwork ? [artwork base64EncodedStringWithOptions:0] : @"";
                }
                writeLine(out);
            });
        });
    });
}

static void scheduleSnapshot(void) {
    // MediaRemote posts bursts of notifications for a single change.
    static dispatch_block_t pending;
    if (pending) dispatch_block_cancel(pending);
    pending = dispatch_block_create(0, ^{ emitSnapshot(); });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 60 * NSEC_PER_MSEC), dispatch_get_main_queue(), pending);
}

static void exitWithParent(void) {
    pid_t parent = getppid();
    static dispatch_source_t source;
    source = dispatch_source_create(DISPATCH_SOURCE_TYPE_PROC, (uintptr_t)parent, DISPATCH_PROC_EXIT, dispatch_get_main_queue());
    dispatch_source_set_event_handler(source, ^{ exit(0); });
    dispatch_resume(source);
}

__attribute__((visibility("default"))) void notchos_stream(void) {
    RegisterFn registerFn = (RegisterFn)symbol("MRMediaRemoteRegisterForNowPlayingNotifications");
    if (!registerFn) {
        writeLine(@{ @"error" : @"MediaRemote unavailable" });
        exit(1);
    }
    exitWithParent();
    registerFn(dispatch_get_main_queue());
    NSArray *names = @[
        @"kMRMediaRemoteNowPlayingInfoDidChangeNotification",
        @"kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification",
        @"kMRMediaRemoteNowPlayingApplicationDidChangeNotification",
    ];
    for (NSString *name in names) {
        [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:nil
                                                    usingBlock:^(NSNotification *note) { scheduleSnapshot(); }];
    }
    emitSnapshot();
    // Commands arrive on stdin, one per line: "send <n>" or "seek <seconds>".
    dispatch_source_t input = dispatch_source_create(DISPATCH_SOURCE_TYPE_READ, STDIN_FILENO, 0, dispatch_get_main_queue());
    dispatch_source_set_event_handler(input, ^{
        char buffer[256];
        ssize_t count = read(STDIN_FILENO, buffer, sizeof(buffer) - 1);
        if (count <= 0) exit(0);
        buffer[count] = 0;
        for (NSString *line in [@(buffer) componentsSeparatedByString:@"\n"]) {
            NSArray *parts = [line componentsSeparatedByString:@" "];
            if (parts.count != 2) continue;
            if ([parts[0] isEqualToString:@"send"]) {
                SendCommandFn send = (SendCommandFn)symbol("MRMediaRemoteSendCommand");
                if (send) send([parts[1] intValue], nil);
            } else if ([parts[0] isEqualToString:@"seek"]) {
                SetElapsedFn seek = (SetElapsedFn)symbol("MRMediaRemoteSetElapsedTime");
                if (seek) seek([parts[1] doubleValue]);
            }
        }
    });
    dispatch_resume(input);
    static id keepAlive;
    keepAlive = input;
    CFRunLoopRun();
}
