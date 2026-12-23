#import "SignpostTap.h"
#import <dlfcn.h>

// The parts of LoggingSupport used here, declared because the framework ships no headers. Checked at run time before use.
@interface NSObject (LoggingSupport)
+ (id)liveLocalStore;
- (void)prepareWithCompletionHandler:(void (^)(id source, NSError *error))handler;
- (id)initWithLiveSource:(id)source;
- (void)setFlags:(NSUInteger)flags;
- (void)setFilterPredicate:(NSPredicate *)predicate;
- (void)setEventHandler:(void (^)(id event))handler;
// The arguments are not all objects: untyped pointers keep ARC from retaining them.
- (void)setInvalidationHandler:(void (^)(void *stream, NSUInteger reason, void *info))handler;
- (void)activate;
- (void)invalidate;
@end

static const NSUInteger kStreamSignposts = 0x20;
static const NSUInteger kSignpostEvent = 0x600;

@implementation SignpostTap {
    id _stream;
}

- (instancetype)init {
    if ((self = [super init])) _invalidation = -1;
    return self;
}

static BOOL fail(NSError **error, NSString *why) {
    if (error) *error = [NSError errorWithDomain:@"SignpostTap" code:1 userInfo:@{NSLocalizedDescriptionKey : why}];
    return NO;
}

- (BOOL)startWithSubsystem:(NSString *)subsystem
                   handler:(void (^)(NSString *, int32_t, uint64_t))handler
                     error:(NSError **)error {
    dlopen("/System/Library/PrivateFrameworks/LoggingSupport.framework/LoggingSupport", RTLD_NOW);
    Class storeClass = NSClassFromString(@"OSLogEventLiveStore"), streamClass = NSClassFromString(@"OSLogEventLiveStream");
    if (![storeClass respondsToSelector:@selector(liveLocalStore)] || ![storeClass instancesRespondToSelector:@selector(prepareWithCompletionHandler:)])
        return fail(error, @"this macOS has no live log store");
    for (NSString *name in @[ @"initWithLiveSource:", @"setFlags:", @"setFilterPredicate:", @"setEventHandler:", @"setInvalidationHandler:", @"activate", @"invalidate" ]) {
        if (![streamClass instancesRespondToSelector:NSSelectorFromString(name)])
            return fail(error, [NSString stringWithFormat:@"the live log stream of this macOS has no %@", name]);
    }

    dispatch_semaphore_t prepared = dispatch_semaphore_create(0);
    __block id source = nil;
    __block NSError *refusal = nil;
    [[storeClass liveLocalStore] prepareWithCompletionHandler:^(id found, NSError *why) {
        source = found;
        refusal = why;
        dispatch_semaphore_signal(prepared);
    }];
    if (dispatch_semaphore_wait(prepared, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC)) != 0) return fail(error, @"the live log store does not answer");
    if (!source) return fail(error, refusal.localizedDescription ?: @"the live log store refused");

    id stream = [[streamClass alloc] initWithLiveSource:source];
    [stream setFlags:kStreamSignposts];
    [stream setFilterPredicate:[NSPredicate predicateWithFormat:@"subsystem == %@", subsystem]];
    __weak SignpostTap *tap = self;
    [stream setInvalidationHandler:^(void *s, NSUInteger reason, void *info) {
        SignpostTap *strong = tap;
        if (strong) strong->_invalidation = (NSInteger)reason;
    }];
    [stream setEventHandler:^(id event) {
        // Key-value coding throws on a property that is gone: a missing signpost then fails the caller's proof, not the process.
        @try {
            if ([[event valueForKey:@"type"] unsignedIntegerValue] != kSignpostEvent) return;
            NSString *name = [event valueForKey:@"signpostName"];
            if (![name isKindOfClass:NSString.class]) return;
            handler([name copy], [[event valueForKey:@"processIdentifier"] intValue], [[event valueForKey:@"machContinuousTimestamp"] unsignedLongLongValue]);
        } @catch (NSException *e) {}
    }];
    [stream activate];
    _stream = stream;
    return YES;
}

- (void)stop {
    [_stream invalidate];
    _stream = nil;
}

@end
