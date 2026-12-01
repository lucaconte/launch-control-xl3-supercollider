# Novation Launch Control XL 3 in DAW mode, using SuperCollider on Linux

A step-by-step guide to using the **Novation Launch Control XL 3** as a two-way controller (relative encoders,
fader pickup, LEDs, screen) with **SuperCollider on Linux**, plus a block-by-block test script.

> Unofficial. Not affiliated with Novation, Focusrite or the SuperCollider project. Novation and Launch Control are
> trademarks of their owners. Everything here comes from the manufacturer's public programmer's guide **and** from tests
> on one real unit; the two are kept apart (see [CONTEXT.md](CONTEXT.md) for the evidence and for what is *not* verified).

## What you will have at the end

- The controller connected to SuperCollider in **DAW mode**, found by name (no hard-coded port numbers).
- Faders (8), encoders (24, three rows of eight) and buttons decoded into readable events.
- **Relative encoders** (one step = +1 / -1), instead of absolute values.
- **Position feedback**: you can set an absolute encoder to a value from the computer.
- **LEDs** under your control, and the **screen** showing your own text.
- A clean exit from DAW mode.

No audio is involved: SuperCollider's audio server is never started.

## Requirements

- Linux with ALSA MIDI (the sequencer interface; PipeWire exposes it too). A working example environment is listed in
  [CONTEXT.md](CONTEXT.md).
- SuperCollider 3.13 (tested), IDE or editor plugin, with the Post window visible.
- A Launch Control XL 3 connected by USB. The DIN MIDI outputs are **not used** (the manual says they are silent in DAW mode).
- Nothing else holding the controller (another DAW, a MIDI monitor, a script).

## The files

| File | What it is |
|---|---|
| `README.md` | this guide |
| `CONTEXT.md` | what was tested and what was found: the evidence, the corrections, the open questions. Also meant to be handed to an AI assistant as context (see "Using this repository with an AI assistant") |
| `xl3_daw_test.scd` | the test script, ten blocks, heavily commented; follow it together with this guide |

Official reference: [Launch Control XL 3 programmer's reference guide (PDF)](https://fael-downloads-prod.focusrite.com/customer/prod/downloads/launch_control_xl_3_programmer_s_reference_guide-pdf_en.pdf)
([web version](https://userguides.novationmusic.com/hc/en-gb/articles/27840466285586-About-the-Launch-Control-XL-3-programmer-s-reference-guide)).
Read its two figures (control numbers and the colour chart) next to this guide.

## Vocabulary you need (read once)

- **Standalone mode**: how the controller powers up. Controls send on the **"MIDI In" port**, channel 1, absolute values.
- **DAW mode**: the host switches the controller into it. Controls send on the **"DAW In" port**: faders and encoders on
  **MIDI channel 16**, buttons on **channel 1**. LEDs, screen and relative encoders only exist in this mode.
- **Port names** on Linux: one ALSA client, usually `LCXL3 1`, with four ports: `MIDI In`, `DAW In`, `To DIN Out`, `To DIN Out 2`.
- **Channel numbers in SuperCollider start from 0**: MIDI channel 1 = `0`, 7 = `6`, 15 = `14`, 16 = `15`.
  This guide writes both when it matters ("MIDI 16 / index 15").
- **Sources and destinations are different lists.** The same port has a different index in `MIDIClient.sources` and in
  `MIDIClient.destinations`. Look controls up by **name**, never reuse an index from one list for the other.

---

## Step 1 - Check that Linux sees the controller

Plug it in, then in a terminal:

```
aconnect -l
```

You should see a client named like `LCXL3 1` with four ports:

```
client 20: 'LCXL3 1' [type=kernel,card=1]
    0 'LCXL3 1 MIDI In '
    1 'LCXL3 1 DAW In  '
    2 'LCXL3 1 To DIN Out'
    3 'LCXL3 1 To DIN Out 2'
```

(`amidi -l` shows the same ports with the raw `hw:` names.) If nothing appears, it is a cable, USB or kernel issue, not a
SuperCollider one.

## Step 2 - List the ports in SuperCollider

Run **block 1** of `xl3_daw_test.scd` (`MIDIClient.init` and two lists). Look for `LCXL3` in both the SOURCES and the
DESTINATIONS lists: you should see `LCXL3 1 / LCXL3 1 MIDI In` and `LCXL3 1 / LCXL3 1 DAW In` in each. Note that the numbers differ
between the two lists.

## Step 3 - Connect to the DAW port

SuperCollider only receives from ports you **explicitly connect**. Run **block 2**: it finds the source and the
destination whose device name contains `LCXL3` and whose port name contains `DAW`, creates the output, and connects the input.

```supercollider
~out = MIDIOut(0);
~out.connect(destinationIndex);           // NOT MIDIOut.newByName: it is unreliable on Linux
~out.latency = 0;
MIDIIn.connect(0, MIDIClient.sources[sourceIndex]);
```

If you want to see what the controller does in standalone mode too, run **block 3**, which also connects the `MIDI In` port and
prints everything (`MIDIFunc.trace`). Standalone is *not* needed for the rest.

## Step 4 - Enter DAW mode

Send **note on, channel 16, note 12, velocity 127** (hex `9F 0C 7F`):

```supercollider
~out.noteOn(15, 12, 127);
```

(Block 4.) From now on the controls report on the DAW port. The screen is blank at rest and shows the value of any
control you move.

To leave DAW mode: the same message with velocity `0` (`9F 0C 00`). **Always do it before you stop** (Step 11).

## Step 5 - Read the controls

Run **block 5**: it replaces the raw trace with one decoded line per event. The DAW-mode map is:

| Control | Message | Notes |
|---|---|---|
| Faders 1-8 | CC **5..12**, channel 16 (index 15) | absolute, 0-127, **not motorised** |
| Encoders, row 1 / 2 / 3 | CC **13..20 / 21..28 / 29..36**, channel 16 | absolute, 0-127; one step = +-1 |
| Buttons under the faders | CC **37..44** (upper row), **45..52** (lower row), channel 1 (index 0) | 127 on press, 0 on release |
| Other buttons (Page, Track, Record, Play, Shift, ...) | CC numbers are printed in the guide's figure | channel 1; the play button is confirmed to report in DAW mode |
| "Touch" events | CC = the control's own CC, channel **15** (index 14), values 127 / 0 | see the section on touch events below |

Verified on a real unit: fader 1 (CC 5) and fader 8 (CC 12), encoder 1 (CC 13), buttons CC 37 and 52, and the channel
split (faders/encoders on index 15, buttons on index 0). The rest of each range follows the manufacturer's figure.

## Step 6 - Relative encoders

Each **row** of encoders can be switched to relative mode with a control change **on channel 7 (index 6)**:

| Row | CC | Value |
|---|---|---|
| 1 | 69 | 127 = relative, 0 = absolute |
| 2 | 72 | " |
| 3 | 73 | " |

```supercollider
~out.control(6, 69, 127);   // row 1 relative
```

In relative mode the controls move to new numbers: row 1 = **CC 77..84**, row 2 = **85..92**, row 3 = **93..100**, channel 16 (index 15).
The value is a step around **64**: **65 = one step clockwise, 63 = one step anticlockwise**. Run **block 6** and turn an encoder:
the monitor prints `step +1` or `step -1`.

In your own code you simply add `value - 64` to the current parameter: `param = (param + (val - 64) / steps).clip(0, 1);`

Verified: row 1 (both directions), row 2 and row 3 (clockwise). Fast turns should report larger distances from 64;
that is what the guide implies, but it was not tested.

## Step 7 - Position feedback for absolute encoders

An encoder in **absolute** mode adopts the position that the host sends it. Send the encoder's own CC on channel 16 (index 15):

```supercollider
~out.control(15, 13, 100);   // encoder 1 (row 1, column 1) -> 100
```

Then turn encoder 1 by one step: the first value you receive is `101` (or `99`), not `0` or `64`. This is how a program
re-aligns the hardware with its own state, for example when you load a new set of values. Run **block 7**. (Rows must
be in absolute mode: run the "back to absolute" lines of block 6 first. In relative mode there is nothing to align.)

## Step 8 - Faders: use "pickup"

Faders are **not motorised**. When your software changes a parameter and the physical fader is somewhere else, moving
the fader must not make the parameter jump. The usual solution is **pickup**: the fader takes control only when it reaches
(or crosses) the parameter's current value. The small demo at the end of `xl3_daw_test.scd` prints this behaviour for fader 1 together
with a relative encoder. The logic is five lines:

```supercollider
// pos = val / 127 for a fader; param = the current value of whatever it controls
if (armed.not) { armed = ((pos - param).abs <= 0.03) or: { last.notNil and: { ((last - param) * (pos - param)) <= 0 } } };
last = pos;
if (armed) { param = pos };
```

When you change piece, preset or page, set `armed = false` and `last = nil` again.
(The guide also lists a "DAW Fader Pickup" feature control, CC 70 on channel 7. We did not test it: see CONTEXT.md.)

## Step 9 - LEDs

Send a control change on **channel 1 (index 0)**: the CC number is the control's own number (the same one it sends), the value is a
**colour index 0-127** (0 = off). The colour chart is in the manufacturer's guide.

```supercollider
~out.control(0, 13, 21);   // encoder 1: colour 21
~out.control(0, 13, 0);    // off
```

- **Encoders** (CC 13..36): verified. Indices 5, 21 and 45 gave three different colours; 0 turned them off.
- **The 16 buttons under the faders** (CC 37..44 and 45..52): the guide says the same message works. **Not verified here**: block 8 has a test
  line, please report what you see.

## Step 10 - The screen

The screen is driven with SysEx (`F0 00 20 29 02 15 ... F7`). To show two lines of your own text:

1. Configure the permanent display (target `0x35`) as "two lines, name and value" (config `0x01`): `04 35 01`.
2. Set text field 0 and field 1: `06 35 00 <text>` and `06 35 01 <text>`.
3. Show it: `04 35 7F`.

Block 9 does exactly this (`"XL 3"` / `"SuperCollider"`), and the text appears. The guide also describes other layouts, per-control temporary
displays and a 128x64 bitmap; those were not tried.

## Step 11 - Leave DAW mode

```supercollider
~out.noteOn(15, 12, 0);
```

Block 10 also turns off the LEDs, returns the rows to absolute mode and frees the monitor. If you forget, unplugging the cable
returns the controller to standalone (it powers up in standalone mode).

---

## About "touch" events

The guide describes **continuous control touch events**: a control change with value 127 (touch on) and 0 (touch off) on MIDI
channel 15 (index 14), with the same CC number as the control. They are listed as always enabled in DAW mode. On the tested
unit:

- they do arrive, but only **around movement**: for an encoder, every single step produced `127`, then the value on channel 16, then `0`;
- a finger **resting without moving** on a fader or an encoder did **not** produce anything.

So they are not a reliable "hand on the control" signal here. A reasonable substitute is a timeout: if no step has arrived
for a second or so, the hand is off the control.

## Troubleshooting

| Symptom | Likely cause |
|---|---|
| `aconnect -l` shows no `LCXL3` | cable / USB / another system issue |
| Block 2 says the DAW port was not found | the port or device name is different: read block 1 and set `~host` |
| Nothing in the Post window when you move controls | you did not connect the right port (`MIDIIn.connect`), or the Post window is hidden |
| Events appear but on the "wrong" channel | you are looking at standalone events (channel 1, port `MIDI In`), or you forgot to enter DAW mode |
| LEDs / screen / relative rows do nothing | you are not in DAW mode (run block 4), or you sent to the wrong output (destination index, not source index) |
| After a crash, or after skipping Step 11, nothing arrives on the `MIDI In` port any more | the controller may still be in DAW mode (not tested): its controls then report on the DAW port. Send the DAW-off message (Step 11) or replug it |
| Another program grabs the controller | close it, then run block 2 again |

## What this guide does not cover

The two "DAW surface modes" (DAW Mixer / DAW Control), screen brightness and LED brightness, the encoder curve, the two
side buttons, custom modes, bitmaps, the DIN outputs, macOS and Windows. See "Open questions" in [CONTEXT.md](CONTEXT.md).

## Using this repository with an AI assistant

`CONTEXT.md` is written so that it can also be given to an AI/LLM assistant as the starting context for a testing session. This is how the
tests behind this repository were run, and it worked well enough to describe, but it is a working method, not a guarantee.

**Why give it the context.** It says what is already verified on hardware, what only comes from the manufacturer's guide, and what is still open.
The assistant then does not re-ask closed questions and does not present an open point as a fact.

**The method**

1. Give the assistant `CONTEXT.md` (and, if you like, this README and `xl3_daw_test.scd`) and say what you want to test.
2. The assistant proposes **one block of code at a time**. **You** run it in SuperCollider with the controller in your hands: the assistant has no access to the controller.
3. You paste back **the real lines from the Post window**, not a summary. The assistant reads them and says what they mean.
4. The assistant must not claim to have seen or heard anything it did not receive from you, and must say so when it is inferring.
5. At the end, ask the assistant to update `CONTEXT.md`: move items between VERIFIED / FROM THE GUIDE / OPEN, and add the traces you pasted.

**Cautions.** An assistant can misread a trace or remember a message number wrongly: check numbers against the manufacturer's guide before you rely on them, and
always finish a session with the DAW-off message (Step 11).

## Contributing

If you try this on another unit, firmware, or distribution, please report what works and what does not (especially the
buttons' LEDs, fast relative turns and the DAW surface modes). Include your SuperCollider version, the firmware version of the
controller if you know it, and the output of `aconnect -l`.

## License

[MIT](LICENSE): the guide, the context file and the script. The Novation guide that this repository refers to is not included and is not covered by this license.
