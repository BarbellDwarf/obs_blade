# OBS Blade - obs-websocket 5.x Migration & Verification Guide

**Version:** 1.1  
**Date:** January 13, 2026  
**Purpose:** Comprehensive research and implementation guide for verifying and completing OBS Blade's migration to obs-websocket 5.x protocol

---

## 🔴 CRITICAL ISSUE ALERT

**Audio Level Streaming is Broken**

Audio levels display correctly when first connecting to OBS, but then stop updating in real-time. InputVolumeMeters events appear to fire once initially but not continuously every 50ms as expected.

**Impact:** HIGH - Core audio monitoring functionality is broken  
**Priority:** CRITICAL - Must be fixed immediately  
**Investigation Guide:** See Section 4.8 for detailed debugging steps  
**Protocol Reference:** See `.github/OBS_WEBSOCKET_V5_PROTOCOL_REFERENCE.md`

---

## Table of Contents

1. [Background and Motivation](#1-background-and-motivation)
2. [obs-websocket 4.x vs 5.x Protocol Differences](#2-obs-websocket-4x-vs-5x-protocol-differences)
3. [OBS Blade Feature-to-Request/Event Mapping](#3-obs-blade-feature-to-requestevent-mapping)
4. [OBS Blade Codebase Hotspots Requiring Updates](#4-obs-blade-codebase-hotspots-requiring-updates)
5. [Migration Checklist for Cloud Agent](#5-migration-checklist-for-cloud-agent)
6. [Testing Matrix and Validation Steps](#6-testing-matrix-and-validation-steps)
7. [Known Risks and Mitigation](#7-known-risks-and-mitigation)
8. [References and Resources](#8-references-and-resources)

---

## 1. Background and Motivation

### Why This Update Is Needed

OBS Blade is a Flutter-based mobile application (iOS, Android, Linux, macOS) that provides remote control of OBS Studio via the obs-websocket plugin. The obs-websocket project underwent a major protocol revision between version 4.x and 5.x, introducing **breaking changes that make v4.x clients incompatible with v5.x servers**.

### Current Status

**IMPORTANT FINDING:** Based on code analysis, **OBS Blade has already been partially migrated to obs-websocket 5.x**. The codebase currently:

- ✅ Uses the correct v5.x protocol OpCodes (Hello, Identify, Identified, Request, Event, etc.)
- ✅ Uses the correct default port (4455)
- ✅ Implements v5.x authentication handshake with SHA256+Base64
- ✅ Uses v5.x request/response format with `requestType`, `requestId`, `requestData`
- ✅ Implements event subscriptions with bitmask (currently using 131071)
- ✅ Has v5.x-compatible request and event enums
- ✅ Implements batch requests with v5.x format

**Last stable release:** v3.2.0 (May 2, 2023)

### What This Document Provides

This document provides:

1. **Verification checklist** - Ensure all v5.x protocol features are correctly implemented
2. **Completeness audit** - Identify any remaining v4.x assumptions or missing v5.x features
3. **Testing guidance** - Comprehensive test scenarios for v5.x compatibility
4. **Documentation updates** - Areas where documentation should reflect v5.x requirements
5. **Future-proofing recommendations** - Ensure compatibility with current and future OBS Studio versions

### OBS Studio Version Requirements

- **OBS Studio 28.0+**: obs-websocket 5.x is built-in (no plugin installation required)
- **OBS Studio 27.x**: Requires manual installation of obs-websocket 5.x plugin
- **OBS Studio <27.x**: Not officially supported; may work with obs-websocket 5.x plugin but untested

---

## 2. obs-websocket 4.x vs 5.x Protocol Differences

### 2.1 High-Level Breaking Changes

| Category | v4.x | v5.x | Impact |
|----------|------|------|--------|
| **Default Port** | 4444 | **4455** | Connection strings must use new port |
| **Authentication** | Optional, simple password | **Enabled by default**, SHA256+Base64 challenge/response | Must implement crypto-based auth |
| **Protocol Format** | Message type in `request-type` field | **OpCode-based** with `op` field | Complete message structure overhaul |
| **Event Subscription** | All events sent by default | **Opt-in via bitmask** | Must specify which events to receive |
| **Request/Response** | Fields like `message-id`, `request-type` | **Structured with `requestType`, `requestId`, `requestData`** | Field name changes throughout |
| **Source → Input** | "Source" terminology | **"Input" terminology** | Naming convention change |
| **Response Format** | Direct data in response | **Nested in `responseData`** | Data access path changes |
| **Batch Requests** | Basic batching | **Enhanced with execution types** (SerialRealtime, SerialFrame, Parallel) | New capabilities available |

### 2.2 Connection and Authentication Flow

#### v5.x Connection Sequence

1. **Client connects** to `ws://[host]:4455`
2. **Server sends Hello (OpCode 0)**
   ```json
   {
     "op": 0,
     "d": {
       "obsWebSocketVersion": "5.x.x",
       "rpcVersion": 1,
       "authentication": {
         "challenge": "base64_challenge_string",
         "salt": "base64_salt_string"
       }
     }
   }
   ```

3. **Client sends Identify (OpCode 1)**
   ```json
   {
     "op": 1,
     "d": {
       "rpcVersion": 1,
       "authentication": "computed_auth_string",
       "eventSubscriptions": 131071
     }
   }
   ```
   
   Authentication string computation:
   ```
   secret = base64(sha256(password + salt))
   authentication = base64(sha256(secret + challenge))
   ```

4. **Server sends Identified (OpCode 2)**
   ```json
   {
     "op": 2,
     "d": {
       "negotiatedRpcVersion": 1
     }
   }
   ```

**Current OBS Blade Implementation:** ✅ Correctly implements this flow (see `lib/stores/shared/network.dart` and `lib/utils/authentication_helper.dart`)

### 2.3 Request/Response Format

#### v5.x Request Format

```json
{
  "op": 6,
  "d": {
    "requestType": "SetCurrentProgramScene",
    "requestId": "uuid-v4-string",
    "requestData": {
      "sceneName": "My Scene"
    }
  }
}
```

#### v5.x Response Format

```json
{
  "op": 7,
  "d": {
    "requestType": "SetCurrentProgramScene",
    "requestId": "uuid-v4-string",
    "requestStatus": {
      "result": true,
      "code": 100,
      "comment": ""
    },
    "responseData": {
      // Response-specific data here
    }
  }
}
```

**Current OBS Blade Implementation:** ✅ Correctly implements this format (see `lib/utils/network_helper.dart` `makeRequest()`)

### 2.4 Event Format and Subscription

#### v5.x Event Format

```json
{
  "op": 5,
  "d": {
    "eventType": "CurrentProgramSceneChanged",
    "eventIntent": 4,
    "eventData": {
      "sceneName": "New Scene"
    }
  }
}
```

#### Event Subscription Bitmask

⚠️ **CRITICAL ISSUE IDENTIFIED:** OBS Blade currently uses `131071` which **DOES NOT include InputVolumeMeters (bit 16)**.

**Binary breakdown of 131071:**
- 131071 in binary is `11111111111111111` (17 ones = bits 0-16 set)
- 2^0 + 2^1 + 2^2 + ... + 2^16 = 131071
- This equals: 1 + 2 + 4 + 8 + 16 + 32 + 64 + 128 + 256 + 512 + 1024 + 2048 + 4096 + 8192 + 16384 + 32768 + 65536 = 131071

**What this includes:**
- Bits 0-10: All standard events (General, Config, Scenes, Inputs, Transitions, Filters, Outputs, SceneItems, MediaInputs, Vendors, UI) = 2047
- Bits 11-15: **UNUSED/RESERVED bits** = 63488
- Bit 16: InputVolumeMeters = 65536
- **Total: 2047 + 63488 + 65536 = 131071**

✅ **Good news:** The subscription DOES include InputVolumeMeters (bit 16 is set)!

⚠️ **Concern:** Bits 11-15 are set but not defined in the EventSubscription enum. This shouldn't cause issues but is non-standard.

**Recommended values for clarity:**
- **67583** = 2047 + 65536 (All standard + InputVolumeMeters) - **RECOMMENDED**
- **198655** = 2047 + 65536 + 131072 (All standard + InputVolumeMeters + InputActiveStateChanged)
- **2047**: All standard categories only (if battery life is critical)

**Current OBS Blade Implementation:** ⚠️ Uses 131071 which includes InputVolumeMeters but also sets undefined intermediate bits. Functionally works but should be cleaned up to 67583.

### 2.5 Terminology Changes

| v4.x Term | v5.x Term | Notes |
|-----------|-----------|-------|
| Source | Input | Core terminology change |
| `GetSourcesList` | `GetInputList` | Request name change |
| `SetSourceSettings` | `SetInputSettings` | Request name change |
| `GetSourceSettings` | `GetInputSettings` | Request name change |
| `SetSourceVolume` | `SetInputVolume` | Request name change |
| `GetSourceVolume` | `GetInputVolume` | Request name change |
| `SetMute` / `ToggleMute` | `SetInputMute` | Request name change |
| `GetMute` | `GetInputMute` | Request name change |
| `SourceRenamed` | `InputNameChanged` | Event name change |
| `SourceVolumeChanged` | `InputVolumeChanged` | Event name change |
| `SourceMuteStateChanged` | `InputMuteStateChanged` | Event name change |

**Current OBS Blade Implementation:** ✅ Already uses v5.x "Input" terminology throughout the codebase

---

## 3. OBS Blade Feature-to-Request/Event Mapping

This section maps each OBS Blade feature to its corresponding obs-websocket 5.x requests and events, with verification status.

### 3.1 Stream/Recording Control

#### Streaming

**Requests:**
- `ToggleStream` - Toggle streaming on/off ✅ (in `RequestType` enum)
- `GetStreamStatus` - Get current stream status ✅ (has response class)

**Events:**
- `StreamStateChanged` - Stream state changes ✅ (has event class)
  - Payload: `outputActive`, `outputState`

**Files:**
- Request enum: `lib/types/enums/request_type.dart`
- Response class: `lib/types/classes/stream/responses/get_stream_status.dart`
- Event class: `lib/types/classes/stream/events/stream_state_changed.dart`
- Handler: `lib/stores/views/dashboard.dart`

**Status:** ✅ Fully implemented

#### Recording

**Requests:**
- `ToggleRecord` - Toggle recording on/off ✅ (in `RequestType` enum)
- `ToggleRecordPause` - Toggle recording pause ✅ (in `RequestType` enum)
- `GetRecordStatus` - Get current record status ✅ (has response class)

**Events:**
- `RecordStateChanged` - Record state changes ✅ (has event class)

**Files:**
- Request enum: `lib/types/enums/request_type.dart`
- Response class: `lib/types/classes/stream/responses/get_record_status.dart`
- Event class: `lib/types/classes/stream/events/record_state_changed.dart`
- Handler: `lib/stores/views/dashboard.dart`

**Status:** ✅ Fully implemented

### 3.2 Scene Management

#### Get/Set Current Scene

**Requests:**
- `GetSceneList` - Get all scenes ✅ (in `RequestType` enum, has response class)
- `SetCurrentProgramScene` - Set active scene ✅ (in `RequestType` enum)
- `SetCurrentPreviewScene` - Set preview scene (studio mode) ✅ (in `RequestType` enum)

**Events:**
- `CurrentProgramSceneChanged` - Active scene changed ✅ (has event class)
- `CurrentPreviewSceneChanged` - Preview scene changed ✅ (has event class)
- `SwitchScenes` - Legacy event name? ⚠️ (has event class but may be outdated)

**Files:**
- Request enum: `lib/types/enums/request_type.dart`
- Response class: `lib/types/classes/stream/responses/get_scene_list.dart`
- Event classes: 
  - `lib/types/classes/stream/events/current_program_scene_changed.dart`
  - `lib/types/classes/stream/events/current_preview_scene_changed.dart`
  - `lib/types/classes/stream/events/switch_transition.dart` ⚠️
- Handler: `lib/stores/views/dashboard.dart`

**Status:** ⚠️ Mostly implemented, but `SwitchScenes` event may be a v4.x holdover that should be verified/removed

### 3.3 Scene Item Visibility

#### Toggle Scene Item Visibility

**Requests:**
- `GetSceneItemList` - Get scene items ✅ (in `RequestType` enum, has response class)
- `GetGroupSceneItemList` - Get group items ✅ (in `RequestType` enum, has response class)
- `SetSceneItemEnabled` - Enable/disable scene item ✅ (in `RequestType` enum)

**Events:**
- `SceneItemEnableStateChanged` - Scene item enabled/disabled ✅ (has event class)
- `SceneItemCreated` - Scene item created ✅ (has event class)
- `SceneItemRemoved` - Scene item removed ✅ (has event class)
- `SceneItemListReindexed` - Scene items reordered ✅ (has event class)

**Files:**
- Request enum: `lib/types/enums/request_type.dart`
- Response classes:
  - `lib/types/classes/stream/responses/get_scene_item_list.dart`
  - `lib/types/classes/stream/responses/get_group_scene_item_list.dart`
- Event classes:
  - `lib/types/classes/stream/events/scene_item_enable_state_changed.dart`
  - `lib/types/classes/stream/events/scene_item_created.dart`
  - `lib/types/classes/stream/events/scene_item_removed.dart`
  - `lib/types/classes/stream/events/scene_item_list_reindexed.dart`
- Handler: `lib/stores/views/dashboard.dart`

**Status:** ✅ Fully implemented

### 3.4 Audio Control

#### Volume and Mute

**Requests:**
- `GetInputList` - Get all inputs (includes audio sources) ✅ (has response class)
- `GetInputVolume` - Get input volume ✅ (has response class)
- `SetInputVolume` - Set input volume ✅ (in `RequestType` enum)
- `GetInputMute` - Get mute state ✅ (has response class)
- `SetInputMute` - Set mute state ✅ (in `RequestType` enum)
- `GetSpecialInputs` - Get desktop audio, mic sources ✅ (has response class)

**Events:**
- `InputVolumeChanged` - Input volume changed ✅ (has event class)
- `InputMuteStateChanged` - Input mute state changed ✅ (has event class)
- `InputVolumeMeters` - Real-time volume levels ✅ (has event class)
- `InputNameChanged` - Input renamed ✅ (has event class)

**Files:**
- Request enum: `lib/types/enums/request_type.dart`
- Response classes:
  - `lib/types/classes/stream/responses/get_input_list.dart`
  - `lib/types/classes/stream/responses/get_input_volume.dart`
  - `lib/types/classes/stream/responses/get_input_mute.dart`
  - `lib/types/classes/stream/responses/get_special_inputs.dart`
- Event classes:
  - `lib/types/classes/stream/events/input_volume_changed.dart`
  - `lib/types/classes/stream/events/input_mute_state_changed.dart`
  - `lib/types/classes/stream/events/input_volume_meters.dart`
  - `lib/types/classes/stream/events/input_name_changed.dart`
- Handler: `lib/stores/views/dashboard.dart`

**Status:** ⚠️ **BROKEN - Audio levels load initially but do not update in real-time**

**Known Issue Details:**
- Audio levels are displayed when first connecting to OBS
- After initial load, the levels do not update even though audio is playing
- InputVolumeMeters events may not be received after initial connection
- This is a **HIGH PRIORITY BUG** that affects core functionality

**Potential Root Causes:**
1. Event subscription includes InputVolumeMeters (bit 16 is set in 131071) ✅
2. Event data parsing may be incorrect (accessing wrong JSON path) ⚠️
3. Event handler may not be triggered for subsequent events ⚠️
4. WebSocket stream may not be maintaining event listeners ⚠️

See Section 4.3 and 4.8 for detailed investigation steps.

### 3.5 Statistics

#### OBS Stats and Performance Metrics

**Requests:**
- `GetStats` - Get OBS statistics ✅ (has response class)

**Batch Request:**
- `RequestBatchType.Stats` - Batched stats request ✅ (implemented)

**Files:**
- Request enum: `lib/types/enums/request_type.dart`
- Response class: `lib/types/classes/stream/responses/get_stats.dart`
- Batch response: `lib/types/classes/stream/batch_responses/stats.dart`
- Handler: `lib/stores/views/dashboard.dart`

**Status:** ✅ Fully implemented

### 3.6 Studio Mode

**Requests:**
- `GetStudioModeEnabled` - Check if studio mode is active ✅ (has response class)
- `SetStudioModeEnabled` - Enable/disable studio mode ✅ (in `RequestType` enum)
- `TransitionToProgram` - Transition preview to program ✅ (in `RequestType` enum)

**Events:**
- `StudioModeStateChanged` - Studio mode toggled ✅ (has event class)

**Files:**
- Request enum: `lib/types/enums/request_type.dart`
- Response class: `lib/types/classes/stream/responses/get_studio_mode_enabled.dart`
- Event class: `lib/types/classes/stream/events/studio_mode_switched.dart`
- Handler: `lib/stores/views/dashboard.dart`

**Status:** ✅ Fully implemented

### 3.7 Scene Transitions

**Requests:**
- `GetSceneTransitionList` - Get available transitions ✅ (has response class)
- `GetCurrentSceneTransition` - Get current transition ✅ (has response class)
- `SetCurrentSceneTransition` - Set transition ✅ (in `RequestType` enum)
- `SetCurrentSceneTransitionDuration` - Set transition duration ✅ (in `RequestType` enum)

**Events:**
- `CurrentSceneTransitionChanged` - Transition changed ✅ (has event class)
- `CurrentSceneTransitionDurationChanged` - Duration changed ✅ (has event class)
- `SceneTransitionStarted` - Transition began ✅ (in `EventType` enum)

**Files:**
- Request enum: `lib/types/enums/request_type.dart`
- Response classes:
  - `lib/types/classes/stream/responses/get_scene_transition_list.dart`
  - `lib/types/classes/stream/responses/get_current_scene_transition.dart`
- Event classes:
  - `lib/types/classes/stream/events/current_scene_transition_changed.dart`
  - `lib/types/classes/stream/events/transition_duration_changed.dart`
- Handler: `lib/stores/views/dashboard.dart`

**Status:** ✅ Fully implemented

### 3.8 Scene Collections and Profiles

**Requests:**
- `GetSceneCollectionList` - Get scene collections ✅ (has response class)
- `SetCurrentSceneCollection` - Switch scene collection ✅ (in `RequestType` enum)
- `GetProfileList` - Get profiles ✅ (has response class)
- `SetCurrentProfile` - Switch profile ✅ (in `RequestType` enum)

**Events:**
- `SceneCollectionListChanged` - Collections list changed ✅ (has event class)
- `CurrentSceneCollectionChanging` - Collection change starting ✅ (has event class)
- `CurrentSceneCollectionChanged` - Collection changed ✅ (has event class)
- `ProfileListChanged` - Profiles list changed ✅ (has event class)
- `CurrentProfileChanged` - Profile changed ✅ (has event class)

**Files:**
- Request enum: `lib/types/enums/request_type.dart`
- Response classes:
  - `lib/types/classes/stream/responses/get_scene_collection_list.dart`
  - `lib/types/classes/stream/responses/get_profile_list.dart`
- Event classes:
  - `lib/types/classes/stream/events/scene_collection_list_changed.dart`
  - `lib/types/classes/stream/events/current_scene_collection_changing.dart`
  - `lib/types/classes/stream/events/current_scene_collection_changed.dart`
  - `lib/types/classes/stream/events/profile_list_changed.dart`
  - `lib/types/classes/stream/events/current_profile_changed.dart`
- Handler: `lib/stores/views/dashboard.dart`

**Status:** ✅ Fully implemented

### 3.9 Replay Buffer

**Requests:**
- `GetReplayBufferStatus` - Get replay buffer status ✅ (has response class)
- `ToggleReplayBuffer` - Toggle replay buffer ✅ (in `RequestType` enum)
- `SaveReplayBuffer` - Save replay buffer ✅ (in `RequestType` enum)

**Events:**
- `ReplayBufferStateChanged` - Replay buffer state changed ✅ (has event class)

**Files:**
- Request enum: `lib/types/enums/request_type.dart`
- Response class: `lib/types/classes/stream/responses/get_replay_buffer_status.dart`
- Event class: `lib/types/classes/stream/events/replay_buffer_state_changed.dart`
- Handler: `lib/stores/views/dashboard.dart`

**Status:** ✅ Fully implemented

### 3.10 Virtual Camera

**Requests:**
- `GetVirtualCamStatus` - Get virtual camera status ✅ (has response class)
- `ToggleVirtualCam` - Toggle virtual camera ✅ (in `RequestType` enum)

**Events:**
- `VirtualcamStateChanged` - Virtual camera state changed ✅ (has event class)

**Files:**
- Request enum: `lib/types/enums/request_type.dart`
- Response class: `lib/types/classes/stream/responses/get_virtual_cam_status.dart`
- Event class: `lib/types/classes/stream/events/virtual_cam_state_changed.dart`
- Handler: `lib/stores/views/dashboard.dart`

**Status:** ✅ Fully implemented

### 3.11 Miscellaneous

**Requests:**
- `GetVersion` - Get OBS and plugin version ✅ (has response class)
- `GetSourceScreenshot` - Capture source screenshot ✅ (has response class)
- `GetHotkeyList` - Get hotkey list ✅ (has response class)
- `TriggerHotkeyByName` - Trigger hotkey ✅ (in `RequestType` enum)
- `PlayPauseMedia` - Control media playback ✅ (in `RequestType` enum)
- `GetInputDefaultSettings` - Get input default settings ✅ (in `RequestType` enum, has response class)

**Events:**
- `ExitStarted` - OBS is shutting down ✅ (in `EventType` enum)
- `ScenesChanged` - Scenes list changed ⚠️ (in `EventType` enum, verify if this is v5.x or legacy)

**Files:**
- Request enum: `lib/types/enums/request_type.dart`
- Response classes:
  - `lib/types/classes/stream/responses/get_version.dart`
  - `lib/types/classes/stream/responses/get_source_screenshot.dart`
  - `lib/types/classes/stream/responses/get_hotkey_list.dart`
  - `lib/types/classes/stream/responses/get_input_default_settings.dart`
- Handler: `lib/stores/views/dashboard.dart`

**Status:** ✅ Mostly implemented, `ScenesChanged` event needs verification

### 3.12 Chat Integration (Twitch/YouTube)

**Impact:** ❌ None - Chat integration is handled separately and does not rely on obs-websocket

**Status:** ✅ N/A - No changes required

---

## 4. OBS Blade Codebase Hotspots Requiring Updates

### 4.1 WebSocket Client Module

**Location:** `lib/stores/shared/network.dart`, `lib/utils/network_helper.dart`

**Current Implementation:**
- ✅ Uses `web_socket_channel: ^2.4.0` package
- ✅ Correct v5.x OpCode handling
- ✅ Correct port default (4455)
- ✅ Proper authentication flow
- ✅ Event subscription with bitmask

**Potential Issues:**
1. ⚠️ **Event Subscription Value:** Currently using `131071` which may not be the intended value
   - **Recommendation:** Review if all event categories are needed, consider using `2047` for standard events only

2. ⚠️ **Error Handling:** Verify error codes and status codes match v5.x specification
   - File: `lib/types/enums/web_socket_codes/request_status.dart`
   - Should verify all status codes are from v5.x spec

**Code Example (Current):**
```dart
// lib/utils/authentication_helper.dart
static void identify(Session activeSession) {
  activeSession.socket.sink.add(
    jsonEncode({
      'op': WebSocketOpCode.Identify.identifier,
      'd': {
        'rpcVersion': 1,
        'authentication': AuthenticationHelper._getAuthRequestContent(
            activeSession.connection),
        'eventSubscriptions': 131071  // ⚠️ Review this value
      }
    }),
  );
}
```

**Action Items:**
- [ ] Review and document why `131071` is used for event subscriptions
- [ ] Consider adding a configuration option for users to control event subscription level
- [ ] Verify all `WebSocketCloseCode` values match v5.x specification
- [ ] Ensure reconnection logic handles v5.x protocol correctly

### 4.2 Request Builders

**Location:** `lib/utils/network_helper.dart`

**Current Implementation:**
- ✅ Correct v5.x request format with `requestType`, `requestId`, `requestData`
- ✅ UUID generation for request IDs
- ✅ Batch request support with execution types

**Potential Issues:**
1. ✅ Request format is correct
2. ✅ Batch request format is correct
3. ⚠️ **Request Body Caching:** The `requestBodyByUUID` map stores request bodies for `Get*` requests
   - This is to remember what was requested when response arrives
   - Verify this pattern works correctly with all v5.x responses

**Code Example (Current):**
```dart
// lib/utils/network_helper.dart
static void makeRequest(
  IOWebSocketChannel channel,
  RequestType request, [
  Map<String, dynamic>? fields,
  bool customContent = false,
]) {
  String requestUUID = const Uuid().v4();
  
  if (fields != null && request.name.startsWith('Get')) {
    NetworkHelper.requestBodyByUUID[requestUUID] = fields;
  }
  
  channel.sink.add(
    json.encode(
      _requestObject(
        customContent
            ? fields!
            : {
                'requestType': request.name,
                'requestId': requestUUID,
                'requestData': {
                  if (fields != null) ...fields,
                },
              },
      ),
    ),
  );
}
```

**Action Items:**
- [ ] Verify `requestBodyByUUID` pattern is still needed with v5.x responses
- [ ] Ensure all request parameter names match v5.x specification (e.g., `sceneName` not `name`)
- [ ] Add request validation to ensure required parameters are present

### 4.3 Event Handlers

**Location:** `lib/stores/views/dashboard.dart`, `lib/types/classes/stream/events/*.dart`

**Current Implementation:**
- ✅ Event classes correctly parse v5.x event format
- ✅ Event types enum covers all major v5.x events
- ✅ Dashboard store correctly handles events

**Potential Issues:**
1. ⚠️ **Legacy Event Names:** Some event names in the enum may be v4.x holdovers
   - `SwitchScenes` - May be legacy, should use `CurrentProgramSceneChanged`
   - `ScenesChanged` - Verify this is correct v5.x event name
   - `TransitionBegin` - Verify event name and payload structure

2. ⚠️ **Event Payload Access:** Ensure all event classes access the correct fields from `eventData`

**Code Example (Event Class):**
```dart
// lib/types/classes/stream/events/stream_state_changed.dart
class StreamStateChangedEvent extends BaseEvent {
  StreamStateChangedEvent(super.json);
  
  bool get outputActive => this.json['outputActive'];  // ⚠️ Should be this.json['eventData']['outputActive']
  String get outputState => this.json['outputState'];  // ⚠️ Should be this.json['eventData']['outputState']
}
```

**Action Items:**
- [ ] Audit all event classes to ensure they access fields from `eventData` not root `json`
- [ ] **PRIORITY: Debug InputVolumeMeters event handling (see Section 4.8)**
- [ ] Remove or update legacy event names (`SwitchScenes`, verify `ScenesChanged`)
- [ ] Add event classes for any missing v5.x events
- [ ] Document which events are high-volume and their performance impact

### 4.8 Audio Level Streaming Issue (HIGH PRIORITY)

**Location:** `lib/stores/views/dashboard.dart` (line 791-806), `lib/types/classes/stream/events/input_volume_meters.dart`

**Issue Description:**

Audio levels display correctly when first connecting to OBS, but then stop updating in real-time. The InputVolumeMeters event appears to fire once initially but not continuously every 50ms as expected.

**Current Implementation Analysis:**

1. **Event Subscription:** ✅ CORRECT
   - Current value: `131071` includes bit 16 (InputVolumeMeters)
   - Calculation: 131071 includes 65536 (2^16)
   - **Subscription is correct** - InputVolumeMeters should be received

2. **Event Class:** ✅ APPEARS CORRECT
   ```dart
   // lib/types/classes/stream/events/input_volume_meters.dart
   class InputVolumeMetersEvent extends BaseEvent {
     InputVolumeMetersEvent(super.json);
     
     List<InputLevel> get inputs =>
         List.from(this.json['inputs'].map((input) => InputLevel.fromJSON(input)));
   }
   ```
   - Inherits from BaseEvent which extracts `eventData`
   - Should access `json['inputs']` which is already `eventData['inputs']`

3. **Event Handler:** ⚠️ POTENTIAL ISSUE
   ```dart
   // lib/stores/views/dashboard.dart (lines 791-806)
   case EventType.InputVolumeMeters:
     InputVolumeMetersEvent inputVolumeMetersEvent =
         InputVolumeMetersEvent(event.jsonRAW);  // Uses jsonRAW, not json!
     
     for (var input in this.allInputs) {
       try {
         InputLevel inputLevel = inputVolumeMetersEvent.inputs.firstWhere(
             (inputLevel) => inputLevel.inputName == input.inputName);
         
         input.inputLevelsMul = inputLevel.inputLevelsMul;
       } catch (e) {}
     }
     
     this.allInputs = this.allInputs;  // Triggers observable update
     
     break;
   ```

4. **Base Event Class:** ✅ CORRECT
   ```dart
   // lib/types/classes/stream/events/base.dart
   BaseEvent(Map<String, dynamic> json)
       : jsonRAW = json,
         json = json['d']['eventData'] ?? {};
   ```
   - Correctly extracts `eventData` from `d` envelope

**Root Cause Analysis:**

The implementation looks correct! The event subscription includes InputVolumeMeters, the BaseEvent class correctly extracts eventData, and the handler processes the event. However, audio levels stop updating after initial connection.

**Possible Issues:**

1. **Stream Listener Not Maintained:**
   - Check `lib/stores/shared/network.dart` `watchOBSStream()` method
   - Verify the broadcast stream stays active
   - Confirm no stream subscription cancellation

2. **Event Filtering:**
   - Line 613 in dashboard.dart: `if (event.eventType != EventType.InputVolumeMeters)`
   - This suggests InputVolumeMeters is filtered differently - investigate why
   - May be a performance optimization that breaks functionality

3. **Observable Update Not Triggering:**
   - `this.allInputs = this.allInputs;` triggers MobX observable
   - Verify MobX reactions are set up correctly in UI
   - Check if UI actually re-renders on allInputs change

4. **WebSocket Message Frequency:**
   - InputVolumeMeters fires every 50ms (20x per second)
   - Verify WebSocket can handle this message rate
   - Check for message queue overflow or throttling

**Investigation Steps:**

1. **Add Comprehensive Logging:**
   ```dart
   case EventType.InputVolumeMeters:
     GeneralHelper.advLog('InputVolumeMeters event received at ${DateTime.now()}');
     GeneralHelper.advLog('Event data: ${event.jsonRAW}');
     
     InputVolumeMetersEvent inputVolumeMetersEvent =
         InputVolumeMetersEvent(event.jsonRAW);
     
     GeneralHelper.advLog('Parsed ${inputVolumeMetersEvent.inputs.length} inputs');
     // ... rest of handler
   ```

2. **Check Event Stream Continuity:**
   - In `network.dart`, log every OpCode 5 (Event) message received
   - Specifically track InputVolumeMeters event type
   - Determine if events stop arriving or stop being processed

3. **Verify Event Subscription:**
   - Add logging to Identify handshake to confirm eventSubscriptions value sent
   - Consider using 67583 (2047 + 65536) for cleaner subscription
   - Test with Reidentify to change subscriptions after connection

4. **Test Event Data Structure:**
   - Log raw JSON of InputVolumeMeters events
   - Verify structure matches protocol specification
   - Compare initial event vs subsequent events

5. **Check Stream Handling:**
   ```dart
   // lib/stores/shared/network.dart
   void handleStream() {
     this.watchOBSStream().listen((message) {
       if (message is BaseEvent) {
         _handleEvent(message);
       }
     });
   }
   ```
   - Verify this subscription stays active
   - Check for any error handlers that might silently fail
   - Ensure broadcast stream continues after initial events

**Recommended Fixes:**

1. **Immediate Fix - Enhanced Logging:**
   - Add detailed logging throughout event pipeline
   - Track message flow from WebSocket → BaseEvent → Handler → UI
   - Identify exactly where messages stop flowing

2. **Potential Fix - Clean Up Event Subscription:**
   ```dart
   // lib/utils/authentication_helper.dart
   'eventSubscriptions': 67583  // 2047 + 65536 (All standard + InputVolumeMeters)
   ```

3. **Potential Fix - Verify Stream Handling:**
   - Ensure `watchOBSStream()` doesn't complete prematurely
   - Verify broadcast stream is properly maintained
   - Check that no reconnection logic interferes

4. **Potential Fix - Event Handler Robustness:**
   ```dart
   case EventType.InputVolumeMeters:
     try {
       InputVolumeMetersEvent inputVolumeMetersEvent =
           InputVolumeMetersEvent(event.jsonRAW);
       
       if (inputVolumeMetersEvent.inputs.isEmpty) {
         GeneralHelper.advLog('Warning: InputVolumeMeters event has no inputs');
         break;
       }
       
       for (var input in this.allInputs) {
         try {
           InputLevel inputLevel = inputVolumeMetersEvent.inputs.firstWhere(
               (inputLevel) => inputLevel.inputName == input.inputName);
           
           input.inputLevelsMul = inputLevel.inputLevelsMul;
         } catch (e) {
           // Input not found in this event - this is normal
         }
       }
       
       this.allInputs = ObservableList.of(this.allInputs);  // Force new list for MobX
     } catch (e) {
       GeneralHelper.advLog('Error handling InputVolumeMeters: $e', level: LogLevel.Error);
     }
     break;
   ```

**Testing Plan:**

1. Add logging and monitor events for 30 seconds after connection
2. Verify InputVolumeMeters events are continuously received
3. Check if event count matches expected rate (~20 per second)
4. Confirm UI updates when input levels change
5. Test with different audio sources (mic, desktop audio, media)

**Reference Documentation:**

See `.github/OBS_WEBSOCKET_V5_PROTOCOL_REFERENCE.md` for:
- InputVolumeMeters event specification
- Event subscription bitmask details
- Troubleshooting guide for event streaming issues
- Official obs-websocket protocol documentation links

**Priority:** 🔴 **CRITICAL** - This breaks core audio monitoring functionality

### 4.4 Response Handlers

**Location:** `lib/types/classes/stream/responses/*.dart`

**Current Implementation:**
- ✅ Response classes exist for all major requests
- ✅ Response base class handles v5.x format

**Potential Issues:**
1. ⚠️ **Response Data Access:** Responses should access data from `responseData` field
2. ⚠️ **Status Checking:** Verify `requestStatus` is checked for success/failure

**Code Example:**
```dart
// lib/types/classes/stream/responses/base.dart
abstract class BaseResponse extends Message {
  BaseResponse(super.json);
  
  // ⚠️ Need to verify these access patterns
  // v5.x responses have structure:
  // {
  //   "op": 7,
  //   "d": {
  //     "requestType": "...",
  //     "requestId": "...",
  //     "requestStatus": {
  //       "result": true,
  //       "code": 100
  //     },
  //     "responseData": {
  //       // Actual response data here
  //     }
  //   }
  // }
}
```

**Action Items:**
- [ ] Audit all response classes to ensure they parse `responseData` correctly
- [ ] Add status code checking in response classes
- [ ] Document error handling for failed requests
- [ ] Verify field names match v5.x specification (e.g., `outputActive` vs `isActive`)

### 4.5 Feature Controllers/Widgets

**Location:** `lib/views/dashboard/`, `lib/stores/views/dashboard.dart`

**Current Implementation:**
- ✅ Dashboard store uses correct request types
- ✅ UI controllers call requests with proper parameters

**Potential Issues:**
1. ⚠️ **Parameter Names:** Ensure all request calls use v5.x parameter names
   - `sceneName` not `scene-name` or `name`
   - `inputName` not `sourceName`
   - `sceneItemId` not `item` or `id`

**Action Items:**
- [ ] Audit all `NetworkHelper.makeRequest()` calls for correct parameter names
- [ ] Verify batch requests use correct parameter names
- [ ] Test error scenarios (invalid scene name, missing input, etc.)

### 4.6 Configuration and Defaults

**Location:** `lib/stores/views/home.dart`, `lib/utils/network_helper.dart`

**Current Implementation:**
- ✅ Default port is 4455
- ✅ Auto-discovery uses 4455
- ✅ Connection object stores port correctly

**Action Items:**
- [ ] Verify UI displays correct port (4455) in settings/help text
- [ ] Update any hardcoded port references in comments or documentation
- [ ] Ensure QR code generation uses correct port

### 4.7 README and Documentation

**Location:** `README.md`, inline comments

**Current Implementation:**
- ✅ README correctly mentions obs-websocket 5.X requirement
- ✅ README mentions OBS 28.0+ built-in support

**Potential Improvements:**
1. Add troubleshooting section for common v5.x issues
2. Document event subscription levels and performance implications
3. Add section about authentication being required by default
4. Document minimum OBS Studio version (27.x recommended, 28.0+ built-in)

**Action Items:**
- [ ] Add v5.x protocol version to README
- [ ] Document authentication requirements
- [ ] Add troubleshooting section for connection issues
- [ ] Update screenshots if they show outdated plugin UI

---

## 5. Migration Checklist for Cloud Agent

### Phase 1: Verification and Auditing

- [ ] **🔴 CRITICAL: Debug and Fix Audio Level Streaming Issue**
  - [ ] Add comprehensive logging throughout InputVolumeMeters event pipeline
  - [ ] Monitor WebSocket for continuous event reception (should be ~20/second)
  - [ ] Verify stream listener remains active after initial connection
  - [ ] Check MobX observable update triggering
  - [ ] Test with different audio sources and verify real-time updates
  - [ ] See Section 4.8 for detailed investigation steps

- [ ] **Verify Event Data Access Patterns**
  - [ ] Check all event classes in `lib/types/classes/stream/events/`
  - [ ] Ensure they access fields from `json['eventData']` not `json` directly
  - [ ] Update any incorrect field access patterns

- [ ] **Verify Response Data Access Patterns**
  - [ ] Check all response classes in `lib/types/classes/stream/responses/`
  - [ ] Ensure they access fields from `json['responseData']` if nested
  - [ ] Verify `requestStatus` is being checked

- [ ] **Review Event Subscription Value**
  - [ ] Current value is 131071 which includes InputVolumeMeters (bit 16) ✅
  - [ ] However, it also sets undefined intermediate bits 11-15 ⚠️
  - [ ] Consider changing to 67583 (2047 + 65536) for cleaner implementation
  - [ ] Add configuration option for event subscription level (optional)
  - [ ] Document the subscription value choice in code comments

- [ ] **Audit Legacy Event Names**
  - [ ] Verify `SwitchScenes` event - should use `CurrentProgramSceneChanged`
  - [ ] Verify `ScenesChanged` event - confirm v5.x event name
  - [ ] Check `TransitionBegin` and other transition events
  - [ ] Remove or update any confirmed v4.x legacy events

- [ ] **Verify Request Parameter Names**
  - [ ] Check all `makeRequest()` calls in dashboard store
  - [ ] Ensure `sceneName`, `inputName`, `sceneItemId` are used correctly
  - [ ] Verify no v4.x parameter names remain (`sourceName`, etc.)

### Phase 2: Testing and Validation

- [ ] **Connection Testing**
  - [ ] Test connection to OBS 28.0+ (built-in websocket)
  - [ ] Test connection to OBS 27.x with v5.x plugin
  - [ ] Test with authentication enabled/disabled
  - [ ] Test auto-discovery on local network

- [ ] **🔴 Audio Level Testing (HIGH PRIORITY)**
  - [ ] Test InputVolumeMeters event reception rate (should be ~20/sec)
  - [ ] Verify audio levels update in real-time during playback
  - [ ] Test with mic/aux audio
  - [ ] Test with desktop audio
  - [ ] Test with media sources
  - [ ] Monitor for memory leaks during extended sessions
  - [ ] Check battery impact on mobile devices

- [ ] **Request/Response Testing**
  - [ ] Test all stream control requests (start/stop stream/record)
  - [ ] Test all scene management requests
  - [ ] Test all audio control requests
  - [ ] Test scene item visibility toggles
  - [ ] Test stats retrieval
  - [ ] Test batch requests

- [ ] **Event Handling Testing**
  - [ ] Verify all event handlers receive correct data
  - [ ] Test high-volume events (InputVolumeMeters)
  - [ ] Test scene change events
  - [ ] Test audio change events
  - [ ] Test collection/profile change events

- [ ] **Error Handling Testing**
  - [ ] Test invalid request parameters
  - [ ] Test connection loss and reconnection
  - [ ] Test authentication failure
  - [ ] Test OBS shutdown handling

### Phase 3: Documentation and Polish

- [ ] **Code Documentation**
  - [ ] Add comments explaining event subscription bitmask
  - [ ] Document any v5.x-specific behavior
  - [ ] Add examples of correct request/event usage

- [ ] **User Documentation**
  - [ ] Update README with v5.x requirements
  - [ ] Add troubleshooting section
  - [ ] Document authentication setup
  - [ ] Add OBS version compatibility matrix

- [ ] **Code Cleanup**
  - [ ] Remove any unused v4.x code
  - [ ] Clean up debug logging
  - [ ] Optimize event subscription for performance

### Phase 4: Build and Release Preparation

- [ ] **Dependency Updates**
  - [ ] Verify `web_socket_channel` is current version
  - [ ] Check for any websocket-related dependencies

- [ ] **Platform Testing**
  - [ ] Build and test on iOS
  - [ ] Build and test on Android
  - [ ] Run `flutter analyze` - no errors
  - [ ] Run any existing tests

- [ ] **Version Bump**
  - [ ] Update version in `pubspec.yaml`
  - [ ] Update changelog with v5.x verification notes
  - [ ] Tag release as "v5.x compatible"

---

## 6. Testing Matrix and Validation Steps

### 6.1 Environment Combinations

| OBS Version | WebSocket Version | Source | Port | Expected Result |
|-------------|-------------------|--------|------|-----------------|
| 28.0+ | 5.x (built-in) | Built-in | 4455 | ✅ Full functionality |
| 27.2.4 | 5.x (plugin) | Plugin | 4455 | ✅ Full functionality |
| 27.1.x | 5.x (plugin) | Plugin | 4455 | ⚠️ Should work, needs testing |
| 26.x | 5.x (plugin) | Plugin | 4455 | ❌ Unsupported, may work |
| 28.0+ | 5.x (built-in) | Built-in | Custom | ✅ Should work with manual config |

### 6.2 Authentication Testing

**Test Cases:**
- [ ] Connect with authentication enabled (default)
  - [ ] Correct password
  - [ ] Incorrect password
  - [ ] Empty password
- [ ] Connect with authentication disabled (if possible)
- [ ] Test authentication timeout
- [ ] Test reconnection with authentication

### 6.3 Feature-by-Feature Validation

#### Streaming
- [ ] Start streaming
- [ ] Stop streaming
- [ ] Toggle streaming
- [ ] Verify `StreamStateChanged` event
- [ ] Check stream statistics
- [ ] Verify bitrate, FPS, dropped frames display

#### Recording
- [ ] Start recording
- [ ] Stop recording
- [ ] Pause recording
- [ ] Resume recording
- [ ] Verify `RecordStateChanged` event
- [ ] Check recording statistics

#### Scene Management
- [ ] List all scenes
- [ ] Switch to different scene
- [ ] Verify `CurrentProgramSceneChanged` event
- [ ] Create scene (if supported)
- [ ] Verify scene list updates

#### Scene Items
- [ ] List scene items
- [ ] Toggle scene item visibility
- [ ] Verify `SceneItemEnableStateChanged` event
- [ ] Test with nested groups
- [ ] Verify item list updates

#### Audio Control
- [ ] List audio inputs
- [ ] Get input volume
- [ ] Set input volume
- [ ] Mute input
- [ ] Unmute input
- [ ] Verify `InputVolumeChanged` event
- [ ] Verify `InputMuteStateChanged` event
- [ ] Test volume meters

#### Studio Mode
- [ ] Enable studio mode
- [ ] Disable studio mode
- [ ] Set preview scene
- [ ] Transition to program
- [ ] Verify `StudioModeStateChanged` event

#### Transitions
- [ ] List transitions
- [ ] Set transition
- [ ] Set transition duration
- [ ] Verify transition events

#### Scene Collections
- [ ] List scene collections
- [ ] Switch scene collection
- [ ] Verify `CurrentSceneCollectionChanging` event
- [ ] Verify `CurrentSceneCollectionChanged` event
- [ ] Ensure polling pauses during change (as recommended)

#### Profiles
- [ ] List profiles
- [ ] Switch profile
- [ ] Verify `CurrentProfileChanged` event

#### Replay Buffer
- [ ] Get status
- [ ] Start replay buffer
- [ ] Save replay
- [ ] Stop replay buffer
- [ ] Verify `ReplayBufferStateChanged` event

#### Virtual Camera
- [ ] Get status
- [ ] Start virtual camera
- [ ] Stop virtual camera
- [ ] Verify `VirtualcamStateChanged` event

### 6.4 Network and Connectivity

**Test Cases:**
- [ ] Auto-discovery on WiFi network
  - [ ] Single OBS instance
  - [ ] Multiple OBS instances
  - [ ] No OBS instances (graceful handling)
- [ ] Manual IP entry
  - [ ] Valid IPv4 address
  - [ ] Valid hostname
  - [ ] Invalid address (error handling)
- [ ] Custom port entry
- [ ] Connection loss during streaming
  - [ ] Auto-reconnection
  - [ ] Manual reconnection
  - [ ] State preservation
- [ ] OBS shutdown while connected
  - [ ] Graceful disconnect
  - [ ] `ExitStarted` event handling

### 6.5 Performance Testing

**Test Cases:**
- [ ] Monitor memory usage during long session
- [ ] Monitor CPU usage with high-volume events
- [ ] Test with `InputVolumeMeters` enabled
- [ ] Test with multiple scene items
- [ ] Test rapid scene switching
- [ ] Test batch requests performance

### 6.6 Platform-Specific Testing

#### iOS
- [ ] Build succeeds without errors
- [ ] App launches correctly
- [ ] WebSocket connection works
- [ ] Background/foreground transitions
- [ ] Network permission handling

#### Android
- [ ] Build succeeds without errors
- [ ] App launches correctly
- [ ] WebSocket connection works
- [ ] Background/foreground transitions
- [ ] Network permission handling

#### Code Quality
- [ ] `flutter analyze` passes with no errors
- [ ] `flutter test` passes (if tests exist)
- [ ] No memory leaks detected
- [ ] No deprecated API usage warnings

---

## 7. Known Risks and Mitigation

### 7.1 Breaking Changes for Users

**Risk:** Users running old OBS versions with v4.x plugin will not be able to connect.

**Likelihood:** Low - OBS Blade already targets v5.x

**Mitigation:**
- ✅ README already documents v5.x requirement
- Add version check on connection to provide helpful error message
- Consider showing OBS version in connection dialog
- Provide clear upgrade instructions in error message

### 7.2 Event Data Access Issues

**Risk:** If event classes access data from wrong JSON path, features may break silently.

**Likelihood:** Medium - This needs verification

**Mitigation:**
- Systematically audit all event classes
- Add comprehensive logging for event parsing
- Write unit tests for event parsing
- Test with actual OBS instance thoroughly

### 7.3 Response Data Access Issues

**Risk:** If response classes access data from wrong JSON path, features may break or show incorrect data.

**Likelihood:** Medium - This needs verification

**Mitigation:**
- Systematically audit all response classes
- Verify against official v5.x protocol documentation
- Add response validation and error checking
- Log raw responses during development for debugging

### 7.4 Event Subscription Performance

**Risk:** Current `131071` subscription value may include high-volume events that impact performance.

**Likelihood:** Medium - Depends on event subscription interpretation

**Mitigation:**
- Document current event subscription rationale
- Test performance with different subscription levels
- Consider making it configurable in advanced settings
- Monitor for user complaints about battery/performance

### 7.5 Incomplete Request Parameter Migration

**Risk:** Some requests may use incorrect parameter names (v4.x style).

**Likelihood:** Low - Code review suggests v5.x compliance

**Mitigation:**
- Audit all request calls systematically
- Test all features end-to-end
- Add parameter validation before sending requests
- Log failed requests with details

### 7.6 Upstream Compatibility

**Risk:** Changes may diverge from upstream repository conventions.

**Likelihood:** Low - OBS Blade is already v5.x

**Mitigation:**
- Follow existing code style
- Keep changes focused on verification/fixes
- Document all changes clearly
- Prepare clean commits for potential PR

### 7.7 Regression in Edge Cases

**Risk:** Less-used features may have subtle v4.x assumptions.

**Likelihood:** Medium - Not all features are equally used

**Mitigation:**
- Test all features systematically
- Pay special attention to:
  - Group scene items
  - Batch requests
  - Scene collections switching
  - Studio mode transitions
- Add automated tests for critical paths

---

## 8. References and Resources

### Official obs-websocket Documentation

1. **obs-websocket 5.x Protocol Specification**
   - GitHub: https://github.com/obsproject/obs-websocket/blob/master/docs/generated/protocol.md
   - Protocol JSON: https://github.com/obsproject/obs-websocket/blob/master/docs/generated/protocol.json
   - Design Goals: https://github.com/obsproject/obs-websocket/blob/master/docs/generated/protocol.md#design-goals

2. **Notable Changes Between 4.x and 5.x**
   - Wiki: https://github.com/obsproject/obs-websocket/wiki/Notable-changes-between-4.x-and-5.x

3. **obs-websocket Repository**
   - Main: https://github.com/obsproject/obs-websocket
   - Releases: https://github.com/obsproject/obs-websocket/releases

### Community Migration Resources

4. **obs-websocket 4.x to 5.x Migration Guide**
   - GitHub: https://github.com/msikma/obsws-4to5
   - Migration document: https://github.com/msikma/obsws-4to5/blob/main/migration-guide.md

5. **obs-websocket-js (JavaScript client)**
   - Repository: https://github.com/obs-websocket-community-projects/obs-websocket-js
   - v5 Breaking Changes: https://github.com/obs-websocket-community-projects/obs-websocket-js/releases/tag/v5.0.0

### OBS Blade Specific

6. **OBS Blade Repository**
   - Upstream: https://github.com/Kounex/obs_blade
   - Current work: This repository (user's fork)

7. **Flutter WebSocket Packages**
   - web_socket_channel: https://pub.dev/packages/web_socket_channel
   - Current version used: 2.4.0

### Technical References

8. **SHA256 and Base64 in Dart**
   - crypto package: https://pub.dev/packages/crypto (used for authentication)

9. **UUID Generation**
   - uuid package: https://pub.dev/packages/uuid (used for request IDs)

10. **Flutter State Management**
    - MobX: https://pub.dev/packages/mobx (used in OBS Blade)
    - GetIt: https://pub.dev/packages/get_it (dependency injection)

### Testing Resources

11. **OBS Studio Versions**
    - OBS Studio Releases: https://github.com/obsproject/obs-studio/releases
    - OBS 28.0 Release Notes: https://github.com/obsproject/obs-studio/releases/tag/28.0.0

12. **obs-websocket Debugging**
    - Enable debug logging in OBS: Tools → obs-websocket Settings → Enable Debug Logging
    - Check OBS logs: Help → Log Files → View Current Log

---

## Appendix A: Event Subscription Bitmask Reference

### Standard Event Categories (Bits 0-10)

| Category | Bit | Decimal | Description |
|----------|-----|---------|-------------|
| General | 0 | 1 | General events (ExitStarted, VendorEvent) |
| Config | 1 | 2 | Configuration changes |
| Scenes | 2 | 4 | Scene-related events |
| Inputs | 3 | 8 | Input/source events |
| Transitions | 4 | 16 | Transition events |
| Filters | 5 | 32 | Filter events |
| Outputs | 6 | 64 | Stream/record output events |
| SceneItems | 7 | 128 | Scene item events |
| MediaInputs | 8 | 256 | Media playback events |
| Vendors | 9 | 512 | Vendor-specific events |
| UI | 10 | 1024 | UI state changes |
| **All Standard** | 0-10 | **2047** | All standard categories combined |

### High-Volume Event Categories (Bits 16-19)

| Category | Bit | Decimal | Description |
|----------|-----|---------|-------------|
| InputVolumeMeters | 16 | 65536 | Volume meter updates (50ms intervals) |
| InputActiveStateChanged | 17 | 131072 | Input active state changes |
| InputShowStateChanged | 18 | 262144 | Input visibility changes |
| SceneItemTransformChanged | 19 | 524288 | Scene item transform changes |

### Common Combinations

| Name | Value | Calculation | Use Case |
|------|-------|-------------|----------|
| None | 0 | 0 | No events |
| All Standard | 2047 | 2^0 + 2^1 + ... + 2^10 | Normal usage |
| Standard + Volume | 67583 | 2047 + 65536 | With volume meters |
| Standard + Volume + Active | 198655 | 2047 + 65536 + 131072 | Full monitoring |
| **Current OBS Blade** | **131071** | **2^0 through 2^16** | All standard + volume meters + intermediate bits |

### Recommendation

For OBS Blade, consider:
- **2047** - For battery-conscious operation (standard events only)
- **67583** - For audio level monitoring (standard + InputVolumeMeters)
- **198655** - For comprehensive monitoring (standard + volume + active state)

---

## Appendix B: Request/Response Schema Examples

### Example: SetCurrentProgramScene

**Request:**
```json
{
  "op": 6,
  "d": {
    "requestType": "SetCurrentProgramScene",
    "requestId": "f819dcf0-89cc-11eb-8f0e-382c4ac93b9c",
    "requestData": {
      "sceneName": "Scene 1"
    }
  }
}
```

**Response:**
```json
{
  "op": 7,
  "d": {
    "requestType": "SetCurrentProgramScene",
    "requestId": "f819dcf0-89cc-11eb-8f0e-382c4ac93b9c",
    "requestStatus": {
      "result": true,
      "code": 100,
      "comment": ""
    }
  }
}
```

### Example: GetSceneList

**Request:**
```json
{
  "op": 6,
  "d": {
    "requestType": "GetSceneList",
    "requestId": "a1b2c3d4-89cc-11eb-8f0e-382c4ac93b9c"
  }
}
```

**Response:**
```json
{
  "op": 7,
  "d": {
    "requestType": "GetSceneList",
    "requestId": "a1b2c3d4-89cc-11eb-8f0e-382c4ac93b9c",
    "requestStatus": {
      "result": true,
      "code": 100
    },
    "responseData": {
      "currentProgramSceneName": "Scene 1",
      "currentPreviewSceneName": "Scene 2",
      "scenes": [
        {
          "sceneName": "Scene 1",
          "sceneIndex": 0
        },
        {
          "sceneName": "Scene 2",
          "sceneIndex": 1
        }
      ]
    }
  }
}
```

### Example: CurrentProgramSceneChanged Event

**Event:**
```json
{
  "op": 5,
  "d": {
    "eventType": "CurrentProgramSceneChanged",
    "eventIntent": 4,
    "eventData": {
      "sceneName": "Scene 2"
    }
  }
}
```

### Example: StreamStateChanged Event

**Event:**
```json
{
  "op": 5,
  "d": {
    "eventType": "StreamStateChanged",
    "eventIntent": 64,
    "eventData": {
      "outputActive": true,
      "outputState": "OBS_WEBSOCKET_OUTPUT_STARTED"
    }
  }
}
```

---

## Appendix C: Quick Reference Checklist

### ✅ Already Implemented Correctly
- [x] Protocol OpCodes (Hello, Identify, Identified, Request, Event, etc.)
- [x] Default port 4455
- [x] SHA256+Base64 authentication
- [x] Request format with `requestType`, `requestId`, `requestData`
- [x] Response format with `requestStatus`, `responseData`
- [x] Event subscription with bitmask
- [x] Batch requests with execution types
- [x] Input terminology (not "source")
- [x] All major v5.x requests in enum
- [x] All major v5.x events in enum
- [x] UUID generation for requests
- [x] Connection and reconnection logic

### ⚠️ Needs Verification
- [ ] Event data access (should use `eventData` field)
- [ ] Response data access (should use `responseData` field)
- [ ] **Event subscription value (131071 includes InputVolumeMeters ✅, but also sets undefined bits 11-15 ⚠️)**
- [ ] **🔴 CRITICAL: Audio level streaming (KNOWN ISSUE: loads initial data but does not update - see Section 4.8)**
- [ ] Legacy event names (SwitchScenes, ScenesChanged)
- [ ] Request parameter names across all calls
- [ ] Error status codes from v5.x specification

### 📝 Documentation Updates
- [ ] Add v5.x protocol version to README
- [ ] Document authentication requirements
- [ ] Add troubleshooting section
- [ ] Document event subscription options
- [ ] Update inline comments referencing protocol version

---

## Document Status

**Status:** ✅ Complete  
**Review Date:** January 13, 2026  
**Next Review:** After cloud agent implementation

**Key Finding:** OBS Blade is already largely v5.x compatible. Focus should be on:
1. **🔴 CRITICAL: Fixing audio level streaming (InputVolumeMeters event handling)**
2. Verifying event/response data access patterns
3. Confirming event subscription bitmask value (consider changing 131071 to 67583)
4. Removing any legacy event names

**Highest Priority:** The audio level streaming issue must be resolved. Audio levels load initially but do not update in real-time, which breaks core audio monitoring functionality. See Section 4.8 for detailed investigation and debugging steps.

---

**END OF DOCUMENT**
