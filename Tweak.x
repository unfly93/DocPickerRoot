#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <dlfcn.h>
#import <os/log.h>

@interface DOCConcreteLocation : NSObject <NSSecureCoding, NSCopying>
@property (nonatomic, copy) NSString *sourceIdentifier;
@property (nonatomic, copy) NSString *originalSourceIdentifier;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, assign) BOOL canBeRestored;
- (instancetype)initWithSourceIdentifier:(NSString *)sourceIdentifier title:(NSString *)title;
- (instancetype)initWithSourceIdentifier:(NSString *)sourceIdentifier node:(id)node;
- (instancetype)initWithSourceIdentifier:(NSString *)sourceIdentifier fileProviderItem:(id)item;
@end

@interface DOCConfiguration : NSObject <NSSecureCoding, NSCopying>
@property (nonatomic, assign) BOOL restoreLastVisitedLocation;
@property (nonatomic, assign) BOOL saveLastVisitedLocation;
@property (nonatomic, strong) id defaultLocation;
@end

@interface DOCUserInterfaceState : NSObject <NSSecureCoding, NSCopying>
@property (nonatomic, strong) id mostRecentlyVisitedLocation;
@property (nonatomic, strong) id mostRecentEffectiveRootLocation;
@property (nonatomic, strong) id selectedTabIdentifier;
@end

@interface DOCUserInterfaceStateStore : NSObject
- (id)interfaceStateForConfiguration:(id)configuration;
- (id)mostRecentlyVisitedLocationForConfiguration:(id)configuration;
@end

static os_log_t DPRLog(void) {
    static os_log_t logObj = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        logObj = os_log_create("com.unfly.docpickerroot", "tweak");
    });
    return logObj;
}

static NSString *DPRResolveStringSymbol(const char *symbolName, NSString *fallback) {
    void *sym = dlsym(RTLD_DEFAULT, symbolName);
    if (sym) {
        NSString * __unsafe_unretained *strPtr = (NSString * __unsafe_unretained *)sym;
        if (*strPtr) {
            return *strPtr;
        }
    }
    return fallback;
}

static NSString *DPRLocalSourceIdentifier(void) {
    static NSString *cachedID = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        cachedID = [DPRResolveStringSymbol("DOCDocumentSourceIdentifierLocal",
                    DPRResolveStringSymbol("DOCLocalStorageFileProviderIdentifier",
                                           @"com.apple.FileProvider.LocalStorage")) copy];
    });
    return cachedID;
}

static NSString *DPRBrowseSourceIdentifier(void) {
    static NSString *cachedID = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        cachedID = [DPRResolveStringSymbol("DOCDocumentSourceIdentifierBrowseStartingPoints",
                                           @"com.apple.DocumentManager.browse") copy];
    });
    return cachedID;
}

static DOCConcreteLocation *DPRCreateLocalRootLocation(void) {
    @try {
        Class locClass = NSClassFromString(@"DOCConcreteLocation");
        if (!locClass) {
            return nil;
        }

        NSString *localID = DPRLocalSourceIdentifier();
        DOCConcreteLocation *loc = nil;

        if ([locClass instancesRespondToSelector:@selector(initWithSourceIdentifier:title:)]) {
            loc = [[locClass alloc] initWithSourceIdentifier:localID title:nil];
        } else if ([locClass instancesRespondToSelector:@selector(initWithSourceIdentifier:node:)]) {
            loc = [[locClass alloc] initWithSourceIdentifier:localID node:nil];
        } else if ([locClass instancesRespondToSelector:@selector(initWithSourceIdentifier:fileProviderItem:)]) {
            loc = [[locClass alloc] initWithSourceIdentifier:localID fileProviderItem:nil];
        } else {
            loc = [[locClass alloc] init];
            if (loc && [loc respondsToSelector:@selector(setSourceIdentifier:)]) {
                loc.sourceIdentifier = localID;
            }
        }

        if (loc) {
            if ([loc respondsToSelector:@selector(setOriginalSourceIdentifier:)]) {
                loc.originalSourceIdentifier = localID;
            }
            if ([loc respondsToSelector:@selector(setCanBeRestored:)]) {
                loc.canBeRestored = YES;
            }
        }
        return loc;
    } @catch (NSException *ex) {
        os_log_error(DPRLog(), "[DocPickerRoot] DPRCreateLocalRootLocation exception: %{public}@", ex);
        return nil;
    }
}

static NSData *DPRArchivedLocalRootLocationData(void) {
    static NSData *cachedData = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        @try {
            DOCConcreteLocation *loc = DPRCreateLocalRootLocation();
            if (!loc) {
                return;
            }
            NSError *err = nil;
            NSData *data = [NSKeyedArchiver archivedDataWithRootObject:loc
                                               requiringSecureCoding:YES
                                                               error:&err];
            if (!data) {
                err = nil;
                data = [NSKeyedArchiver archivedDataWithRootObject:loc
                                             requiringSecureCoding:NO
                                                             error:&err];
            }
            if (data) {
                cachedData = data;
            } else {
                os_log_error(DPRLog(), "[DocPickerRoot] Failed to archive DOCConcreteLocation: %{public}@", err);
            }
        } @catch (NSException *ex) {
            os_log_error(DPRLog(), "[DocPickerRoot] DPRArchivedLocalRootLocationData exception: %{public}@", ex);
        }
    });
    return cachedData;
}

static BOOL DPRFieldExpectsData(id target, const char *ivarName, id sampleValue, BOOL defaultToData) {
    if (sampleValue) {
        if ([sampleValue isKindOfClass:[NSData class]]) {
            return YES;
        }
        Class locClass = NSClassFromString(@"DOCConcreteLocation");
        if (locClass && [sampleValue isKindOfClass:locClass]) {
            return NO;
        }
    }

    if (target && ivarName) {
        Ivar ivar = class_getInstanceVariable(object_getClass(target), ivarName);
        if (ivar) {
            const char *enc = ivar_getTypeEncoding(ivar);
            if (enc) {
                if (strstr(enc, "NSData") != NULL) {
                    return YES;
                }
                if (strstr(enc, "DOCConcreteLocation") != NULL) {
                    return NO;
                }
            }
        }
    }
    return defaultToData;
}

static id DPRLocationValueForTarget(id target, const char *ivarName, id sampleValue, BOOL defaultToData) {
    @try {
        BOOL wantsData = DPRFieldExpectsData(target, ivarName, sampleValue, defaultToData);
        if (wantsData) {
            NSData *data = DPRArchivedLocalRootLocationData();
            return data ?: sampleValue;
        } else {
            DOCConcreteLocation *loc = DPRCreateLocalRootLocation();
            return loc ?: sampleValue;
        }
    } @catch (NSException *ex) {
        os_log_error(DPRLog(), "[DocPickerRoot] DPRLocationValueForTarget exception: %{public}@", ex);
        return sampleValue;
    }
}

static id DPRSanitizedTabIdentifier(id orig) {
    if (!orig) {
        return nil;
    }
    if ([orig isKindOfClass:[NSString class]]) {
        NSString *str = (NSString *)orig;
        if ([str rangeOfString:@"browse" options:NSCaseInsensitiveSearch].location != NSNotFound) {
            return orig;
        }
        if ([str hasPrefix:@"com.apple."]) {
            return DPRBrowseSourceIdentifier();
        }
        return nil;
    }
    return nil;
}

static void DPRApplyLocalRootToConfig(DOCConfiguration *config) {
    if (!config) return;
    @try {
        if ([config respondsToSelector:@selector(setRestoreLastVisitedLocation:)]) {
            config.restoreLastVisitedLocation = NO;
        }
        if ([config respondsToSelector:@selector(setSaveLastVisitedLocation:)]) {
            config.saveLastVisitedLocation = NO;
        }
        if ([config respondsToSelector:@selector(setDefaultLocation:)]) {
            id forced = DPRLocationValueForTarget(config, "_defaultLocation", nil, NO);
            if (forced) {
                config.defaultLocation = forced;
            }
        }
    } @catch (NSException *ex) {
        os_log_error(DPRLog(), "[DocPickerRoot] DPRApplyLocalRootToConfig exception: %{public}@", ex);
    }
}

static void DPRApplyLocalRootToUIState(DOCUserInterfaceState *state) {
    if (!state) return;
    @try {
        if ([state respondsToSelector:@selector(setMostRecentlyVisitedLocation:)]) {
            id forced = DPRLocationValueForTarget(state, "_mostRecentlyVisitedLocation", nil, YES);
            if (forced) {
                state.mostRecentlyVisitedLocation = forced;
            }
        }
        if ([state respondsToSelector:@selector(setMostRecentEffectiveRootLocation:)]) {
            id forced = DPRLocationValueForTarget(state, "_mostRecentEffectiveRootLocation", nil, YES);
            if (forced) {
                state.mostRecentEffectiveRootLocation = forced;
            }
        }
        if ([state respondsToSelector:@selector(setSelectedTabIdentifier:)]) {
            state.selectedTabIdentifier = nil;
        }
    } @catch (NSException *ex) {
        os_log_error(DPRLog(), "[DocPickerRoot] DPRApplyLocalRootToUIState exception: %{public}@", ex);
    }
}

%group DocHooks

%hook DOCConfiguration

- (instancetype)init {
    self = %orig;
    DPRApplyLocalRootToConfig(self);
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    self = %orig;
    DPRApplyLocalRootToConfig(self);
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    DOCConfiguration *copy = %orig;
    DPRApplyLocalRootToConfig(copy);
    return copy;
}

- (BOOL)restoreLastVisitedLocation {
    return NO;
}

- (void)setRestoreLastVisitedLocation:(BOOL)restore {
    %orig(NO);
}

- (BOOL)saveLastVisitedLocation {
    return NO;
}

- (void)setSaveLastVisitedLocation:(BOOL)save {
    %orig(NO);
}

- (id)defaultLocation {
    id orig = %orig;
    return DPRLocationValueForTarget(self, "_defaultLocation", orig, NO);
}

- (void)setDefaultLocation:(id)location {
    id forced = DPRLocationValueForTarget(self, "_defaultLocation", location, NO);
    %orig(forced);
}

%end

%hook DOCUserInterfaceState

- (instancetype)initWithCoder:(NSCoder *)coder {
    self = %orig;
    DPRApplyLocalRootToUIState(self);
    return self;
}

- (id)mostRecentlyVisitedLocation {
    id orig = %orig;
    return DPRLocationValueForTarget(self, "_mostRecentlyVisitedLocation", orig, YES);
}

- (void)setMostRecentlyVisitedLocation:(id)location {
    id forced = DPRLocationValueForTarget(self, "_mostRecentlyVisitedLocation", location, YES);
    %orig(forced);
}

- (id)mostRecentEffectiveRootLocation {
    id orig = %orig;
    return DPRLocationValueForTarget(self, "_mostRecentEffectiveRootLocation", orig, YES);
}

- (void)setMostRecentEffectiveRootLocation:(id)location {
    id forced = DPRLocationValueForTarget(self, "_mostRecentEffectiveRootLocation", location, YES);
    %orig(forced);
}

- (id)selectedTabIdentifier {
    id orig = %orig;
    return DPRSanitizedTabIdentifier(orig);
}

- (void)setSelectedTabIdentifier:(id)tabIdentifier {
    %orig(DPRSanitizedTabIdentifier(tabIdentifier));
}

%end

%hook DOCUserInterfaceStateStore

- (id)mostRecentlyVisitedLocationForConfiguration:(id)configuration {
    id orig = %orig;
    if (orig && [orig isKindOfClass:[NSData class]]) {
        return DPRArchivedLocalRootLocationData() ?: orig;
    }
    DOCConcreteLocation *loc = DPRCreateLocalRootLocation();
    return loc ?: orig;
}

%end

%end

%ctor {
    @autoreleasepool {
        NSString *bundleID = [[NSBundle mainBundle] bundleIdentifier] ?: @"";
        if (![bundleID isEqualToString:@"com.apple.DocumentsApp"] &&
            ![bundleID isEqualToString:@"com.apple.DocumentManagerUICore.Service"] &&
            ![bundleID isEqualToString:@"com.apple.DocumentManager.Service"]) {
            return;
        }

        if (NSClassFromString(@"DOCConfiguration") ||
            NSClassFromString(@"DOCUserInterfaceState") ||
            NSClassFromString(@"DOCUserInterfaceStateStore")) {
            %init(DocHooks);
            os_log(DPRLog(), "[DocPickerRoot] Active in %{public}@, localSourceID=%{public}@",
                   bundleID, DPRLocalSourceIdentifier());
        }
    }
}
