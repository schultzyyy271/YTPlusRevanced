#import <CommonCrypto/CommonDigest.h>
#import "RYD_Compat.h"
#import <Foundation/Foundation.h>
#import <HBLog.h>
#import "Settings.h"
#import "Shared.h"

static NSString *getUserID() {
    return [[NSUserDefaults standardUserDefaults] stringForKey:UserIDKey];
}

static BOOL isRegistered() {
    return [[NSUserDefaults standardUserDefaults] boolForKey:RegistrationConfirmedKey];
}

static int toRYDLikeStatus(YTLikeStatus likeStatus) {
    switch (likeStatus) {
        case YTLikeStatusLike:
            return 1;
        case YTLikeStatusDislike:
            return -1;
        default:
            return 0;
    }
}

static const char *charset = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789";

// Ported to objc from RYD browser extension
static NSString *generateUserID() {
    NSString *existingID = getUserID();
    if (existingID) return existingID;
    HBLogDebug(@"%@", @"generateUserID()");
    char userID[36 + 1];
    for (int i = 0; i < 36; ++i)
        userID[i] = charset[arc4random_uniform(62)];
    userID[36] = '\0';
    NSString *result = [NSString stringWithUTF8String:userID];
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setObject:result forKey:UserIDKey];
    [defaults synchronize];
    return result;
}

// Ported to objc from RYD browser extension
static int countLeadingZeroes(uint8_t *hash) {
    int zeroes = 0;
    int value = 0;
    for (int i = 0; i < CC_SHA512_DIGEST_LENGTH; i++) {
        value = hash[i];
        if (value == 0)
            zeroes += 8;
        else {
            int count = 1;
            if (value >> 4 == 0) {
                count += 4;
                value <<= 4;
            }
            if (value >> 6 == 0) {
                count += 2;
                value <<= 2;
            }
            zeroes += count - (value >> 7);
            break;
        }
    }
    return zeroes;
}

void fetch(
    NSString *endpoint,
    NSString *method,
    NSDictionary *body,
    void (^dataHandler)(NSDictionary *data),
    BOOL (^responseCodeHandler)(NSUInteger responseCode),
    void (^networkErrorHandler)(void),
    void (^dataErrorHandler)(void)
) {
    HBLogDebug(@"fetch() (%@, %@)", endpoint, method);
    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"%@%@", @"https://returnyoutubedislikeapi.com", endpoint]];
    NSURLSession *session = [NSURLSession sharedSession];
    NSMutableURLRequest *urlRequest = [NSMutableURLRequest requestWithURL:url];
    urlRequest.HTTPMethod = method;
    if (body) {
        [urlRequest setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
        NSError *error = nil;
        NSData *data = [NSJSONSerialization dataWithJSONObject:body options:NSJSONWritingPrettyPrinted error:&error];
        if (error) {
            if (dataErrorHandler) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    dataErrorHandler();
                });
            }
            return;
        }
        HBLogDebug(@"fetch() POST body: %@", [NSJSONSerialization JSONObjectWithData:data options:kNilOptions error:nil]);
        urlRequest.HTTPBody = data;
    } else
        [urlRequest setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    [[session dataTaskWithRequest:urlRequest completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSHTTPURLResponse *httpResponse = (NSHTTPURLResponse *)response;
        NSUInteger responseCode = [httpResponse statusCode];
        if (responseCodeHandler) {
            if (!responseCodeHandler(responseCode))
                return;
        }
        if (error || responseCode != 200) {
            HBLogDebug(@"fetch() error requesting: %@ (%lu)", error, responseCode);
            if (networkErrorHandler) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    networkErrorHandler();
                });
            }
            return;
        }
        NSError *jsonError;
        NSDictionary *myData = [NSJSONSerialization JSONObjectWithData:data options:NSJSONReadingFragmentsAllowed error:&jsonError];
        if (jsonError) {
            HBLogDebug(@"fetch() error decoding response: %@", jsonError);
            if (dataErrorHandler) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    dataErrorHandler();
                });
            }
            return;
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            dataHandler(myData);
        });
    }] resume];
}

// Ported to objc from RYD browser extension. Hashes up to a few hundred thousand times: keep it off the main thread.
static NSString *solvePuzzle(NSDictionary *data) {
    if (![data isKindOfClass:[NSDictionary class]] || ![data[@"challenge"] isKindOfClass:[NSString class]]) return nil;
    NSString *solution = nil;
    int difficulty = [data[@"difficulty"] intValue];
    NSData *challenge = [[NSData alloc] initWithBase64EncodedString:data[@"challenge"] options:0];
    if (challenge.length < 16) return nil;
    uint8_t buffer[20];   // little-endian nonce, then the challenge
    memcpy(buffer + 4, challenge.bytes, 16);
    uint32_t maxCount = (1u << difficulty) * 3;
    for (uint32_t i = 0; i < maxCount; ++i) {
        memcpy(buffer, &i, 4);
        uint8_t hash[CC_SHA512_DIGEST_LENGTH] = {0};
        CC_SHA512(buffer, 20, hash);
        if (countLeadingZeroes(hash) >= difficulty) {
            solution = [[NSData dataWithBytes:buffer length:4] base64EncodedStringWithOptions:0];
            HBLogDebug(@"solvePuzzle() success (%@)", solution);
            break;
        }
    }
    if (!solution)
        HBLogDebug(@"%@", @"solvePuzzle() failed");
    return solution;
}

// Ported to objc from RYD browser extension
static void registerUser() {
    NSString *userId = generateUserID();
    HBLogDebug(@"registerUser() (%@)", userId);
    NSString *puzzleEndpoint = [NSString stringWithFormat:@"/puzzle/registration?userId=%@", userId];
    fetch(
        puzzleEndpoint,
        @"GET",
        nil,
        ^(NSDictionary *data) {
            dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
                NSString *solution = solvePuzzle(data);
                if (!solution) {
                    HBLogDebug(@"%@", @"registerUser() skipped");
                    return;
                }
                fetch(
                    puzzleEndpoint,
                    @"POST",
                    @{ @"solution": solution },
                    ^(NSDictionary *data) {
                        if ([data isKindOfClass:[NSNumber class]] && ![(NSNumber *)data boolValue]) {
                            HBLogDebug(@"%@", @"registerUser() failed");
                            return;
                        }
                        if (!isRegistered()) {
                            [[NSUserDefaults standardUserDefaults] setBool:YES forKey:RegistrationConfirmedKey];
                            [[NSUserDefaults standardUserDefaults] synchronize];
                        }
                        HBLogDebug(@"registerUser() success or already registered: %@", data);
                    },
                    NULL,
                    ^() {
                        HBLogDebug(@"%@", @"registerUser() puzzle failed (network)");
                    },
                    ^() {
                        HBLogDebug(@"%@", @"registerUser() puzzle failed (data)");
                    }
                );
            });
        },
        NULL,
        ^() {
            HBLogDebug(@"%@", @"registerUser() failed (network)");
        },
        ^() {
            HBLogDebug(@"%@", @"registerUser() failed (data)");
        }
    );
}

// Ported to objc from RYD browser extension
void _sendVote(NSString *videoId, YTLikeStatus s, int retryCount) {
    if (retryCount <= 0) return;
    NSString *userId = getUserID();
    if (!userId || !isRegistered()) {
        registerUser();
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            _sendVote(videoId, s, retryCount - 1);
        });
        return;
    }
    int likeStatus = toRYDLikeStatus(s);
    HBLogDebug(@"sendVote(%@, %d)", videoId, likeStatus);
    fetch(
        @"/interact/vote",
        @"POST",
        @{
            @"userId": userId,
            @"videoId": videoId,
            @"value": @(likeStatus)
        },
        ^(NSDictionary *data) {
            dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
                NSString *solution = solvePuzzle(data);
                if (!solution) {
                    HBLogDebug(@"%@", @"sendVote() skipped");
                    return;
                }
                fetch(
                    @"/interact/confirmVote",
                    @"POST",
                    @{
                        @"userId": userId,
                        @"videoId": videoId,
                        @"solution": solution
                    },
                    ^(NSDictionary *data) {
                        HBLogDebug(@"%@", @"sendVote() success");
                    },
                    NULL,
                    ^() {
                        HBLogDebug(@"%@", @"sendVote() confirm failed (network)");
                    },
                    ^() {
                        HBLogDebug(@"%@", @"sendVote() confirm failed (data)");
                    }
                );
            });
        },
        ^BOOL(NSUInteger responseCode) {
            if (responseCode == 401) {
                HBLogDebug(@"%@", @"sendVote() error 401, trying again");
                dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
                    registerUser();
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                        _sendVote(videoId, s, retryCount - 1);
                    });
                });
                return NO;
            }
            return YES;
        },
        ^() {
            HBLogDebug(@"%@", @"sendVote() failed (network)");
        },
        ^() {
            HBLogDebug(@"%@", @"sendVote() failed (data)");
        }
    );
}

void sendVote(NSString *videoId, YTLikeStatus s) {
    _sendVote(videoId, s, maxRetryCount);
}

%ctor {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if (![defaults boolForKey:DidResetUserIDKey]) {
        [defaults setBool:YES forKey:DidResetUserIDKey];
        NSString *userID = [defaults stringForKey:UserIDKey];
        if ([userID containsString:@"+"] || [userID containsString:@"/"]) {
            [defaults removeObjectForKey:UserIDKey];
            [defaults removeObjectForKey:RegistrationConfirmedKey];
        }
        [defaults synchronize];
    }
}
