#include <CoreAudio/AudioServerPlugIn.h>
#include <CoreFoundation/CoreFoundation.h>
#include <mach/mach_time.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>

// SONORA Virtual Audio — Native Core Audio HAL AudioServerPlugIn (2-ch Loopback)
// Factory UUID: D4F2A918-7C3B-4E91-9A25-51C0834F7A11

#define kSonoraPlugInBundleID       "com.sonora.audio.driver"
#define kSonoraDeviceUID            "com.sonora.audio.virtual.2ch"
#define kSonoraDeviceModelUID       "com.sonora.audio.virtual.model"
#define kSonoraDeviceName           "SONORA Virtual Audio"
#define kSonoraManufacturerName     "SONORA Audio Labs"

enum {
    kObjectID_PlugIn            = kAudioObjectPlugInObject,
    kObjectID_Device            = 2,
    kObjectID_Stream_Input      = 3,
    kObjectID_Stream_Output     = 4,
    kObjectID_Volume_Output     = 5,
    kObjectID_Mute_Output       = 6
};

#define kNumChannels            2
#define kRingBufferFrames       65536
#define kRingBufferMask         (kRingBufferFrames - 1)
#define kZeroTimestampPeriod    16384

static const Float64 kSupportedSampleRates[] = { 44100.0, 48000.0, 88200.0, 96000.0 };
static const UInt32 kNumSampleRates = sizeof(kSupportedSampleRates) / sizeof(kSupportedSampleRates[0]);

static pthread_mutex_t          gStateMutex = PTHREAD_MUTEX_INITIALIZER;
static AudioServerPlugInHostRef gHost = NULL;
static UInt32                   gPlugInRefCount = 0;

static Float64                  gSampleRate = 48000.0;
static Float64                  gHostTicksPerFrame = 0.0;
static UInt64                   gNumberTimeStamps = 0;
static UInt64                   gAnchorHostTime = 0;
static UInt64                   gClockSeed = 1;
static UInt32                   gIOClientCount = 0;

static _Atomic Float32          gOutputVolumeScalar = 1.0f;
static _Atomic Boolean          gOutputMute = false;
static float                    gLoopbackRing[kRingBufferFrames * kNumChannels];
static _Atomic UInt64           gLastWriteSampleTime = 0;

static void Sonora_RecalculateHostTicksPerFrame(void) {
    struct mach_timebase_info timebase;
    mach_timebase_info(&timebase);
    Float64 hostClockFreq = (Float64)timebase.denom / (Float64)timebase.numer * 1000000000.0;
    gHostTicksPerFrame = hostClockFreq / gSampleRate;
}

static Float32 Sonora_ScalarToDecibels(Float32 scalar) {
    if (scalar <= 0.0001f) return -96.0f;
    return 20.0f * log10f(scalar);
}

static Float32 Sonora_DecibelsToScalar(Float32 db) {
    if (db <= -96.0f) return 0.0f;
    if (db >= 0.0f) return 1.0f;
    return powf(10.0f, db / 20.0f);
}

static AudioStreamBasicDescription Sonora_CurrentASBD(void) {
    AudioStreamBasicDescription asbd;
    memset(&asbd, 0, sizeof(asbd));
    asbd.mSampleRate = gSampleRate;
    asbd.mFormatID = kAudioFormatLinearPCM;
    asbd.mFormatFlags = kAudioFormatFlagIsFloat | kAudioFormatFlagsNativeEndian | kAudioFormatFlagIsPacked;
    asbd.mBytesPerPacket = kNumChannels * sizeof(Float32);
    asbd.mFramesPerPacket = 1;
    asbd.mBytesPerFrame = kNumChannels * sizeof(Float32);
    asbd.mChannelsPerFrame = kNumChannels;
    asbd.mBitsPerChannel = 32;
    return asbd;
}

// Forward declarations
static HRESULT  Sonora_QueryInterface(void* inDriver, REFIID inUUID, LPVOID* outInterface);
static ULONG    Sonora_AddRef(void* inDriver);
static ULONG    Sonora_Release(void* inDriver);
static OSStatus Sonora_Initialize(AudioServerPlugInDriverRef inDriver, AudioServerPlugInHostRef inHost);
static OSStatus Sonora_CreateDevice(AudioServerPlugInDriverRef inDriver, CFDictionaryRef inDescription, const AudioServerPlugInClientInfo* inClientInfo, AudioObjectID* outDeviceObjectID);
static OSStatus Sonora_DestroyDevice(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID);
static OSStatus Sonora_AddDeviceClient(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, const AudioServerPlugInClientInfo* inClientInfo);
static OSStatus Sonora_RemoveDeviceClient(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, const AudioServerPlugInClientInfo* inClientInfo);
static OSStatus Sonora_PerformDeviceConfigurationChange(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt64 inChangeAction, void* inChangeInfo);
static OSStatus Sonora_AbortDeviceConfigurationChange(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt64 inChangeAction, void* inChangeInfo);
static Boolean  Sonora_HasProperty(AudioServerPlugInDriverRef inDriver, AudioObjectID inObjectID, pid_t inClientProcessID, const AudioObjectPropertyAddress* inAddress);
static OSStatus Sonora_IsPropertySettable(AudioServerPlugInDriverRef inDriver, AudioObjectID inObjectID, pid_t inClientProcessID, const AudioObjectPropertyAddress* inAddress, Boolean* outIsSettable);
static OSStatus Sonora_GetPropertyDataSize(AudioServerPlugInDriverRef inDriver, AudioObjectID inObjectID, pid_t inClientProcessID, const AudioObjectPropertyAddress* inAddress, UInt32 inQualifierDataSize, const void* inQualifierData, UInt32* outDataSize);
static OSStatus Sonora_GetPropertyData(AudioServerPlugInDriverRef inDriver, AudioObjectID inObjectID, pid_t inClientProcessID, const AudioObjectPropertyAddress* inAddress, UInt32 inQualifierDataSize, const void* inQualifierData, UInt32 inDataSize, UInt32* outDataSize, void* outData);
static OSStatus Sonora_SetPropertyData(AudioServerPlugInDriverRef inDriver, AudioObjectID inObjectID, pid_t inClientProcessID, const AudioObjectPropertyAddress* inAddress, UInt32 inQualifierDataSize, const void* inQualifierData, UInt32 inDataSize, const void* inData);
static OSStatus Sonora_StartIO(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID);
static OSStatus Sonora_StopIO(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID);
static OSStatus Sonora_GetZeroTimeStamp(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID, Float64* outSampleTime, UInt64* outHostTime, UInt64* outSeed);
static OSStatus Sonora_WillDoIOOperation(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID, UInt32 inOperationID, Boolean* outWillDo, Boolean* outWillDoInPlace);
static OSStatus Sonora_BeginIOOperation(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID, UInt32 inOperationID, UInt32 inIOBufferFrameSize, const AudioServerPlugInIOCycleInfo* inIOCycleInfo);
static OSStatus Sonora_DoIOOperation(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, AudioObjectID inStreamObjectID, UInt32 inClientID, UInt32 inOperationID, UInt32 inIOBufferFrameSize, const AudioServerPlugInIOCycleInfo* inIOCycleInfo, void* ioMainBuffer, void* ioSecondaryBuffer);
static OSStatus Sonora_EndIOOperation(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID, UInt32 inOperationID, UInt32 inIOBufferFrameSize, const AudioServerPlugInIOCycleInfo* inIOCycleInfo);

static AudioServerPlugInDriverInterface gDriverInterface = {
    NULL,
    Sonora_QueryInterface,
    Sonora_AddRef,
    Sonora_Release,
    Sonora_Initialize,
    Sonora_CreateDevice,
    Sonora_DestroyDevice,
    Sonora_AddDeviceClient,
    Sonora_RemoveDeviceClient,
    Sonora_PerformDeviceConfigurationChange,
    Sonora_AbortDeviceConfigurationChange,
    Sonora_HasProperty,
    Sonora_IsPropertySettable,
    Sonora_GetPropertyDataSize,
    Sonora_GetPropertyData,
    Sonora_SetPropertyData,
    Sonora_StartIO,
    Sonora_StopIO,
    Sonora_GetZeroTimeStamp,
    Sonora_WillDoIOOperation,
    Sonora_BeginIOOperation,
    Sonora_DoIOOperation,
    Sonora_EndIOOperation
};

static AudioServerPlugInDriverInterface* gDriverInterfacePtr = &gDriverInterface;
static AudioServerPlugInDriverRef gDriverRef = &gDriverInterfacePtr;

__attribute__((visibility("default")))
void* SonoraVirtualAudio_Create(CFAllocatorRef inAllocator, CFUUIDRef inRequestedTypeUUID) {
    (void)inAllocator;
    if (CFEqual(inRequestedTypeUUID, kAudioServerPlugInTypeUUID)) {
        return gDriverRef;
    }
    return NULL;
}

static HRESULT Sonora_QueryInterface(void* inDriver, REFIID inUUID, LPVOID* outInterface) {
    if (inDriver != gDriverRef || outInterface == NULL) {
        return kAudioHardwareBadObjectError;
    }
    CFUUIDRef requestedUUID = CFUUIDCreateFromUUIDBytes(NULL, inUUID);
    if (requestedUUID == NULL) {
        return kAudioHardwareIllegalOperationError;
    }
    Boolean match = CFEqual(requestedUUID, IUnknownUUID) ||
                    CFEqual(requestedUUID, kAudioServerPlugInDriverInterfaceUUID);
    CFRelease(requestedUUID);
    if (match) {
        Sonora_AddRef(inDriver);
        *outInterface = gDriverRef;
        return S_OK;
    }
    *outInterface = NULL;
    return E_NOINTERFACE;
}

static ULONG Sonora_AddRef(void* inDriver) {
    (void)inDriver;
    pthread_mutex_lock(&gStateMutex);
    if (gPlugInRefCount < UINT32_MAX) ++gPlugInRefCount;
    ULONG result = gPlugInRefCount;
    pthread_mutex_unlock(&gStateMutex);
    return result;
}

static ULONG Sonora_Release(void* inDriver) {
    (void)inDriver;
    pthread_mutex_lock(&gStateMutex);
    if (gPlugInRefCount > 0) --gPlugInRefCount;
    ULONG result = gPlugInRefCount;
    pthread_mutex_unlock(&gStateMutex);
    return result;
}

static OSStatus Sonora_Initialize(AudioServerPlugInDriverRef inDriver, AudioServerPlugInHostRef inHost) {
    (void)inDriver;
    pthread_mutex_lock(&gStateMutex);
    gHost = inHost;
    Sonora_RecalculateHostTicksPerFrame();
    memset(gLoopbackRing, 0, sizeof(gLoopbackRing));
    pthread_mutex_unlock(&gStateMutex);
    return kAudioHardwareNoError;
}

static OSStatus Sonora_CreateDevice(AudioServerPlugInDriverRef inDriver, CFDictionaryRef inDescription, const AudioServerPlugInClientInfo* inClientInfo, AudioObjectID* outDeviceObjectID) {
    (void)inDriver; (void)inDescription; (void)inClientInfo; (void)outDeviceObjectID;
    return kAudioHardwareUnsupportedOperationError;
}

static OSStatus Sonora_DestroyDevice(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID) {
    (void)inDriver; (void)inDeviceObjectID;
    return kAudioHardwareUnsupportedOperationError;
}

static OSStatus Sonora_AddDeviceClient(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, const AudioServerPlugInClientInfo* inClientInfo) {
    (void)inDriver; (void)inDeviceObjectID; (void)inClientInfo;
    return kAudioHardwareNoError;
}

static OSStatus Sonora_RemoveDeviceClient(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, const AudioServerPlugInClientInfo* inClientInfo) {
    (void)inDriver; (void)inDeviceObjectID; (void)inClientInfo;
    return kAudioHardwareNoError;
}

static OSStatus Sonora_PerformDeviceConfigurationChange(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt64 inChangeAction, void* inChangeInfo) {
    (void)inDriver; (void)inChangeInfo;
    if (inDeviceObjectID != kObjectID_Device) return kAudioHardwareBadObjectError;
    pthread_mutex_lock(&gStateMutex);
    if (inChangeAction > 0) {
        gSampleRate = (Float64)inChangeAction;
        Sonora_RecalculateHostTicksPerFrame();
        memset(gLoopbackRing, 0, sizeof(gLoopbackRing));
        ++gClockSeed;
    }
    pthread_mutex_unlock(&gStateMutex);
    return kAudioHardwareNoError;
}

static OSStatus Sonora_AbortDeviceConfigurationChange(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt64 inChangeAction, void* inChangeInfo) {
    (void)inDriver; (void)inDeviceObjectID; (void)inChangeAction; (void)inChangeInfo;
    return kAudioHardwareNoError;
}

static Boolean Sonora_HasProperty(AudioServerPlugInDriverRef inDriver, AudioObjectID inObjectID, pid_t inClientProcessID, const AudioObjectPropertyAddress* inAddress) {
    (void)inDriver; (void)inClientProcessID;
    if (!inAddress) return false;

    switch (inObjectID) {
        case kObjectID_PlugIn:
            switch (inAddress->mSelector) {
                case kAudioObjectPropertyBaseClass:
                case kAudioObjectPropertyClass:
                case kAudioObjectPropertyOwner:
                case kAudioObjectPropertyManufacturer:
                case kAudioObjectPropertyOwnedObjects:
                case kAudioPlugInPropertyDeviceList:
                case kAudioPlugInPropertyTranslateUIDToDevice:
                case kAudioPlugInPropertyResourceBundle:
                    return true;
                default:
                    return false;
            }
        case kObjectID_Device:
            switch (inAddress->mSelector) {
                case kAudioObjectPropertyBaseClass:
                case kAudioObjectPropertyClass:
                case kAudioObjectPropertyOwner:
                case kAudioObjectPropertyName:
                case kAudioObjectPropertyManufacturer:
                case kAudioObjectPropertyOwnedObjects:
                case kAudioDevicePropertyDeviceUID:
                case kAudioDevicePropertyModelUID:
                case kAudioDevicePropertyTransportType:
                case kAudioDevicePropertyRelatedDevices:
                case kAudioDevicePropertyClockDomain:
                case kAudioDevicePropertyDeviceIsAlive:
                case kAudioDevicePropertyDeviceIsRunning:
                case kAudioDevicePropertyDeviceCanBeDefaultDevice:
                case kAudioDevicePropertyDeviceCanBeDefaultSystemDevice:
                case kAudioDevicePropertyLatency:
                case kAudioDevicePropertyStreams:
                case kAudioObjectPropertyControlList:
                case kAudioDevicePropertySafetyOffset:
                case kAudioDevicePropertyNominalSampleRate:
                case kAudioDevicePropertyAvailableNominalSampleRates:
                case kAudioDevicePropertyIsHidden:
                case kAudioDevicePropertyZeroTimeStampPeriod:
                case kAudioDevicePropertyPreferredChannelsForStereo:
                case kAudioDevicePropertyPreferredChannelLayout:
                    return true;
                default:
                    return false;
            }
        case kObjectID_Stream_Input:
        case kObjectID_Stream_Output:
            switch (inAddress->mSelector) {
                case kAudioObjectPropertyBaseClass:
                case kAudioObjectPropertyClass:
                case kAudioObjectPropertyOwner:
                case kAudioStreamPropertyIsActive:
                case kAudioStreamPropertyDirection:
                case kAudioStreamPropertyTerminalType:
                case kAudioStreamPropertyStartingChannel:
                case kAudioStreamPropertyLatency:
                case kAudioStreamPropertyVirtualFormat:
                case kAudioStreamPropertyPhysicalFormat:
                case kAudioStreamPropertyAvailableVirtualFormats:
                case kAudioStreamPropertyAvailablePhysicalFormats:
                    return true;
                default:
                    return false;
            }
        case kObjectID_Volume_Output:
            switch (inAddress->mSelector) {
                case kAudioObjectPropertyBaseClass:
                case kAudioObjectPropertyClass:
                case kAudioObjectPropertyOwner:
                case kAudioControlPropertyScope:
                case kAudioControlPropertyElement:
                case kAudioLevelControlPropertyScalarValue:
                case kAudioLevelControlPropertyDecibelValue:
                case kAudioLevelControlPropertyDecibelRange:
                case kAudioLevelControlPropertyConvertScalarToDecibels:
                case kAudioLevelControlPropertyConvertDecibelsToScalar:
                    return true;
                default:
                    return false;
            }
        case kObjectID_Mute_Output:
            switch (inAddress->mSelector) {
                case kAudioObjectPropertyBaseClass:
                case kAudioObjectPropertyClass:
                case kAudioObjectPropertyOwner:
                case kAudioControlPropertyScope:
                case kAudioControlPropertyElement:
                case kAudioBooleanControlPropertyValue:
                    return true;
                default:
                    return false;
            }
        default:
            return false;
    }
}

static OSStatus Sonora_IsPropertySettable(AudioServerPlugInDriverRef inDriver, AudioObjectID inObjectID, pid_t inClientProcessID, const AudioObjectPropertyAddress* inAddress, Boolean* outIsSettable) {
    (void)inDriver; (void)inClientProcessID;
    if (!inAddress || !outIsSettable) return kAudioHardwareIllegalOperationError;
    *outIsSettable = false;

    if (inObjectID == kObjectID_Device && inAddress->mSelector == kAudioDevicePropertyNominalSampleRate) {
        *outIsSettable = true;
    } else if (inObjectID == kObjectID_Volume_Output &&
               (inAddress->mSelector == kAudioLevelControlPropertyScalarValue ||
                inAddress->mSelector == kAudioLevelControlPropertyDecibelValue)) {
        *outIsSettable = true;
    } else if (inObjectID == kObjectID_Mute_Output && inAddress->mSelector == kAudioBooleanControlPropertyValue) {
        *outIsSettable = true;
    }
    return kAudioHardwareNoError;
}

static OSStatus Sonora_GetPropertyDataSize(AudioServerPlugInDriverRef inDriver, AudioObjectID inObjectID, pid_t inClientProcessID, const AudioObjectPropertyAddress* inAddress, UInt32 inQualifierDataSize, const void* inQualifierData, UInt32* outDataSize) {
    (void)inDriver; (void)inClientProcessID; (void)inQualifierDataSize; (void)inQualifierData;
    if (!inAddress || !outDataSize) return kAudioHardwareIllegalOperationError;

    switch (inObjectID) {
        case kObjectID_PlugIn:
            switch (inAddress->mSelector) {
                case kAudioObjectPropertyBaseClass:
                case kAudioObjectPropertyClass:
                    *outDataSize = sizeof(AudioClassID); return kAudioHardwareNoError;
                case kAudioObjectPropertyOwner:
                case kAudioObjectPropertyOwnedObjects:
                case kAudioPlugInPropertyDeviceList:
                case kAudioPlugInPropertyTranslateUIDToDevice:
                    *outDataSize = sizeof(AudioObjectID); return kAudioHardwareNoError;
                case kAudioObjectPropertyManufacturer:
                case kAudioPlugInPropertyResourceBundle:
                    *outDataSize = sizeof(CFStringRef); return kAudioHardwareNoError;
                default: return kAudioHardwareUnknownPropertyError;
            }
        case kObjectID_Device:
            switch (inAddress->mSelector) {
                case kAudioObjectPropertyBaseClass:
                case kAudioObjectPropertyClass:
                    *outDataSize = sizeof(AudioClassID); return kAudioHardwareNoError;
                case kAudioObjectPropertyOwner:
                case kAudioDevicePropertyRelatedDevices:
                    *outDataSize = sizeof(AudioObjectID); return kAudioHardwareNoError;
                case kAudioObjectPropertyName:
                case kAudioObjectPropertyManufacturer:
                case kAudioDevicePropertyDeviceUID:
                case kAudioDevicePropertyModelUID:
                    *outDataSize = sizeof(CFStringRef); return kAudioHardwareNoError;
                case kAudioObjectPropertyOwnedObjects:
                    if (inAddress->mScope == kAudioObjectPropertyScopeInput) *outDataSize = sizeof(AudioObjectID);
                    else if (inAddress->mScope == kAudioObjectPropertyScopeOutput) *outDataSize = 3 * sizeof(AudioObjectID);
                    else *outDataSize = 4 * sizeof(AudioObjectID);
                    return kAudioHardwareNoError;
                case kAudioDevicePropertyStreams:
                    if (inAddress->mScope == kAudioObjectPropertyScopeInput || inAddress->mScope == kAudioObjectPropertyScopeOutput) {
                        *outDataSize = sizeof(AudioObjectID);
                    } else {
                        *outDataSize = 2 * sizeof(AudioObjectID);
                    }
                    return kAudioHardwareNoError;
                case kAudioObjectPropertyControlList:
                    *outDataSize = 2 * sizeof(AudioObjectID); return kAudioHardwareNoError;
                case kAudioDevicePropertyTransportType:
                case kAudioDevicePropertyClockDomain:
                case kAudioDevicePropertyDeviceIsAlive:
                case kAudioDevicePropertyDeviceIsRunning:
                case kAudioDevicePropertyDeviceCanBeDefaultDevice:
                case kAudioDevicePropertyDeviceCanBeDefaultSystemDevice:
                case kAudioDevicePropertyLatency:
                case kAudioDevicePropertySafetyOffset:
                case kAudioDevicePropertyIsHidden:
                case kAudioDevicePropertyZeroTimeStampPeriod:
                    *outDataSize = sizeof(UInt32); return kAudioHardwareNoError;
                case kAudioDevicePropertyNominalSampleRate:
                    *outDataSize = sizeof(Float64); return kAudioHardwareNoError;
                case kAudioDevicePropertyAvailableNominalSampleRates:
                    *outDataSize = kNumSampleRates * sizeof(AudioValueRange); return kAudioHardwareNoError;
                case kAudioDevicePropertyPreferredChannelsForStereo:
                    *outDataSize = 2 * sizeof(UInt32); return kAudioHardwareNoError;
                case kAudioDevicePropertyPreferredChannelLayout:
                    *outDataSize = offsetof(AudioChannelLayout, mChannelDescriptions) + kNumChannels * sizeof(AudioChannelDescription);
                    return kAudioHardwareNoError;
                default: return kAudioHardwareUnknownPropertyError;
            }
        case kObjectID_Stream_Input:
        case kObjectID_Stream_Output:
            switch (inAddress->mSelector) {
                case kAudioObjectPropertyBaseClass:
                case kAudioObjectPropertyClass:
                    *outDataSize = sizeof(AudioClassID); return kAudioHardwareNoError;
                case kAudioObjectPropertyOwner:
                    *outDataSize = sizeof(AudioObjectID); return kAudioHardwareNoError;
                case kAudioStreamPropertyIsActive:
                case kAudioStreamPropertyDirection:
                case kAudioStreamPropertyTerminalType:
                case kAudioStreamPropertyStartingChannel:
                case kAudioStreamPropertyLatency:
                    *outDataSize = sizeof(UInt32); return kAudioHardwareNoError;
                case kAudioStreamPropertyVirtualFormat:
                case kAudioStreamPropertyPhysicalFormat:
                    *outDataSize = sizeof(AudioStreamBasicDescription); return kAudioHardwareNoError;
                case kAudioStreamPropertyAvailableVirtualFormats:
                case kAudioStreamPropertyAvailablePhysicalFormats:
                    *outDataSize = kNumSampleRates * sizeof(AudioStreamRangedDescription); return kAudioHardwareNoError;
                default: return kAudioHardwareUnknownPropertyError;
            }
        case kObjectID_Volume_Output:
            switch (inAddress->mSelector) {
                case kAudioObjectPropertyBaseClass:
                case kAudioObjectPropertyClass:
                    *outDataSize = sizeof(AudioClassID); return kAudioHardwareNoError;
                case kAudioObjectPropertyOwner:
                    *outDataSize = sizeof(AudioObjectID); return kAudioHardwareNoError;
                case kAudioControlPropertyScope:
                case kAudioControlPropertyElement:
                    *outDataSize = sizeof(UInt32); return kAudioHardwareNoError;
                case kAudioLevelControlPropertyScalarValue:
                case kAudioLevelControlPropertyDecibelValue:
                case kAudioLevelControlPropertyConvertScalarToDecibels:
                case kAudioLevelControlPropertyConvertDecibelsToScalar:
                    *outDataSize = sizeof(Float32); return kAudioHardwareNoError;
                case kAudioLevelControlPropertyDecibelRange:
                    *outDataSize = sizeof(AudioValueRange); return kAudioHardwareNoError;
                default: return kAudioHardwareUnknownPropertyError;
            }
        case kObjectID_Mute_Output:
            switch (inAddress->mSelector) {
                case kAudioObjectPropertyBaseClass:
                case kAudioObjectPropertyClass:
                    *outDataSize = sizeof(AudioClassID); return kAudioHardwareNoError;
                case kAudioObjectPropertyOwner:
                    *outDataSize = sizeof(AudioObjectID); return kAudioHardwareNoError;
                case kAudioControlPropertyScope:
                case kAudioControlPropertyElement:
                case kAudioBooleanControlPropertyValue:
                    *outDataSize = sizeof(UInt32); return kAudioHardwareNoError;
                default: return kAudioHardwareUnknownPropertyError;
            }
        default:
            return kAudioHardwareBadObjectError;
    }
}

static OSStatus Sonora_GetPropertyData(AudioServerPlugInDriverRef inDriver, AudioObjectID inObjectID, pid_t inClientProcessID, const AudioObjectPropertyAddress* inAddress, UInt32 inQualifierDataSize, const void* inQualifierData, UInt32 inDataSize, UInt32* outDataSize, void* outData) {
    (void)inDriver; (void)inClientProcessID;
    if (!inAddress || !outDataSize || !outData) return kAudioHardwareIllegalOperationError;

    switch (inObjectID) {
        case kObjectID_PlugIn:
            switch (inAddress->mSelector) {
                case kAudioObjectPropertyBaseClass:
                    *((AudioClassID*)outData) = kAudioObjectClassID; *outDataSize = sizeof(AudioClassID); return kAudioHardwareNoError;
                case kAudioObjectPropertyClass:
                    *((AudioClassID*)outData) = kAudioPlugInClassID; *outDataSize = sizeof(AudioClassID); return kAudioHardwareNoError;
                case kAudioObjectPropertyOwner:
                    *((AudioObjectID*)outData) = kAudioObjectUnknown; *outDataSize = sizeof(AudioObjectID); return kAudioHardwareNoError;
                case kAudioObjectPropertyManufacturer:
                    *((CFStringRef*)outData) = CFSTR(kSonoraManufacturerName); *outDataSize = sizeof(CFStringRef); return kAudioHardwareNoError;
                case kAudioObjectPropertyOwnedObjects:
                case kAudioPlugInPropertyDeviceList:
                    *((AudioObjectID*)outData) = kObjectID_Device; *outDataSize = sizeof(AudioObjectID); return kAudioHardwareNoError;
                case kAudioPlugInPropertyTranslateUIDToDevice: {
                    if (inQualifierDataSize < sizeof(CFStringRef) || !inQualifierData) return kAudioHardwareBadPropertySizeError;
                    CFStringRef uid = *((const CFStringRef*)inQualifierData);
                    *((AudioObjectID*)outData) = CFEqual(uid, CFSTR(kSonoraDeviceUID)) ? kObjectID_Device : kAudioObjectUnknown;
                    *outDataSize = sizeof(AudioObjectID);
                    return kAudioHardwareNoError;
                }
                case kAudioPlugInPropertyResourceBundle:
                    *((CFStringRef*)outData) = CFSTR(""); *outDataSize = sizeof(CFStringRef); return kAudioHardwareNoError;
                default: return kAudioHardwareUnknownPropertyError;
            }
        case kObjectID_Device:
            switch (inAddress->mSelector) {
                case kAudioObjectPropertyBaseClass:
                    *((AudioClassID*)outData) = kAudioObjectClassID; *outDataSize = sizeof(AudioClassID); return kAudioHardwareNoError;
                case kAudioObjectPropertyClass:
                    *((AudioClassID*)outData) = kAudioDeviceClassID; *outDataSize = sizeof(AudioClassID); return kAudioHardwareNoError;
                case kAudioObjectPropertyOwner:
                    *((AudioObjectID*)outData) = kObjectID_PlugIn; *outDataSize = sizeof(AudioObjectID); return kAudioHardwareNoError;
                case kAudioObjectPropertyName:
                    *((CFStringRef*)outData) = CFSTR(kSonoraDeviceName); *outDataSize = sizeof(CFStringRef); return kAudioHardwareNoError;
                case kAudioObjectPropertyManufacturer:
                    *((CFStringRef*)outData) = CFSTR(kSonoraManufacturerName); *outDataSize = sizeof(CFStringRef); return kAudioHardwareNoError;
                case kAudioDevicePropertyDeviceUID:
                    *((CFStringRef*)outData) = CFSTR(kSonoraDeviceUID); *outDataSize = sizeof(CFStringRef); return kAudioHardwareNoError;
                case kAudioDevicePropertyModelUID:
                    *((CFStringRef*)outData) = CFSTR(kSonoraDeviceModelUID); *outDataSize = sizeof(CFStringRef); return kAudioHardwareNoError;
                case kAudioDevicePropertyTransportType:
                    *((UInt32*)outData) = kAudioDeviceTransportTypeVirtual; *outDataSize = sizeof(UInt32); return kAudioHardwareNoError;
                case kAudioDevicePropertyRelatedDevices:
                    *((AudioObjectID*)outData) = kObjectID_Device; *outDataSize = sizeof(AudioObjectID); return kAudioHardwareNoError;
                case kAudioDevicePropertyClockDomain:
                    *((UInt32*)outData) = 0; *outDataSize = sizeof(UInt32); return kAudioHardwareNoError;
                case kAudioDevicePropertyDeviceIsAlive:
                    *((UInt32*)outData) = 1; *outDataSize = sizeof(UInt32); return kAudioHardwareNoError;
                case kAudioDevicePropertyDeviceIsRunning:
                    pthread_mutex_lock(&gStateMutex);
                    *((UInt32*)outData) = gIOClientCount > 0 ? 1 : 0;
                    pthread_mutex_unlock(&gStateMutex);
                    *outDataSize = sizeof(UInt32);
                    return kAudioHardwareNoError;
                case kAudioDevicePropertyDeviceCanBeDefaultDevice:
                case kAudioDevicePropertyDeviceCanBeDefaultSystemDevice:
                    *((UInt32*)outData) = 1; *outDataSize = sizeof(UInt32); return kAudioHardwareNoError;
                case kAudioDevicePropertyLatency:
                case kAudioDevicePropertySafetyOffset:
                case kAudioDevicePropertyIsHidden:
                    *((UInt32*)outData) = 0; *outDataSize = sizeof(UInt32); return kAudioHardwareNoError;
                case kAudioDevicePropertyZeroTimeStampPeriod:
                    *((UInt32*)outData) = kZeroTimestampPeriod; *outDataSize = sizeof(UInt32); return kAudioHardwareNoError;
                case kAudioDevicePropertyNominalSampleRate:
                    pthread_mutex_lock(&gStateMutex);
                    *((Float64*)outData) = gSampleRate;
                    pthread_mutex_unlock(&gStateMutex);
                    *outDataSize = sizeof(Float64);
                    return kAudioHardwareNoError;
                case kAudioDevicePropertyAvailableNominalSampleRates: {
                    UInt32 count = inDataSize / sizeof(AudioValueRange);
                    if (count > kNumSampleRates) count = kNumSampleRates;
                    AudioValueRange* ranges = (AudioValueRange*)outData;
                    for (UInt32 i = 0; i < count; ++i) {
                        ranges[i].mMinimum = kSupportedSampleRates[i];
                        ranges[i].mMaximum = kSupportedSampleRates[i];
                    }
                    *outDataSize = count * sizeof(AudioValueRange);
                    return kAudioHardwareNoError;
                }
                case kAudioDevicePropertyStreams: {
                    AudioObjectID* list = (AudioObjectID*)outData;
                    if (inAddress->mScope == kAudioObjectPropertyScopeInput) {
                        list[0] = kObjectID_Stream_Input; *outDataSize = sizeof(AudioObjectID);
                    } else if (inAddress->mScope == kAudioObjectPropertyScopeOutput) {
                        list[0] = kObjectID_Stream_Output; *outDataSize = sizeof(AudioObjectID);
                    } else {
                        list[0] = kObjectID_Stream_Input; list[1] = kObjectID_Stream_Output;
                        *outDataSize = 2 * sizeof(AudioObjectID);
                    }
                    return kAudioHardwareNoError;
                }
                case kAudioObjectPropertyControlList: {
                    AudioObjectID* list = (AudioObjectID*)outData;
                    list[0] = kObjectID_Volume_Output;
                    list[1] = kObjectID_Mute_Output;
                    *outDataSize = 2 * sizeof(AudioObjectID);
                    return kAudioHardwareNoError;
                }
                case kAudioObjectPropertyOwnedObjects: {
                    AudioObjectID* list = (AudioObjectID*)outData;
                    if (inAddress->mScope == kAudioObjectPropertyScopeInput) {
                        list[0] = kObjectID_Stream_Input; *outDataSize = sizeof(AudioObjectID);
                    } else if (inAddress->mScope == kAudioObjectPropertyScopeOutput) {
                        list[0] = kObjectID_Stream_Output;
                        list[1] = kObjectID_Volume_Output;
                        list[2] = kObjectID_Mute_Output;
                        *outDataSize = 3 * sizeof(AudioObjectID);
                    } else {
                        list[0] = kObjectID_Stream_Input;
                        list[1] = kObjectID_Stream_Output;
                        list[2] = kObjectID_Volume_Output;
                        list[3] = kObjectID_Mute_Output;
                        *outDataSize = 4 * sizeof(AudioObjectID);
                    }
                    return kAudioHardwareNoError;
                }
                case kAudioDevicePropertyPreferredChannelsForStereo: {
                    UInt32* ch = (UInt32*)outData;
                    ch[0] = 1; ch[1] = 2;
                    *outDataSize = 2 * sizeof(UInt32);
                    return kAudioHardwareNoError;
                }
                case kAudioDevicePropertyPreferredChannelLayout: {
                    AudioChannelLayout* layout = (AudioChannelLayout*)outData;
                    layout->mChannelLayoutTag = kAudioChannelLayoutTag_UseChannelDescriptions;
                    layout->mChannelBitmap = 0;
                    layout->mNumberChannelDescriptions = kNumChannels;
                    for (UInt32 i = 0; i < kNumChannels; ++i) {
                        layout->mChannelDescriptions[i].mChannelLabel = (i == 0) ? kAudioChannelLabel_Left : kAudioChannelLabel_Right;
                        layout->mChannelDescriptions[i].mChannelFlags = 0;
                        layout->mChannelDescriptions[i].mCoordinates[0] = 0;
                        layout->mChannelDescriptions[i].mCoordinates[1] = 0;
                        layout->mChannelDescriptions[i].mCoordinates[2] = 0;
                    }
                    *outDataSize = offsetof(AudioChannelLayout, mChannelDescriptions) + kNumChannels * sizeof(AudioChannelDescription);
                    return kAudioHardwareNoError;
                }
                default: return kAudioHardwareUnknownPropertyError;
            }
        case kObjectID_Stream_Input:
        case kObjectID_Stream_Output:
            switch (inAddress->mSelector) {
                case kAudioObjectPropertyBaseClass:
                    *((AudioClassID*)outData) = kAudioObjectClassID; *outDataSize = sizeof(AudioClassID); return kAudioHardwareNoError;
                case kAudioObjectPropertyClass:
                    *((AudioClassID*)outData) = kAudioStreamClassID; *outDataSize = sizeof(AudioClassID); return kAudioHardwareNoError;
                case kAudioObjectPropertyOwner:
                    *((AudioObjectID*)outData) = kObjectID_Device; *outDataSize = sizeof(AudioObjectID); return kAudioHardwareNoError;
                case kAudioStreamPropertyIsActive:
                    *((UInt32*)outData) = 1; *outDataSize = sizeof(UInt32); return kAudioHardwareNoError;
                case kAudioStreamPropertyDirection:
                    *((UInt32*)outData) = (inObjectID == kObjectID_Stream_Input) ? 1 : 0; *outDataSize = sizeof(UInt32); return kAudioHardwareNoError;
                case kAudioStreamPropertyTerminalType:
                    *((UInt32*)outData) = (inObjectID == kObjectID_Stream_Input) ? kAudioStreamTerminalTypeMicrophone : kAudioStreamTerminalTypeSpeaker;
                    *outDataSize = sizeof(UInt32); return kAudioHardwareNoError;
                case kAudioStreamPropertyStartingChannel:
                    *((UInt32*)outData) = 1; *outDataSize = sizeof(UInt32); return kAudioHardwareNoError;
                case kAudioStreamPropertyLatency:
                    *((UInt32*)outData) = 0; *outDataSize = sizeof(UInt32); return kAudioHardwareNoError;
                case kAudioStreamPropertyVirtualFormat:
                case kAudioStreamPropertyPhysicalFormat:
                    pthread_mutex_lock(&gStateMutex);
                    *((AudioStreamBasicDescription*)outData) = Sonora_CurrentASBD();
                    pthread_mutex_unlock(&gStateMutex);
                    *outDataSize = sizeof(AudioStreamBasicDescription);
                    return kAudioHardwareNoError;
                case kAudioStreamPropertyAvailableVirtualFormats:
                case kAudioStreamPropertyAvailablePhysicalFormats: {
                    UInt32 count = inDataSize / sizeof(AudioStreamRangedDescription);
                    if (count > kNumSampleRates) count = kNumSampleRates;
                    AudioStreamRangedDescription* descs = (AudioStreamRangedDescription*)outData;
                    for (UInt32 i = 0; i < count; ++i) {
                        descs[i].mFormat = Sonora_CurrentASBD();
                        descs[i].mFormat.mSampleRate = kSupportedSampleRates[i];
                        descs[i].mSampleRateRange.mMinimum = kSupportedSampleRates[i];
                        descs[i].mSampleRateRange.mMaximum = kSupportedSampleRates[i];
                    }
                    *outDataSize = count * sizeof(AudioStreamRangedDescription);
                    return kAudioHardwareNoError;
                }
                default: return kAudioHardwareUnknownPropertyError;
            }
        case kObjectID_Volume_Output:
            switch (inAddress->mSelector) {
                case kAudioObjectPropertyBaseClass:
                    *((AudioClassID*)outData) = kAudioLevelControlClassID; *outDataSize = sizeof(AudioClassID); return kAudioHardwareNoError;
                case kAudioObjectPropertyClass:
                    *((AudioClassID*)outData) = kAudioVolumeControlClassID; *outDataSize = sizeof(AudioClassID); return kAudioHardwareNoError;
                case kAudioObjectPropertyOwner:
                    *((AudioObjectID*)outData) = kObjectID_Device; *outDataSize = sizeof(AudioObjectID); return kAudioHardwareNoError;
                case kAudioControlPropertyScope:
                    *((AudioObjectPropertyScope*)outData) = kAudioObjectPropertyScopeOutput; *outDataSize = sizeof(UInt32); return kAudioHardwareNoError;
                case kAudioControlPropertyElement:
                    *((AudioObjectPropertyElement*)outData) = kAudioObjectPropertyElementMain; *outDataSize = sizeof(UInt32); return kAudioHardwareNoError;
                case kAudioLevelControlPropertyScalarValue:
                    *((Float32*)outData) = atomic_load(&gOutputVolumeScalar); *outDataSize = sizeof(Float32); return kAudioHardwareNoError;
                case kAudioLevelControlPropertyDecibelValue:
                    *((Float32*)outData) = Sonora_ScalarToDecibels(atomic_load(&gOutputVolumeScalar)); *outDataSize = sizeof(Float32); return kAudioHardwareNoError;
                case kAudioLevelControlPropertyDecibelRange: {
                    AudioValueRange* r = (AudioValueRange*)outData;
                    r->mMinimum = -96.0; r->mMaximum = 0.0;
                    *outDataSize = sizeof(AudioValueRange); return kAudioHardwareNoError;
                }
                case kAudioLevelControlPropertyConvertScalarToDecibels:
                    *((Float32*)outData) = Sonora_ScalarToDecibels(*((Float32*)outData)); *outDataSize = sizeof(Float32); return kAudioHardwareNoError;
                case kAudioLevelControlPropertyConvertDecibelsToScalar:
                    *((Float32*)outData) = Sonora_DecibelsToScalar(*((Float32*)outData)); *outDataSize = sizeof(Float32); return kAudioHardwareNoError;
                default: return kAudioHardwareUnknownPropertyError;
            }
        case kObjectID_Mute_Output:
            switch (inAddress->mSelector) {
                case kAudioObjectPropertyBaseClass:
                    *((AudioClassID*)outData) = kAudioBooleanControlClassID; *outDataSize = sizeof(AudioClassID); return kAudioHardwareNoError;
                case kAudioObjectPropertyClass:
                    *((AudioClassID*)outData) = kAudioMuteControlClassID; *outDataSize = sizeof(AudioClassID); return kAudioHardwareNoError;
                case kAudioObjectPropertyOwner:
                    *((AudioObjectID*)outData) = kObjectID_Device; *outDataSize = sizeof(AudioObjectID); return kAudioHardwareNoError;
                case kAudioControlPropertyScope:
                    *((AudioObjectPropertyScope*)outData) = kAudioObjectPropertyScopeOutput; *outDataSize = sizeof(UInt32); return kAudioHardwareNoError;
                case kAudioControlPropertyElement:
                    *((AudioObjectPropertyElement*)outData) = kAudioObjectPropertyElementMain; *outDataSize = sizeof(UInt32); return kAudioHardwareNoError;
                case kAudioBooleanControlPropertyValue:
                    *((UInt32*)outData) = atomic_load(&gOutputMute) ? 1 : 0; *outDataSize = sizeof(UInt32); return kAudioHardwareNoError;
                default: return kAudioHardwareUnknownPropertyError;
            }
        default:
            return kAudioHardwareBadObjectError;
    }
}

static OSStatus Sonora_SetPropertyData(AudioServerPlugInDriverRef inDriver, AudioObjectID inObjectID, pid_t inClientProcessID, const AudioObjectPropertyAddress* inAddress, UInt32 inQualifierDataSize, const void* inQualifierData, UInt32 inDataSize, const void* inData) {
    (void)inDriver; (void)inClientProcessID; (void)inQualifierDataSize; (void)inQualifierData;
    if (!inAddress || !inData) return kAudioHardwareIllegalOperationError;

    if (inObjectID == kObjectID_Device && inAddress->mSelector == kAudioDevicePropertyNominalSampleRate) {
        if (inDataSize != sizeof(Float64)) return kAudioHardwareBadPropertySizeError;
        Float64 requestedRate = *((const Float64*)inData);
        Boolean valid = false;
        for (UInt32 i = 0; i < kNumSampleRates; ++i) {
            if (fabs(kSupportedSampleRates[i] - requestedRate) < 1.0) { valid = true; break; }
        }
        if (!valid) return kAudioDeviceUnsupportedFormatError;
        if (gHost) {
            gHost->RequestDeviceConfigurationChange(gHost, kObjectID_Device, (UInt64)requestedRate, NULL);
        }
        return kAudioHardwareNoError;
    }

    if (inObjectID == kObjectID_Volume_Output) {
        Float32 scalar = atomic_load(&gOutputVolumeScalar);
        if (inAddress->mSelector == kAudioLevelControlPropertyScalarValue && inDataSize == sizeof(Float32)) {
            scalar = *((const Float32*)inData);
        } else if (inAddress->mSelector == kAudioLevelControlPropertyDecibelValue && inDataSize == sizeof(Float32)) {
            scalar = Sonora_DecibelsToScalar(*((const Float32*)inData));
        } else {
            return kAudioHardwareUnknownPropertyError;
        }
        if (scalar < 0.0f) scalar = 0.0f;
        if (scalar > 1.0f) scalar = 1.0f;
        atomic_store(&gOutputVolumeScalar, scalar);
        if (gHost) {
            AudioObjectPropertyAddress changed[2] = {
                { kAudioLevelControlPropertyScalarValue, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain },
                { kAudioLevelControlPropertyDecibelValue, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain }
            };
            gHost->PropertiesChanged(gHost, kObjectID_Volume_Output, 2, changed);
        }
        return kAudioHardwareNoError;
    }

    if (inObjectID == kObjectID_Mute_Output && inAddress->mSelector == kAudioBooleanControlPropertyValue && inDataSize == sizeof(UInt32)) {
        Boolean mute = (*((const UInt32*)inData) != 0);
        atomic_store(&gOutputMute, mute);
        if (gHost) {
            AudioObjectPropertyAddress changed = { kAudioBooleanControlPropertyValue, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain };
            gHost->PropertiesChanged(gHost, kObjectID_Mute_Output, 1, &changed);
        }
        return kAudioHardwareNoError;
    }

    return kAudioHardwareUnknownPropertyError;
}

static OSStatus Sonora_StartIO(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID) {
    (void)inDriver; (void)inClientID;
    if (inDeviceObjectID != kObjectID_Device) return kAudioHardwareBadObjectError;
    pthread_mutex_lock(&gStateMutex);
    if (gIOClientCount == 0) {
        gNumberTimeStamps = 0;
        gAnchorHostTime = mach_absolute_time();
        memset(gLoopbackRing, 0, sizeof(gLoopbackRing));
        atomic_store(&gLastWriteSampleTime, 0);
    }
    ++gIOClientCount;
    pthread_mutex_unlock(&gStateMutex);
    return kAudioHardwareNoError;
}

static OSStatus Sonora_StopIO(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID) {
    (void)inDriver; (void)inClientID;
    if (inDeviceObjectID != kObjectID_Device) return kAudioHardwareBadObjectError;
    pthread_mutex_lock(&gStateMutex);
    if (gIOClientCount > 0) --gIOClientCount;
    if (gIOClientCount == 0) {
        memset(gLoopbackRing, 0, sizeof(gLoopbackRing));
    }
    pthread_mutex_unlock(&gStateMutex);
    return kAudioHardwareNoError;
}

static OSStatus Sonora_GetZeroTimeStamp(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID, Float64* outSampleTime, UInt64* outHostTime, UInt64* outSeed) {
    (void)inDriver; (void)inClientID;
    if (inDeviceObjectID != kObjectID_Device) return kAudioHardwareBadObjectError;
    UInt64 now = mach_absolute_time();
    Float64 ticksPerRing = gHostTicksPerFrame * (Float64)kZeroTimestampPeriod;
    UInt64 elapsed = (now > gAnchorHostTime) ? (now - gAnchorHostTime) : 0;
    UInt64 periods = (UInt64)((Float64)elapsed / ticksPerRing);

    *outSampleTime = (Float64)(periods * kZeroTimestampPeriod);
    *outHostTime = gAnchorHostTime + (UInt64)((Float64)periods * ticksPerRing);
    *outSeed = gClockSeed;
    return kAudioHardwareNoError;
}

static OSStatus Sonora_WillDoIOOperation(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID, UInt32 inOperationID, Boolean* outWillDo, Boolean* outWillDoInPlace) {
    (void)inDriver; (void)inDeviceObjectID; (void)inClientID;
    Boolean willDo = false;
    Boolean inPlace = true;
    switch (inOperationID) {
        case kAudioServerPlugInIOOperationWriteMix:
        case kAudioServerPlugInIOOperationReadInput:
            willDo = true;
            inPlace = true;
            break;
        default:
            willDo = false;
            inPlace = true;
            break;
    }
    if (outWillDo) *outWillDo = willDo;
    if (outWillDoInPlace) *outWillDoInPlace = inPlace;
    return kAudioHardwareNoError;
}

static OSStatus Sonora_BeginIOOperation(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID, UInt32 inOperationID, UInt32 inIOBufferFrameSize, const AudioServerPlugInIOCycleInfo* inIOCycleInfo) {
    (void)inDriver; (void)inDeviceObjectID; (void)inClientID; (void)inOperationID; (void)inIOBufferFrameSize; (void)inIOCycleInfo;
    return kAudioHardwareNoError;
}

static OSStatus Sonora_DoIOOperation(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, AudioObjectID inStreamObjectID, UInt32 inClientID, UInt32 inOperationID, UInt32 inIOBufferFrameSize, const AudioServerPlugInIOCycleInfo* inIOCycleInfo, void* ioMainBuffer, void* ioSecondaryBuffer) {
    (void)inDriver; (void)inDeviceObjectID; (void)inStreamObjectID; (void)inClientID; (void)ioSecondaryBuffer;
    if (!ioMainBuffer || !inIOCycleInfo || inIOBufferFrameSize == 0) return kAudioHardwareNoError;

    float* buf = (float*)ioMainBuffer;
    if (inOperationID == kAudioServerPlugInIOOperationWriteMix) {
        UInt64 sampleTime = (UInt64)inIOCycleInfo->mOutputTime.mSampleTime;
        Float32 vol = atomic_load_explicit(&gOutputMute, memory_order_relaxed) ? 0.0f : atomic_load_explicit(&gOutputVolumeScalar, memory_order_relaxed);
        for (UInt32 f = 0; f < inIOBufferFrameSize; ++f) {
            UInt64 ringFrame = (sampleTime + f) & kRingBufferMask;
            gLoopbackRing[ringFrame * 2]     = buf[f * 2] * vol;
            gLoopbackRing[ringFrame * 2 + 1] = buf[f * 2 + 1] * vol;
        }
        atomic_store_explicit(&gLastWriteSampleTime, sampleTime + inIOBufferFrameSize, memory_order_release);
    } else if (inOperationID == kAudioServerPlugInIOOperationReadInput) {
        UInt64 sampleTime = (UInt64)inIOCycleInfo->mInputTime.mSampleTime;
        UInt64 lastWritten = atomic_load_explicit(&gLastWriteSampleTime, memory_order_acquire);
        if (lastWritten == 0 || sampleTime > lastWritten + kRingBufferFrames) {
            memset(buf, 0, inIOBufferFrameSize * kNumChannels * sizeof(float));
        } else {
            for (UInt32 f = 0; f < inIOBufferFrameSize; ++f) {
                UInt64 ringFrame = (sampleTime + f) & kRingBufferMask;
                buf[f * 2]     = gLoopbackRing[ringFrame * 2];
                buf[f * 2 + 1] = gLoopbackRing[ringFrame * 2 + 1];
            }
        }
    }
    return kAudioHardwareNoError;
}

static OSStatus Sonora_EndIOOperation(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID, UInt32 inOperationID, UInt32 inIOBufferFrameSize, const AudioServerPlugInIOCycleInfo* inIOCycleInfo) {
    (void)inDriver; (void)inDeviceObjectID; (void)inClientID; (void)inOperationID; (void)inIOBufferFrameSize; (void)inIOCycleInfo;
    return kAudioHardwareNoError;
}
