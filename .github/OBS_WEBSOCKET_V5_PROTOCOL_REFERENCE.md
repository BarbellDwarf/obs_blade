# obs-websocket 5.x Protocol Reference (Key Sections)

This document contains key sections extracted from the official obs-websocket protocol documentation for offline reference.

**Source:** https://github.com/obsproject/obs-websocket/blob/master/docs/generated/protocol.md

---

## Event Subscriptions and High-Volume Events

### Overview

From the Identify OpCode documentation:

> `eventSubscriptions` is a bitmask of `EventSubscriptions` items to subscribe to events and event categories at will. By default, all event categories are subscribed, **except for events marked as high volume**. High volume events must be explicitly subscribed to.

### EventSubscription Enum Values

#### Standard Event Categories (Bits 0-10)

| Name | Identifier | Bit | Value | Description |
|------|------------|-----|-------|-------------|
| None | `0` | - | 0 | No events |
| General | `(1 << 0)` | 0 | 1 | General events |
| Config | `(1 << 1)` | 1 | 2 | Configuration changes |
| Scenes | `(1 << 2)` | 2 | 4 | Scene-related events |
| Inputs | `(1 << 3)` | 3 | 8 | Input/source events |
| Transitions | `(1 << 4)` | 4 | 16 | Transition events |
| Filters | `(1 << 5)` | 5 | 32 | Filter events |
| Outputs | `(1 << 6)` | 6 | 64 | Stream/record output events |
| SceneItems | `(1 << 7)` | 7 | 128 | Scene item events |
| MediaInputs | `(1 << 8)` | 8 | 256 | Media playback events |
| Vendors | `(1 << 9)` | 9 | 512 | Vendor-specific events |
| Ui | `(1 << 10)` | 10 | 1024 | UI state changes |
| **All** | `(General \| Config \| Scenes \| Inputs \| Transitions \| Filters \| Outputs \| SceneItems \| MediaInputs \| Vendors \| Ui)` | 0-10 | **2047** | All standard categories |

#### High-Volume Event Categories (Bits 16-19)

| Name | Identifier | Bit | Value | Description |
|------|------------|-----|-------|-------------|
| InputVolumeMeters | `(1 << 16)` | 16 | 65536 | Volume meter updates every 50ms |
| InputActiveStateChanged | `(1 << 17)` | 17 | 131072 | Input active state changes |
| InputShowStateChanged | `(1 << 18)` | 18 | 262144 | Input visibility changes |
| SceneItemTransformChanged | `(1 << 19)` | 19 | 524288 | Scene item transform changes |

### Important Note

**High-volume events are NOT included in EventSubscription::All (2047).** To receive high-volume events, you must explicitly add their bit values to your subscription bitmask.

**Examples:**
- All standard events: `2047`
- All standard + InputVolumeMeters: `2047 + 65536 = 67583`
- All standard + InputVolumeMeters + InputActiveStateChanged: `2047 + 65536 + 131072 = 198655`

---

## InputVolumeMeters Event

### Description

A high-volume event providing volume levels of all active inputs every 50 milliseconds.

**Event Details:**
- **Complexity Rating:** 4/5
- **Latest Supported RPC Version:** 1
- **Added in:** v5.0.0
- **Event Intent:** `EventSubscription::InputVolumeMeters` (bit 16, value 65536)

### Data Fields

| Name | Type | Description |
|------|------|-------------|
| inputs | Array&lt;Object&gt; | Array of active inputs with their associated volume levels |

### Event Structure

```json
{
  "op": 5,
  "d": {
    "eventType": "InputVolumeMeters",
    "eventIntent": 65536,
    "eventData": {
      "inputs": [
        {
          "inputName": "Mic/Aux",
          "inputLevelsMul": [
            [0.5, 0.6, 0.4],  // Channel 0: [average, current, potential]
            [0.3, 0.4, 0.2]   // Channel 1: [average, current, potential]
          ]
        },
        {
          "inputName": "Desktop Audio",
          "inputLevelsMul": [
            [0.8, 0.9, 0.7]
          ]
        }
      ]
    }
  }
}
```

### Input Level Structure

Each input in the `inputs` array contains:
- `inputName` (string): Name of the input
- `inputLevelsMul` (array of arrays): Volume levels for each channel
  - Each channel is an array of 3 numbers: `[average, current, potential]`
  - Values are multipliers (0.0 to 1.0+)

### Performance Considerations

⚠️ **Warning:** This event fires every 50 milliseconds (20 times per second) for all active inputs. This can generate significant network traffic and CPU usage.

**Best Practices:**
1. Only subscribe to InputVolumeMeters if you actually need real-time audio level monitoring
2. Consider unsubscribing when audio levels are not being displayed
3. Be aware of battery drain on mobile devices
4. Filter or throttle updates on the client side if needed

---

## Identify OpCode (Connection)

### OpCode 1: Identify

Sent from client to obs-websocket during initial connection.

**Data Keys:**

```json
{
  "rpcVersion": 1,
  "authentication": "computed_auth_string",
  "eventSubscriptions": 131071
}
```

**Key Points:**
- `eventSubscriptions` is optional; defaults to `EventSubscription::All` (2047) if not specified
- High-volume events (like InputVolumeMeters) are NOT included in the default and must be explicitly requested

**Example:**

```json
{
  "op": 1,
  "d": {
    "rpcVersion": 1,
    "authentication": "Dj6cLS+jrNA0HpCArRg0Z/Fc+YHdt2FQfAvgD1mip6Y=",
    "eventSubscriptions": 67583
  }
}
```

In this example, `67583 = 2047 + 65536` subscribes to all standard events plus InputVolumeMeters.

---

## Reidentify OpCode (Update Subscriptions)

### OpCode 3: Reidentify

Sent from identified client to obs-websocket to update session parameters.

**Data Keys:**

```json
{
  "eventSubscriptions": 2047
}
```

**Use Case:**
You can use Reidentify to dynamically change your event subscriptions after connecting. For example:
- Subscribe to InputVolumeMeters when entering audio mixer view
- Unsubscribe from InputVolumeMeters when leaving audio mixer view

**Example:**

```json
{
  "op": 3,
  "d": {
    "eventSubscriptions": 67583
  }
}
```

---

## Event Structure (All Events)

### OpCode 5: Event

**Data Keys:**

```json
{
  "eventType": "string",
  "eventIntent": "number",
  "eventData": {
    // Event-specific data here
  }
}
```

**Key Points:**
- `eventType`: String name of the event (e.g., "InputVolumeMeters", "StreamStateChanged")
- `eventIntent`: The subscription bit that was required to receive this event
- `eventData`: Object containing event-specific data (optional, some events have no data)

**Important:** All event-specific data is nested inside the `eventData` object. Your event parsers should access fields from `eventData`, not from the root.

---

## Common Issues and Troubleshooting

### Issue: Events Not Updating After Initial Connection

**Symptoms:**
- Events are received once when connecting
- Events stop updating afterward
- Specifically affects high-volume events like InputVolumeMeters

**Possible Causes:**

1. **Not subscribed to high-volume events**
   - InputVolumeMeters requires explicit subscription with bit 16 (65536)
   - Check that your `eventSubscriptions` value includes 65536
   - Example: `2047 + 65536 = 67583`

2. **Incorrect event data parsing**
   - Event data is nested in `eventData` field, not at root level
   - Verify your event classes access `json['eventData']['fieldName']`
   - BaseEvent class should extract `eventData` into a `json` property

3. **Event handler not registered**
   - Verify event listener is actually registered for the event type
   - Check that event type enum matches the string from obs-websocket
   - Confirm the event handler code is being executed

4. **Network or connection issues**
   - Check for websocket disconnections and reconnections
   - Verify ping/pong keep-alive is working
   - Check for any error messages in logs

### Debugging Steps

1. **Enable verbose logging** for all incoming websocket messages
2. **Verify subscription bitmask** includes the event you expect
3. **Check raw JSON** of incoming events to see actual structure
4. **Validate event type strings** match between enum and obs-websocket
5. **Test with minimal subscription** (just the events you need)

---

## Quick Reference: Common Subscription Values

| Use Case | Value | Calculation | Events Received |
|----------|-------|-------------|-----------------|
| Minimum (no events) | 0 | `0` | None |
| All standard | 2047 | `(1<<0) through (1<<10)` | General, Config, Scenes, Inputs, Transitions, Filters, Outputs, SceneItems, MediaInputs, Vendors, UI |
| Standard + Volume | 67583 | `2047 + 65536` | All standard + InputVolumeMeters |
| Standard + Volume + Active | 198655 | `2047 + 65536 + 131072` | All standard + InputVolumeMeters + InputActiveStateChanged |
| All including high-volume | 852991 | `2047 + 65536 + 131072 + 262144 + 524288` | Everything |

---

## Additional Resources

For complete protocol documentation, see:
- **Full Protocol:** https://github.com/obsproject/obs-websocket/blob/master/docs/generated/protocol.md
- **Protocol JSON:** https://github.com/obsproject/obs-websocket/blob/master/docs/generated/protocol.json
- **Repository:** https://github.com/obsproject/obs-websocket
- **Releases:** https://github.com/obsproject/obs-websocket/releases

---

**Document Version:** 1.0  
**Protocol Version:** obs-websocket 5.x.x  
**Last Updated:** January 13, 2026
