#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// The signposts of one subsystem as they are posted, about 1 ms after the post, from the private LoggingSupport framework.
/// Nothing public delivers them live: `log stream` prints signposts only while another client has them switched on, and
/// OSLogStore and `log show` answer after 1 to 2 s.
@interface SignpostTap : NSObject

/// Starts delivering to `handler` (any thread, one call at a time): name, pid, mach_continuous_time ticks. NO with
/// `error` when this macOS no longer has the interface; the caller must also prove the tap with a signpost of its own.
- (BOOL)startWithSubsystem:(NSString *)subsystem
                   handler:(void (^)(NSString *name, int32_t pid, uint64_t ticks))handler
                     error:(NSError **)error;

/// The reason the system gave when it ended the stream by itself, or -1. An ended stream delivers nothing more.
@property (atomic, readonly) NSInteger invalidation;

- (void)stop;

@end

NS_ASSUME_NONNULL_END
