# BMAP notes

What Ultrabar knows about BMAP, the protocol Bose headphones speak to Bose's
app. It is unofficial, pieced together from other open-source projects (see
the README's credits) and checked on a QuietComfort Ultra Headphones, product
`0x4066`, firmware 1.6.7. Anything marked *checked* was tried on that pair.

## Transport

BMAP runs over Bluetooth Classic RFCOMM, on **channel 2** for the
QuietComfort Ultra models. On macOS the channel opens reliably in this order:
read the device's SDP records, open the baseband link (even when it's already
up, to get a handle on it), wait a moment, then open the RFCOMM channel
synchronously from a run loop block. See `Sources/HeadphoneKit/RFCOMMTransport.swift`.

Ultrabar only opens the channel to headphones that CoreAudio lists as an audio
output of this Mac, so it never pulls them away from another device.

## Packets

```
[block] [function] [flags] [length] [payload …length bytes]
```

The low four bits of `flags` are the operator:

| Operator | Value | Meaning |
|---|---|---|
| Set | 0 | Change a value |
| Get | 1 | Ask for a value |
| SetGet | 2 | Change a value and get it back |
| Status | 3 | A value, answering Get or SetGet, or reported unasked |
| Error | 4 | A refusal; the first payload byte is the error code |
| Start | 5 | Start an operation |
| Result | 6 | An operation's result |
| Processing | 7 | An operation is under way |

## Functions

| Address | Name | Notes |
|---|---|---|
| 0.1 | BMAP version | |
| 0.3 | Product ID | `0x4066` QC Ultra Headphones, `0x4082` 2nd gen, `0x4072` QC Ultra Earbuds, `0x4062` 2nd gen |
| 0.5 | Firmware version | Text |
| 1.2 | Product name | Up to 30 bytes of UTF-8 |
| 1.3 | Voice prompts | On/off and language |
| 1.5 | Noise cancelling | |
| 1.7 | Equalizer | Bass, mid, treble, −10 to 10 |
| 1.9 | Shortcut button | Action, and a bitmap of the actions allowed |
| 1.10 | Multipoint | |
| 1.11 | Sidetone | Off, low, medium, high |
| 1.24 | Auto play/pause | Pause when taken off |
| 1.27 | Auto answer | |
| 2.2 | Battery | Percent |
| 4.1 / 4.2 | Connect / disconnect a paired device | |
| 4.4 | Paired devices | |
| 4.5 | Device info | Name and state of one paired device |
| 5.1 | Audio source | |
| 9.2 | Notifications | See below |
| 31.3 | Current mode | Index of the mode in use |
| 31.6 | Mode config | One mode slot; see below |
| 31.8 | Favorite modes | Which modes the button cycles through |
| 31.9 | Mode reset | Start with `[index]` deletes a mode (*checked*) |

## Modes

The headphones have ten mode slots. Slots 0–2 hold Bose's own modes (Quiet,
Aware, Immersion), which can't be changed. The rest hold the wearer's modes or
are empty.

### Mode config, 31.6

A Status answer is 47 bytes on the first generation and 48 on the second:

| Bytes | Meaning |
|---|---|
| 0 | Index |
| 1–2 | Voice prompt ID. Bose's app names a mode by this, not by its name text |
| 3 | Editable |
| 4 | Configured (holds a mode) |
| 5 | Favorite |
| 6–37 | Name, 32 bytes, zero-padded |
| 38–41 | Mode type |
| 42 | Noise cancelling level, 0 = most cancelling, 10 = least |
| 43 | Automatic level |
| 44 | Immersive Audio: 0 off, 1 still, 2 motion |
| 45 | Unknown |
| 46 | Wind Block |
| 47 | Noise cancelling switch (2nd generation only) |

A SetGet changes a mode, or makes one in an empty slot (*checked*). Its
payload is 39 bytes on the first generation, 40 on the second:

```
index, prompt (2), name (32), level, automatic level, immersive, wind block [, switch]
```

Turning Wind Block on makes the headphones raise noise cancelling to the most.

To have a mode show up with the right name in Bose's app, give it one of the
prompt IDs from Bose's list (`ModeName` in `Sources/BMAP/AudioModes.swift`);
a mode made with prompt `00 00` doesn't appear there.

### Favorite modes, 31.8

`[capacity, bitmap (2 bytes, big-endian)]`, one bit per slot. A SetGet with the
same layout changes it (*checked*).

## Notifications, 9.2

A SetGet of `[01 80 05 02 37]` asks the headphones to report changes on their
own. They then report the battery and some audio changes, but *not* changes
made in Bose's app to modes, the equalizer or settings, nor whether they're
being worn. Ultrabar therefore reads those values again while its panel is
open.
