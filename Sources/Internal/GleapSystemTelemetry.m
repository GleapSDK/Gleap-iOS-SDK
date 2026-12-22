//
//  GleapSystemTelemetry.m
//  Gleap
//

#import "GleapSystemTelemetry.h"
#import <mach/mach.h>
#import <math.h>
#import <os/lock.h>
#import <os/proc.h>

static os_unfair_lock gleapNetworkTelemetryLock = OS_UNFAIR_LOCK_INIT;
static NSString *gleapNetworkStatus = nil;
static BOOL gleapNetworkExpensive = NO;
static BOOL gleapNetworkConstrained = NO;

@implementation GleapSystemTelemetry

+ (void)updateWithNetworkPath:(nw_path_t)path {
    if (path == nil) {
        return;
    }
    NSString *status = @"offline";
    if (nw_path_get_status(path) == nw_path_status_satisfied) {
        if (nw_path_uses_interface_type(path, nw_interface_type_wifi)) {
            status = @"wifi";
        } else if (nw_path_uses_interface_type(path, nw_interface_type_cellular)) {
            status = @"cellular";
        } else if (nw_path_uses_interface_type(path, nw_interface_type_wired)) {
            status = @"wired";
        } else {
            status = @"other";
        }
    }
    BOOL expensive = nw_path_is_expensive(path);
    BOOL constrained = nw_path_is_constrained(path);
    [self updateNetworkStatus:status expensive:expensive constrained:constrained];
}

+ (void)updateNetworkStatus:(NSString *)status expensive:(BOOL)expensive constrained:(BOOL)constrained {
    os_unfair_lock_lock(&gleapNetworkTelemetryLock);
    gleapNetworkStatus = [status copy];
    gleapNetworkExpensive = expensive;
    gleapNetworkConstrained = constrained;
    os_unfair_lock_unlock(&gleapNetworkTelemetryLock);
}

+ (NSDictionary<NSString *, id> *)collectTelemetryForWindow:(UIWindow *)window {
    NSMutableDictionary<NSString *, id> *telemetry = [NSMutableDictionary dictionary];

    // RAM
    unsigned long long physicalMemory = NSProcessInfo.processInfo.physicalMemory;
    if (physicalMemory > 0) {
        telemetry[@"totalRAM"] = @(llround((double)physicalMemory / (1024.0 * 1024.0)));
    }
    NSNumber *appRAM = [self appRAMUsageMB];
    if (appRAM != nil) {
        telemetry[@"appRAMUsage"] = appRAM;
    }
    size_t availableBytes = os_proc_available_memory();
    if (availableBytes > 0) {
        telemetry[@"availableRAM"] = @(llround((double)availableBytes / (1024.0 * 1024.0)));
    }

    // CPU & Thermal
    telemetry[@"cpuCores"] = @(NSProcessInfo.processInfo.processorCount);
    NSNumber *cpuUsage = [self appCPUUsagePercent];
    if (cpuUsage != nil) {
        telemetry[@"cpuUsage"] = cpuUsage;
    }
    telemetry[@"thermalState"] = [self thermalStateString];

    // Network status (shared from NWPathMonitor)
    os_unfair_lock_lock(&gleapNetworkTelemetryLock);
    NSString *networkStatus = gleapNetworkStatus;
    BOOL networkExpensive = gleapNetworkExpensive;
    BOOL networkConstrained = gleapNetworkConstrained;
    os_unfair_lock_unlock(&gleapNetworkTelemetryLock);
    if (networkStatus != nil) {
        telemetry[@"networkStatus"] = networkStatus;
        telemetry[@"networkExpensive"] = @(networkExpensive);
        telemetry[@"networkConstrained"] = @(networkConstrained);
    }

    // UI & Runtime Context
    telemetry[@"orientation"] = [self orientationStringForWindow:window];
    telemetry[@"colorScheme"] = [self colorSchemeStringForWindow:window];
    NSString *timezone = NSTimeZone.localTimeZone.name;
    if (timezone.length > 0) {
        telemetry[@"timezone"] = timezone;
    }
    telemetry[@"applicationState"] = [self applicationStateString];

    return telemetry;
}

+ (NSNumber *)appRAMUsageMB {
    task_vm_info_data_t vmInfo;
    mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
    kern_return_t kr = task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&vmInfo, &count);
    if (kr != KERN_SUCCESS) {
        return nil;
    }
    double mb = (double)vmInfo.phys_footprint / (1024.0 * 1024.0);
    return @(round(mb * 10.0) / 10.0);
}

+ (NSNumber *)appCPUUsagePercent {
    thread_act_array_t threadList = NULL;
    mach_msg_type_number_t threadCount = 0;
    kern_return_t kr = task_threads(mach_task_self(), &threadList, &threadCount);
    if (kr != KERN_SUCCESS) {
        return nil;
    }
    double totalCPU = 0.0;
    for (mach_msg_type_number_t i = 0; i < threadCount; i++) {
        thread_basic_info_data_t basicInfo;
        mach_msg_type_number_t infoCount = THREAD_BASIC_INFO_COUNT;
        if (thread_info(threadList[i], THREAD_BASIC_INFO, (thread_info_t)&basicInfo, &infoCount) == KERN_SUCCESS) {
            if (!(basicInfo.flags & TH_FLAGS_IDLE)) {
                totalCPU += ((double)basicInfo.cpu_usage / (double)TH_USAGE_SCALE) * 100.0;
            }
        }
        mach_port_deallocate(mach_task_self(), threadList[i]);
    }
    if (threadList != NULL) {
        vm_deallocate(mach_task_self(), (vm_address_t)threadList, (vm_size_t)(threadCount * sizeof(thread_t)));
    }
    return @(round(totalCPU * 10.0) / 10.0);
}

+ (NSString *)thermalStateString {
    switch (NSProcessInfo.processInfo.thermalState) {
        case NSProcessInfoThermalStateFair:
            return @"fair";
        case NSProcessInfoThermalStateSerious:
            return @"serious";
        case NSProcessInfoThermalStateCritical:
            return @"critical";
        case NSProcessInfoThermalStateNominal:
        default:
            return @"nominal";
    }
}

+ (NSString *)orientationStringForWindow:(UIWindow *)window {
    if (window != nil) {
        UIInterfaceOrientation orientation = window.windowScene.interfaceOrientation;
        if (UIInterfaceOrientationIsLandscape(orientation)) {
            return @"landscape";
        }
        if (UIInterfaceOrientationIsPortrait(orientation)) {
            return @"portrait";
        }
        CGSize size = window.bounds.size;
        if (size.width > 0 && size.height > 0) {
            return size.width > size.height ? @"landscape" : @"portrait";
        }
    }
    return @"portrait";
}

+ (NSString *)colorSchemeStringForWindow:(UIWindow *)window {
    UITraitCollection *traits = window != nil ? window.traitCollection : UITraitCollection.currentTraitCollection;
    return traits.userInterfaceStyle == UIUserInterfaceStyleDark ? @"dark" : @"light";
}

+ (NSString *)applicationStateString {
    switch ([UIApplication sharedApplication].applicationState) {
        case UIApplicationStateActive:
            return @"active";
        case UIApplicationStateInactive:
            return @"inactive";
        case UIApplicationStateBackground:
            return @"background";
        default:
            return @"unknown";
    }
}

@end
