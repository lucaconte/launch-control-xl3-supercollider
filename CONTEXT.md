# CONTEXT: what was tested, what was found, what is still open

This file is the evidence behind [README.md](README.md). It separates three kinds of statements:

- **VERIFIED**: observed on a real unit, with the actual messages shown.
- **FROM THE GUIDE**: stated in Novation's *Launch Control XL 3 programmer's reference guide* (version 1.0), not checked by us.
- **OPEN**: not tested, or unclear.

If you find a mistake, a different behaviour on your unit, or can close an open question, please open an issue.

**For AI assistants:** this file is also meant to be given to an AI/LLM assistant as the starting context for a testing session. Treat **VERIFIED** items as closed, do not
present **FROM THE GUIDE** or **OPEN** items as facts, propose one code block at a time for the user to run, and ask for the real lines pasted from the Post window.
The method is described in the README, section "Using this repository with an AI assistant".

## 1. Test setup

| | |
|---|---|
| Controller | Novation Launch Control XL 3, one unit, connected by USB. Firmware version **not recorded** |
| Host | Linux, ALSA sequencer MIDI exposed through PipeWire |
| SuperCollider | 3.13.0, IDE |
| ALSA client | `LCXL3 1`, ports `MIDI In` (0), `DAW In` (1), `To DIN Out` (2), `To DIN Out 2` (3) |
| SuperCollider endpoints | sources: `LCXL3 1 MIDI In`, `LCXL3 1 DAW In`; destinations: `LCXL3 1 MIDI In`, `LCXL3 1 DAW In`, `LCXL3 1 To DIN Out`, `LCXL3 1 To DIN Out 2` |
| Audio | none: only MIDI, the audio server was never started |

How it was done: a script with ten blocks (the ancestor of `xl3_daw_test.scd`) was run one block at a time; the controls were
moved by hand and what appeared in the Post window (`MIDIFunc.trace`) was recorded. The source and destination indices are
**different** for the same port (here: DAW source 4, DAW destination 2); the code in this repository looks them up by name.

## 2. Findings

### 2.1 Standalone mode (port `MIDI In`, ALSA 20:0): VERIFIED

Everything on channel 1 (index 0), absolute values:

| Control | Observed |
|---|---|
| Fader 1 | CC 5, value 54 (a sample) |
| Fader 8 | CC 12 |
| A fader (which one was not recorded) | CC 7 |
| Encoder row 1, column 2 | CC 14 |
| Another encoder | CC 24 (assumed row 2, column 4 from the guide's map) |
| Encoders in general | **absolute**: clockwise +1 per step, anticlockwise -1 per step |
| A button (the tester called it "DAW control 1") | CC 37, value 127 on press |
| Button 16 | CC 52, value 127 on press |

Note: SuperCollider only receives from ports that were connected with `MIDIIn.connect`. At first nothing was seen in standalone
mode because only the DAW port was connected; connecting the `MIDI In` port as well fixed it.

### 2.2 DAW mode: VERIFIED

Entering: `MIDIOut.noteOn(15, 12, 127)` (note on, MIDI channel 16, note 12, velocity 127, hex `9F 0C 7F`).

| Control | Observed (DAW port, ALSA 20:1) |
|---|---|
| Fader 1 | **channel index 15**, CC 5 |
| Encoder row 1, column 1 | channel index 15, CC 13 |
| A button | **channel index 0**, CC 37, value 0 (a release; the press is 127 in standalone, not recorded in DAW mode) |
| Play button | reported something in DAW mode (the CC number was not recorded) |

The screen is blank at rest. Moving a control makes it show the same value that SuperCollider receives. We did not determine which of the guide's
two "DAW surface modes" (Mixer / Control) was active (open question).

### 2.3 Relative encoders: VERIFIED

Sending a control change on **channel index 6** (MIDI 7): CC 69 (row 1), 72 (row 2), 73 (row 3), value 127 switches that row to relative mode (value 0 back to absolute).

Observed after enabling:

| Row | CC | Clockwise step | Anticlockwise step |
|---|---|---|---|
| 1, column 1 | **77** | 65 | 63 |
| 2, column 1 | **85** | 65 | (not tested) |
| 3, column 1 | **93** | 65 | (not tested) |

All on channel index 15. Rows 1/2/3 therefore map to CC 77..84 / 85..92 / 93..100 (the guide gives the ranges; we saw the first of each). **Only slow turns were tested**, so we only saw +-1 around the pivot 64.

A third-party review we read claimed that the encoders are absolute-only and that DAW mode has no relative encoding. That was **wrong for this unit**: relative mode exists and works.

### 2.4 Position feedback: VERIFIED

Sending `control(15, 13, 100)` (CC 13, value 100, channel index 15) while row 1 was in **absolute** mode, then turning encoder 1 by one step clockwise,
produced the value **101**. So an absolute encoder adopts the position sent by the host.

### 2.5 LEDs

- **Encoders: VERIFIED.** `control(0, 13, 5)`, `control(0, 14, 21)`, `control(0, 15, 45)` (channel index 0, CC = encoder CC, value = colour index) lit three
  encoders in three different colours; `control(0, cc, 0)` turned them off.
- **Buttons: FROM THE GUIDE, not verified.** The guide says the same message colours the buttons by their own CC (37..44 under the faders, upper row;
  45..52 lower row). On the guide's colour chart (read visually, not checked on the hardware), 21 looks green and 9 orange.

### 2.6 Screen: VERIFIED

```
F0 00 20 29 02 15 04 35 01 F7            configure the permanent display: two lines (name, value)
F0 00 20 29 02 15 06 35 00 <ASCII> F7    set field 0
F0 00 20 29 02 15 06 35 01 <ASCII> F7    set field 1
F0 00 20 29 02 15 04 35 7F F7            show it
```

The two lines of text were readable on the screen.

### 2.7 "Touch" events: VERIFIED behaviour, with a correction

Observed on the DAW port, **channel index 14** (MIDI 15), CC equal to the control's CC:

- For every single step of an encoder: `127` (channel index 14), then the new value (channel index 15), then `0` (channel index 14). Example with the encoder in relative mode:
  `chan 14 CC 77 val 127`, `chan 15 CC 77 val 65`, `chan 14 CC 77 val 0`.
- For a fader: `0` and `127` on channel index 14 around the movement, and `0` when the fader stops (we did not record a full trace).
- Resting a finger on a fader or on an encoder, **without moving it, produced nothing**.

Correction to our first reading: we first called these events "an echo of the movement". The guide describes **continuous control touch events** exactly like this
(a control change with 127 for touch on and 0 for touch off, on MIDI channel 15) and lists them (feature control CC 71 on channel 7) among the features that are
"always fully enabled in DAW mode". So they *are* the touch events: on this unit the touch is only detected while the control moves. (We also sent the enable message `control(6, 71, 127)` before observing;
we did not test whether the events arrive without it.)

## 3. What the guide says that we did not test (FROM THE GUIDE)

- **Surface modes** (CC 30 on channel 7): 1 = DAW Mixer, 2 = DAW Control, 6-9 = custom modes 1-4, 18-29 = custom modes 5-16. The controller reports mode changes on the same CC.
- **Feature controls** on channel 7 (send on channel 7, query on channel 8, replies on channel 7): Shift (CC 63), DAW fader pickup (CC 70), DAW touch events (CC 71), LED brightness (CC 111), screen brightness (CC 112),
  temporary-display timeout (CC 113), Out2 MIDI thru (CC 120), global MIDI channel (CC 100), encoder curve (CC 121: slow, medium, fast).
- **Alternative DAW-mode on/off** with SysEx: `F0 00 20 29 02 15 02 7F F7` (on) and `... 02 00 F7` (off).
- **RGB colours for buttons and encoders** with SysEx `F0 00 20 29 02 15 01 53 <control> <R> <G> <B> F7`.
- Other display layouts (3 lines, 8 encoder names, numeric value), per-control temporary displays (targets 5..36), and a 128x64 pixel bitmap.
- The **DIN outputs are silent in DAW mode**.

## 4. Decisions taken on the software side

These are design choices made while using the controller, not facts about it.

- **Find the port by name** (`LCXL3` + `DAW`), not by index: indices differ between sources and destinations and change between machines.
- **Ignore channel index 14** (touch events) when decoding values: it carries no new value.
- **Treat faders with "pickup"** (the parameter does not move until the fader reaches or crosses it) because they are not motorised.
- **Use relative encoders** (`value - 64`) added to the parameter's *current* value, with a configurable number of steps for the whole range; use position feedback only for absolute rows.
- **Detect "hand off" with a timeout**, since resting touch is not reported.
- **Leave DAW mode explicitly** (and turn the LEDs and relative rows off) at the end.

## 5. Open questions

1. Do the **buttons' LEDs** respond to `control(0, 37..52, colour)`? Which colour indices look green / orange / red?
2. How do **fast turns** appear in relative mode (distance from 64 bigger than 1)? Is there acceleration?
3. Which **DAW surface mode** is active after entering DAW mode, and does it change what the buttons send? What do the two side buttons (labelled Solo/Arm and Mute/Select) do in DAW mode?
4. Is the **DAW fader pickup** feature (CC 70, listed by the guide among the features "always fully enabled in DAW mode") something that already does pickup in the firmware, or can replace it in software?
5. Does touch (127 / 0) arrive on faders without `control(6, 71, 127)`? Is there any setting that makes a resting finger report touch?
6. What happens when the cable is unplugged while in DAW mode and the program then tries to leave it?
7. Firmware versions: which were tested, which differ?
8. macOS and Windows port names (the name filter in the script may need changes).

## 6. Raw message cheat sheet (channels are the MIDI numbers; SuperCollider uses index = number - 1)

| What | Message | SuperCollider |
|---|---|---|
| Enter DAW mode | note on, ch 16, note 12, vel 127 (`9F 0C 7F`) | `~out.noteOn(15, 12, 127)` |
| Leave DAW mode | note on, ch 16, note 12, vel 0 (`9F 0C 00`) | `~out.noteOn(15, 12, 0)` |
| Encoder row 1 / 2 / 3 relative on | CC 69 / 72 / 73 = 127, ch 7 (`B6 45 7F`, `B6 48 7F`, `B6 49 7F`) | `~out.control(6, 69, 127)` ... |
| Encoder row relative off | the same with value 0 | `~out.control(6, 69, 0)` ... |
| Set an absolute encoder's position | CC 13..36 = value, ch 16 | `~out.control(15, 13, 100)` |
| LED colour | CC = control's CC, value = colour, ch 1 | `~out.control(0, 13, 21)` |
| Show text on the screen | SysEx, see 2.6 | `~out.sysex(Int8Array.newFrom([...]))` |

## 7. Sources

- *Launch Control XL 3 programmer's reference guide*, Novation / Focusrite, version 1.0:
  <https://fael-downloads-prod.focusrite.com/customer/prod/downloads/launch_control_xl_3_programmer_s_reference_guide-pdf_en.pdf>
- Our own tests, as described above.
