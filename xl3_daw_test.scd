// xl3_daw_test.scd
// ---------------------------------------------------------------------------------------------------------------------
// Novation Launch Control XL 3, DAW mode, using SuperCollider on Linux.
// A block-by-block test script: it only sends/receives MIDI. It never boots the audio server and never makes a sound.
//
// HOW TO USE
//   - Open this file in the SuperCollider IDE (or scnvim, sc.el...). Everything is printed in the POST window
//     (IDE: View > Docklets > Post Window).
//   - Run ONE BLOCK AT A TIME: put the cursor inside the block (between the "(" and ")" that start in the first column)
//     and press Ctrl+Enter. Do NOT use "Evaluate File": blocks must be run in order, with your hands on the controller.
//   - Always finish with BLOCK 10 (leave DAW mode), or unplug and replug the controller.
//
// WHAT IS VERIFIED
//   Blocks 1-7, 9 and 10 mirror tests that were run on a real unit (Linux, SuperCollider 3.13.0, USB). Block 8 (the buttons'
//   LEDs) follows the manufacturer's guide but was NOT checked on a real unit. See CONTEXT.md for the details.
//
// CONVENTIONS
//   SuperCollider counts MIDI channels from 0: channel 1 = 0, channel 7 = 6, channel 15 = 14, channel 16 = 15.
//   The XL 3 shows up on Linux as an ALSA client (usually named "LCXL3 1") with four ports:
//   "MIDI In" (standalone mode), "DAW In" (DAW mode), "To DIN Out" and "To DIN Out 2". We use "DAW In" for everything.
// ---------------------------------------------------------------------------------------------------------------------


// =====================================================================================================================
// BLOCK 1 - List the MIDI ports
// Expected: sources and destinations that contain "LCXL3" (a "MIDI In" and a "DAW In" in each list).
// The same port has a DIFFERENT index in the two lists. Never reuse an index from one list for the other.
// =====================================================================================================================
(
MIDIClient.init;
"--- SOURCES (MIDI coming into SuperCollider) ---".postln;
MIDIClient.sources.do { |e, i| (i.asString ++ ": " ++ e.device ++ " / " ++ e.name).postln };
"--- DESTINATIONS (MIDI we can send out) ---".postln;
MIDIClient.destinations.do { |e, i| (i.asString ++ ": " ++ e.device ++ " / " ++ e.name).postln };
)


// =====================================================================================================================
// BLOCK 2 - Connect to the DAW port (found by NAME, so it does not depend on the numbers printed above)
// SuperCollider only receives from ports you explicitly connect. On Linux, MIDIOut.newByName is unreliable: we create
// MIDIOut(0) and connect it to the destination INDEX.
// Change ~host if your device name is different (the "LCXL3" part is matched as a substring).
// =====================================================================================================================
(
~host = "LCXL3";

~srcIdx = MIDIClient.sources.detectIndex      { |e| e.device.contains(~host) and: { e.name.contains("DAW") } };
~dstIdx = MIDIClient.destinations.detectIndex { |e| e.device.contains(~host) and: { e.name.contains("DAW") } };

if (~srcIdx.isNil or: { ~dstIdx.isNil }) {
	"DAW port not found: check the cable, run BLOCK 1, and make sure no other program is using the controller.".postln;
} {
	~out = MIDIOut(0);
	~out.connect(~dstIdx);
	~out.latency = 0;                                    // send immediately
	MIDIIn.connect(0, MIDIClient.sources[~srcIdx]);      // from now on SuperCollider hears this port
	~srcUid = MIDIClient.sources[~srcIdx].uid;
	("connected: in " ++ ~srcIdx ++ " (" ++ MIDIClient.sources[~srcIdx].name ++ "), out " ++ ~dstIdx
		++ " (" ++ MIDIClient.destinations[~dstIdx].name ++ ")").postln;
};
)


// =====================================================================================================================
// BLOCK 3 - Raw monitor, standalone mode (OPTIONAL: you do not need standalone mode for DAW work)
// The controller powers up in standalone mode and its controls speak on the OTHER port ("MIDI In"), which we have not
// connected. This block connects it too, so you can compare the two modes. Move a fader, an encoder, a button.
// Standalone (what we saw): channel 1 (index 0), faders CC 5..12, encoders CC 13..36 (absolute, one step = +-1), buttons CC 37.. .
// Run the last line of the block to stop printing.
// =====================================================================================================================
(
var si = MIDIClient.sources.detectIndex { |e| e.device.contains(~host) and: { e.name.contains("MIDI In") } };
if (si.isNil) { "standalone port not found".postln } {
	MIDIIn.connect(1, MIDIClient.sources[si]);
	MIDIFunc.trace(true);
	"tracing: move controls, then run: MIDIFunc.trace(false)".postln;
};
)

MIDIFunc.trace(false);


// =====================================================================================================================
// BLOCK 4 - Enter DAW mode
// Message: note ON, channel 16 (index 15), note 12, velocity 127  (hex 9F 0C 7F).
// Expected: from now on the controls report on the DAW port: faders and encoders on channel 16 (index 15), buttons on
// channel 1 (index 0). The DIN outputs go silent while in DAW mode (per the manual). The screen is blank at rest and shows
// the value of the control you move.
// =====================================================================================================================
(
~out.noteOn(15, 12, 127);
MIDIFunc.trace(true);
"DAW mode ON. Move a fader and an encoder (expect CC 5..12 and 13..36 on chan: 15). Then run: MIDIFunc.trace(false)".postln;
)

MIDIFunc.trace(false);


// =====================================================================================================================
// BLOCK 5 - A readable monitor for DAW mode
// Replaces the raw trace with one line per event, decoded with the DAW-mode map:
//   chan 15 (MIDI 16): faders CC 5..12, absolute encoders CC 13..36, RELATIVE encoders CC 77..100 (block 6)
//   chan 14 (MIDI 15): the "touch" events (value 127 / 0) that arrive around every movement
//   chan  0 (MIDI  1): buttons (CC 37..52 under the faders, plus Page/Track/Record/Play/...)
// =====================================================================================================================
(
~describe = { |chan, num, val|
	var idx;
	case
	{ (chan == 15) and: { (num >= 5) and: { num <= 12 } } }
		{ "FADER %  value %".format(num - 4, val) }
	{ (chan == 15) and: { (num >= 13) and: { num <= 36 } } }
		{ idx = num - 13; "ENCODER (absolute) row % col %  value %".format((idx div: 8) + 1, (idx % 8) + 1, val) }
	{ (chan == 15) and: { (num >= 77) and: { num <= 100 } } }
		{ idx = num - 77; "ENCODER (relative) row % col %  step %".format((idx div: 8) + 1, (idx % 8) + 1, val - 64) }
	{ (chan == 14) and: { (num >= 5) and: { num <= 100 } } }
		{ "touch event, control %: %".format(num, if (val > 0) { "on" } { "off" }) }
	{ chan == 0 }
		{ "BUTTON CC %  %".format(num, if (val > 0) { "pressed" } { "released" }) }
	{ true }
		{ "other: chan % CC % value %".format(chan, num, val) };
};

~monitor.free;
~monitor = MIDIFunc.cc({ |val, num, chan| ~describe.(chan, num, val).postln }, nil, nil, ~srcUid);
"monitor ON. Run ~monitor.free; to stop it.".postln;
)


// =====================================================================================================================
// BLOCK 6 - Relative encoders
// Each ROW of encoders can be switched to relative mode with CC 69 (row 1), 72 (row 2), 73 (row 3) on channel 7 (index 6),
// value 127 = on, 0 = off.
// In relative mode the CC numbers change: row 1 = 77..84, row 2 = 85..92, row 3 = 93..100, channel 16 (index 15),
// and the value is a step around 64: 65 = one step clockwise, 63 = one step anticlockwise (slow turns gave exactly 65 / 63).
// Fast turns should give bigger distances from 64 (the guide implies it; we did not test it).
// Turn encoders of row 1 now: the monitor (block 5) prints "step +1 / -1".
// =====================================================================================================================
(
~out.control(6, 69, 127);      // row 1 relative
~out.control(6, 72, 127);      // row 2 relative
~out.control(6, 73, 127);      // row 3 relative
"rows 1-3 are RELATIVE: turn an encoder".postln;
)

// back to absolute (CC 13..36)
(
~out.control(6, 69, 0);
~out.control(6, 72, 0);
~out.control(6, 73, 0);
)


// =====================================================================================================================
// BLOCK 7 - Position feedback for absolute encoders
// An encoder in ABSOLUTE mode adopts the position the host sends it: send CC 13 = 100 on channel 16 (index 15), then turn
// encoder 1 (row 1, column 1) by one step: the next value is 100 +- 1 (we got 101). This is how you re-align
// encoders to a new set of values (for example when you switch to another piece). Rows must be in absolute mode (run the
// "back to absolute" lines of block 6 first).
// =====================================================================================================================
(
~out.control(15, 13, 100);
"sent CC 13 = 100. Turn encoder 1 one step clockwise: expect 101 (the monitor prints the value).".postln;
)


// =====================================================================================================================
// BLOCK 8 - LEDs
// LEDs are coloured by sending a control change on channel 1 (index 0): CC number = the control's own CC number (the same
// numbers the control sends), value = a colour index 0..127 (0 = off). The colour chart is in the manufacturer's guide.
//   Encoders (CC 13..36): VERIFIED on a real unit: indices 5, 21, 45 gave three different colours; 0 turned them off.
//   The 16 buttons under the faders (CC 37..44 upper row, 45..52 lower row): per the guide, NOT verified here.
// =====================================================================================================================
(
[13, 14, 15].do { |cc, k| ~out.control(0, cc, [5, 21, 45][k]) };
"encoders 1, 2, 3 of row 1 should show three different colours".postln;
)

// buttons under the faders (UNVERIFIED): upper row 37..44. Colour 21 is green and 9 is orange on the guide's chart.
(
(37..44).do { |cc| ~out.control(0, cc, 21) };
"upper button row: should turn green (if it does not, please report it)".postln;
)

// all LEDs off
(
(13..36).do { |cc| ~out.control(0, cc, 0) };
(37..52).do { |cc| ~out.control(0, cc, 0) };
)


// =====================================================================================================================
// BLOCK 9 - The screen
// Display messages are SysEx: F0 00 20 29 02 15 <command> ... F7.
//   command 04: configure a display ("target", "config")    command 06: set a text field ("target", "field", ASCII text)
//   target 0x35 = the stationary (permanent) display;       config 01 = two text lines (name, value); config 7F = show it.
// VERIFIED: the two lines below appear on the screen.
// =====================================================================================================================
(
var head = [0xF0, 0x00, 0x20, 0x29, 0x02, 0x15];
~out.sysex(Int8Array.newFrom(head ++ [0x04, 0x35, 0x01, 0xF7]));                                       // two lines: name / value
~out.sysex(Int8Array.newFrom(head ++ [0x06, 0x35, 0x00] ++ "XL 3".ascii ++ [0xF7]));                   // line 1
~out.sysex(Int8Array.newFrom(head ++ [0x06, 0x35, 0x01] ++ "SuperCollider".ascii ++ [0xF7]));          // line 2
~out.sysex(Int8Array.newFrom(head ++ [0x04, 0x35, 0x7F, 0xF7]));                                       // show it
"screen: look for the text".postln;
)


// =====================================================================================================================
// BLOCK 10 - Always run this at the end: stop the monitor, turn the LEDs off, leave DAW mode
// Message: note ON, channel 16, note 12, velocity 0  (hex 9F 0C 00). Unplugging the cable also returns the controller to
// standalone mode (it powers up in standalone mode).
// =====================================================================================================================
(
MIDIFunc.trace(false);
~monitor.free;
(13..36).do { |cc| ~out.control(0, cc, 0) };
(37..52).do { |cc| ~out.control(0, cc, 0) };
~out.control(6, 69, 0); ~out.control(6, 72, 0); ~out.control(6, 73, 0);
~out.noteOn(15, 12, 0);
"DAW mode OFF".postln;
)


// =====================================================================================================================
// EXTRA (optional) - A fader with "pickup" and an encoder with relative steps, printed instead of sounding
// The faders are not motorised, so when a parameter has a value that the fader's position does not match, a fader must not
// move it until it reaches the current value ("pickup"). Relative encoders just add steps to the current value.
// Run BLOCK 4 and BLOCK 6 first (DAW mode on, row 1 relative), then run this block and move fader 1 and encoder 1 of row 1.
// =====================================================================================================================
(
var param = 0.5, level = 0.25, armed = false, last = nil, tol = 0.03;

~demo.free;
~demo = MIDIFunc.cc({ |val, num, chan|
	var pos;
	if (chan == 15) {
		// fader 1 (CC 5): absolute position 0..1 with pickup
		if (num == 5) {
			pos = val / 127;
			if (armed.not) {
				// take over only when the fader is close to the value, or has crossed it since the last message
				armed = ((pos - param).abs <= tol) or: { last.notNil and: { ((last - param) * (pos - param)) <= 0 } };
			};
			last = pos;
			if (armed) { param = pos; ("fader 1 -> parameter " ++ param.round(0.001)).postln } { ("fader 1 at " ++ pos.round(0.01) ++ ": not picked up yet (parameter " ++ param ++ ")").postln };
		};
		// encoder 1, row 1, RELATIVE (CC 77): 65 = +1 step, 63 = -1 step; 64 steps for the full 0..1 range
		if (num == 77) {
			level = (level + ((val - 64) / 64)).clip(0, 1);
			("encoder 1 -> level " ++ level.round(0.001)).postln;
		};
	};
}, nil, nil, ~srcUid);
"demo ON (fader 1 with pickup, encoder 1 relative). Run ~demo.free; to stop.".postln;
)
