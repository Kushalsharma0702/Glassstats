#include "DarwinMetrics.h"
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>

// Reads the statistics the graphics driver publishes in the I/O registry. No elevation is needed.
// The key is a driver convention rather than a documented API, so every step tolerates its absence.
int gs_gpu_utilization(void) {
    io_iterator_t iterator = IO_OBJECT_NULL;
    if (IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator) != KERN_SUCCESS) {
        return -1;
    }
    int busiest = -1;
    io_object_t service;
    while ((service = IOIteratorNext(iterator))) {
        CFTypeRef statistics = IORegistryEntryCreateCFProperty(service, CFSTR("PerformanceStatistics"),
                                                               kCFAllocatorDefault, 0);
        if (statistics && CFGetTypeID(statistics) == CFDictionaryGetTypeID()) {
            CFTypeRef value = CFDictionaryGetValue(statistics, CFSTR("Device Utilization %"));
            int percent = 0;
            if (value && CFGetTypeID(value) == CFNumberGetTypeID() &&
                CFNumberGetValue(value, kCFNumberIntType, &percent) &&
                percent >= 0 && percent <= 100 && percent > busiest) {
                busiest = percent;
            }
        }
        if (statistics) CFRelease(statistics);
        IOObjectRelease(service);
    }
    IOObjectRelease(iterator);
    return busiest;
}
