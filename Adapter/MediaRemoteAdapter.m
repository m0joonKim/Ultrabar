// Reads the Mac's Now Playing for Ultrabar.
//
// Since macOS 15.4 the private MediaRemote framework answers only Apple's own
// programs. /usr/bin/perl is one of them, so Ultrabar runs perl, which loads
// this library and calls one of its functions:
//
//   /usr/bin/perl -e '<loader>' MediaRemoteAdapter.dylib ultrabar_stream
//
// ultrabar_stream  Writes a JSON line for what each app is playing, and
//                  another each time that changes, until Ultrabar quits.
// ultrabar_send    Sends the command in ULTRABAR_COMMAND (a MediaRemote
//                  command number, such as 2 for play/pause) and returns.
//                  It reaches the "active" app only: commands aimed at one
//                  app (MRMediaRemoteSendCommandToClient, …ToPlayer, …ToApp)
//                  were tried and still went to the active one.
//
// perl calls the functions as XSUBs; they leave perl's stack alone, which is
// fine for functions called without arguments whose result isn't used.

#import <Foundation/Foundation.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

typedef void (*GetClientsFunction)(dispatch_queue_t, void (^)(NSArray *));
typedef void (*GetClientFunction)(dispatch_queue_t, void (^)(id));
typedef id (*GetOriginFunction)(void);
typedef void (*GetInfoForPlayerFunction)(id, id, dispatch_queue_t, void (^)(NSDictionary *, void *));
typedef void (*GetStateForPlayerFunction)(id, dispatch_queue_t, void (^)(uint32_t));
typedef CFStringRef (*ClientStringFunction)(id);
typedef void (*RegisterFunction)(dispatch_queue_t);
typedef Boolean (*SendCommandFunction)(uint32_t, CFDictionaryRef);

static void *MediaRemote(const char *name) {
    static void *handle;
    if (!handle) handle = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY);
    return handle ? dlsym(handle, name) : NULL;
}

/// The app behind a client. A browser's tab plays through a helper, whose
/// parent is the browser.
static NSString *AppOf(id client) {
    ClientStringFunction parent = MediaRemote("MRNowPlayingClientGetParentAppBundleIdentifier");
    ClientStringFunction own = MediaRemote("MRNowPlayingClientGetBundleIdentifier");
    NSString *identifier = parent ? (__bridge NSString *)parent(client) : nil;
    if (!identifier && own) identifier = (__bridge NSString *)own(client);
    return identifier;
}

static NSString *lastLine;

static void Emit(NSDictionary *report) {
    NSData *json = [NSJSONSerialization dataWithJSONObject:report options:0 error:nil];
    if (!json) return;
    NSString *line = [[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding];
    if ([line isEqualToString:lastLine]) return;
    lastLine = line;
    fwrite(json.bytes, 1, json.length, stdout);
    fputc('\n', stdout);
    fflush(stdout);
}

/// Writes one line: every app that has something to play, and which of
/// them MediaRemote's commands go to.
///
///   {"active": "com.google.Chrome", "sources": [{"app": …, "title": …,
///    "artist": …, "album": …, "artwork": base64, "playing": true}, …]}
static void Report(void) {
    GetClientsFunction getClients = MediaRemote("MRMediaRemoteGetNowPlayingClients");
    GetClientFunction getActive = MediaRemote("MRMediaRemoteGetNowPlayingClient");
    GetOriginFunction getOrigin = MediaRemote("MRMediaRemoteGetLocalOrigin");
    GetInfoForPlayerFunction getInfo = MediaRemote("MRMediaRemoteGetNowPlayingInfoForPlayer");
    GetStateForPlayerFunction getState = MediaRemote("MRMediaRemoteGetPlaybackStateForPlayer");
    Class playerPathClass = objc_getClass("MRPlayerPath");
    if (!getClients || !getActive || !getOrigin || !getInfo || !getState || !playerPathClass) return;

    dispatch_queue_t queue = dispatch_get_main_queue();
    NSMutableDictionary *report = [NSMutableDictionary dictionary];
    getActive(queue, ^(id active) {
        if (active) report[@"active"] = AppOf(active);
        getClients(queue, ^(NSArray *clients) {
            id origin = getOrigin();
            dispatch_group_t group = dispatch_group_create();
            NSMutableArray *sources = [NSMutableArray array];
            for (id client in clients) {
                NSString *app = AppOf(client);
                if (!app) continue;
                id path = ((id (*)(id, SEL, id, id, id))objc_msgSend)(
                    [playerPathClass alloc], @selector(initWithOrigin:client:player:), origin, client, nil);
                NSMutableDictionary *source = [NSMutableDictionary dictionaryWithObject:app forKey:@"app"];
                [sources addObject:source];
                dispatch_group_enter(group);
                getInfo(path, nil, queue, ^(NSDictionary *info, void *error) {
                    NSString *title = info[@"kMRMediaRemoteNowPlayingInfoTitle"];
                    if ([title isKindOfClass:NSString.class] && title.length > 0) {
                        source[@"title"] = title;
                        NSString *artist = info[@"kMRMediaRemoteNowPlayingInfoArtist"];
                        NSString *album = info[@"kMRMediaRemoteNowPlayingInfoAlbum"];
                        NSData *artwork = info[@"kMRMediaRemoteNowPlayingInfoArtworkData"];
                        if ([artist isKindOfClass:NSString.class]) source[@"artist"] = artist;
                        if ([album isKindOfClass:NSString.class]) source[@"album"] = album;
                        if ([artwork isKindOfClass:NSData.class]) source[@"artwork"] = [artwork base64EncodedStringWithOptions:0];
                    }
                    dispatch_group_leave(group);
                });
                dispatch_group_enter(group);
                getState(path, queue, ^(uint32_t state) {
                    source[@"playing"] = @((BOOL)(state == 1));
                    dispatch_group_leave(group);
                });
            }
            dispatch_group_notify(group, queue, ^{
                report[@"sources"] = [sources filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"title != nil"]];
                Emit(report);
            });
        });
    });
}

void ultrabar_stream(void *unused) {
    RegisterFunction registerForNotifications = MediaRemote("MRMediaRemoteRegisterForNowPlayingNotifications");
    if (!registerForNotifications) exit(1);
    registerForNotifications(dispatch_get_main_queue());

    // Changes come in bursts; one report follows each burst.
    __block BOOL pending = NO;
    void (^changed)(NSNotification *) = ^(NSNotification *note) {
        if (pending) return;
        pending = YES;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 150 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
            pending = NO;
            Report();
        });
    };
    for (NSString *name in @[
        @"kMRMediaRemoteNowPlayingInfoDidChangeNotification",
        @"kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification",
        @"kMRMediaRemoteNowPlayingApplicationDidChangeNotification",
    ]) {
        [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:NSOperationQueue.mainQueue usingBlock:changed];
    }

    // Ends with Ultrabar, should it quit without stopping this.
    pid_t parent = getppid();
    dispatch_source_t timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
    dispatch_source_set_timer(timer, DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC, NSEC_PER_SEC);
    dispatch_source_set_event_handler(timer, ^{
        if (getppid() != parent) exit(0);
        // Changes are announced for the app commands go to, not the others.
        Report();
    });
    dispatch_resume(timer);

    Report();
    CFRunLoopRun();
}

void ultrabar_send(void *unused) {
    SendCommandFunction send = MediaRemote("MRMediaRemoteSendCommand");
    const char *command = getenv("ULTRABAR_COMMAND");
    if (!send || !command) exit(1);
    Boolean sent = send((uint32_t)strtoul(command, NULL, 10), NULL);
    // The command goes out asynchronously; leaving at once can drop it.
    CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.5, false);
    exit(sent ? 0 : 1);
}
