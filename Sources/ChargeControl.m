// Short-lived, unprivileged bridge to the system charge limit. Keep the private
// framework out of the launcher, and only request values advertised by this Mac.
#import <Foundation/Foundation.h>
#import <dlfcn.h>

@interface MiniChargeClient : NSObject
- (instancetype)initWithClientName:(NSString *)name;
- (BOOL)isMCLSupported;
- (NSArray<NSNumber *> *)availableChargeLimitsWithError:(NSError **)error;
- (NSUInteger)isMCLCurrentlyEnabled:(NSError **)error;
- (unsigned char)getMCLLimitWithError:(NSError **)error;
- (BOOL)setMCLLimit:(unsigned char)value error:(NSError **)error;
@end

static int failure(const char *reason) {
    fprintf(stderr, "%s\n", reason);
    return 1;
}

static int run(int argc, const char **argv) {
    if (argc != 2) return failure("usage");
    NSString *command = [NSString stringWithUTF8String:argv[1]];
    BOOL reading = [command isEqualToString:@"read"];
    NSArray *allowed = @[@80, @85, @90, @95, @100];
    NSNumber *requested = @(command.integerValue);
    if (!reading && (![allowed containsObject:requested] || ![requested.stringValue isEqual:command]))
        return failure("unsupported");
    if (!dlopen("/System/Library/PrivateFrameworks/PowerUI.framework/PowerUI", RTLD_LOCAL | RTLD_LAZY))
        return failure("unavailable");
    Class cls = NSClassFromString(@"PowerUISmartChargeClient");
    if (![cls instancesRespondToSelector:@selector(initWithClientName:)] ||
        ![cls instancesRespondToSelector:@selector(isMCLSupported)] ||
        ![cls instancesRespondToSelector:@selector(availableChargeLimitsWithError:)] ||
        ![cls instancesRespondToSelector:@selector(isMCLCurrentlyEnabled:)] ||
        ![cls instancesRespondToSelector:@selector(getMCLLimitWithError:)] ||
        ![cls instancesRespondToSelector:@selector(setMCLLimit:error:)])
        return failure("unavailable");
    MiniChargeClient *client = [[cls alloc] initWithClientName:@"Mini Whale"];
    if (![client isMCLSupported]) return failure("unsupported");
    NSError *error = nil;
    NSArray *options = [client availableChargeLimitsWithError:&error];
    if (error || ![options isKindOfClass:NSArray.class]) return failure("unavailable");
    NSMutableArray *values = [NSMutableArray array];
    for (NSNumber *n in allowed) if ([options containsObject:n]) [values addObject:n];
    if (values.count < 2 || ![values containsObject:@100]) return failure("unsupported");
    if (!reading) {
        if (![values containsObject:requested]) return failure("unsupported");
        if (![client setMCLLimit:requested.unsignedCharValue error:&error] || error)
            return failure("declined");
    }
    // The system service can take a moment to publish a new target.
    for (int attempt = 0; attempt < 9; attempt++) {
        if (attempt) [NSThread sleepForTimeInterval:0.2];
        NSUInteger mode = [client isMCLCurrentlyEnabled:&error];
        if (error) return failure("unavailable");
        NSNumber *limit = @([client getMCLLimitWithError:&error]);
        if (error || ![values containsObject:limit]) return failure("unavailable");
        if (!reading && (![requested isEqual:limit] || (requested.intValue < 100 && mode != 1))) continue;
        NSDictionary *data = @{@"values":values, @"limit":limit, @"mode":@(mode)};
        NSData *json = [NSJSONSerialization dataWithJSONObject:data options:0 error:&error];
        if (!json || error) return failure("unavailable");
        [[NSFileHandle fileHandleWithStandardOutput] writeData:json];
        return 0;
    }
    return failure("unconfirmed");
}

int main(int argc, const char **argv) {
    @autoreleasepool {
        @try {
            return run(argc, argv);
        } @catch (NSException *exception) {
            return failure("unavailable");
        }
    }
}
