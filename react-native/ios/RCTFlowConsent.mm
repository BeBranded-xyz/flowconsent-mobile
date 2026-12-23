#import "RCTFlowConsent.h"

#if __has_include(<FlowConsentReactNative/FlowConsentReactNative-Swift.h>)
#import <FlowConsentReactNative/FlowConsentReactNative-Swift.h>
#else
#import "FlowConsentReactNative-Swift.h"
#endif

@implementation RCTFlowConsent {
  FlowConsentImpl *_impl;
}

+ (NSString *)moduleName { return @"FlowConsent"; }

- (instancetype)init {
  if (self = [super init]) { _impl = [FlowConsentImpl new]; }
  return self;
}

- (void)run:(NSString *)method args:(NSDictionary *)args resolve:(RCTPromiseResolveBlock)resolve reject:(RCTPromiseRejectBlock)reject {
  [_impl run:method args:args resolve:^(id value) { resolve(value); } reject:^(NSString *code, NSString *message) { reject(code, message, nil); }];
}

- (void)configure:(NSString *)licenseCode workerUrl:(NSString *)workerUrl resolve:(RCTPromiseResolveBlock)resolve reject:(RCTPromiseRejectBlock)reject {
  [self run:@"configure" args:@{@"licenseCode": licenseCode, @"workerUrl": workerUrl} resolve:resolve reject:reject];
}

- (void)fetchRemoteConfig:(NSString *)debugCountry resolve:(RCTPromiseResolveBlock)resolve reject:(RCTPromiseRejectBlock)reject {
  [self run:@"fetchRemoteConfig" args:debugCountry ? @{@"debugCountry": debugCountry} : @{} resolve:resolve reject:reject];
}

- (void)setConsent:(BOOL)analytics marketing:(BOOL)marketing preferences:(BOOL)preferences services:(NSDictionary *)services resolve:(RCTPromiseResolveBlock)resolve reject:(RCTPromiseRejectBlock)reject {
  [self run:@"setConsent"
       args:@{@"analytics": @(analytics), @"marketing": @(marketing), @"preferences": @(preferences), @"services": services ?: @{}}
    resolve:resolve
     reject:reject];
}

#define FC_FORWARD(name) \
  - (void)name:(RCTPromiseResolveBlock)resolve reject:(RCTPromiseRejectBlock)reject { \
    [self run:@#name args:@{} resolve:resolve reject:reject]; \
  }

FC_FORWARD(readConsent)
FC_FORWARD(withdrawConsent)
FC_FORWARD(clearConsent)
FC_FORWARD(shouldShowConsentScreen)
FC_FORWARD(googleConsentMap)
FC_FORWARD(webViewBootstrapScript)
FC_FORWARD(screenContent)
FC_FORWARD(shouldRequestATT)
FC_FORWARD(applyATTDenial)

- (std::shared_ptr<facebook::react::TurboModule>)getTurboModule:(const facebook::react::ObjCTurboModule::InitParams &)params {
  return std::make_shared<facebook::react::NativeFlowConsentSpecJSI>(params);
}

@end
