// ============================================================
// DECOHERENCE — Performance GUI
// Single window: 780x480, always on top
// Transport, progress, state display, manual overrides, OSC monitor
// ============================================================

(
var win, transport, progressBar, timeLabel, totalLabel;
var hLabel, phaseLabel, partialsLabel, couplingLabel;
var manualRow, hOverrideSlider, noiseInjectBtn, atkWidthSlider, masterAmpSlider;
var oscMonitor, statusLive, statusDuration, statusCountdown;
var modeToggle, decoderMenu;
var guiUpdateRoutine;

// -- Formatting helpers --
~formatTime = { |secs|
	var mins = (secs / 60).floor.asInteger;
	var s = secs % 60;
	mins.asString.padLeft(2, "0") ++ ":" ++ s.round(0.1).asString.padLeft(4, "0");
};

~formatTimeShort = { |secs|
	var mins = (secs / 60).floor.asInteger;
	var s = (secs % 60).floor.asInteger;
	mins.asString.padLeft(2, "0") ++ ":" ++ s.asString.padLeft(2, "0");
};

// -- Create Window --
win = Window("DECOHERENCE — Performance Control", Rect(100, 100, 780, 480))
	.alwaysOnTop_(true)
	.userCanClose_(true)
	.background_(Color.grey(0.12));

win.view.decorator = FlowLayout(win.view.bounds, 10@10, 5@5);

// ============================
// ROW 1 — Transport Controls
// ============================
StaticText(win, 780@18)
	.string_("TRANSPORT")
	.font_(Font("Helvetica", 10))
	.stringColor_(Color.grey(0.5));

// Play button
Button(win, 90@36)
	.states_([["▶ PLAY", Color.white, Color(0.1, 0.5, 0.2)]])
	.font_(Font("Helvetica", 12, true))
	.action_({
		if(~isPlaying.not) {
			~startTimeline.value;
			"[GUI] Play pressed.".postln;
		} {
			if(~isPaused) {
				~resumeTimeline.value;
				"[GUI] Resume from pause.".postln;
			};
		};
	});

// Pause button
Button(win, 90@36)
	.states_([["⏸ PAUSE", Color.white, Color(0.5, 0.4, 0.1)]])
	.font_(Font("Helvetica", 12, true))
	.action_({
		if(~isPlaying && ~isPaused.not) {
			~pauseTimeline.value;
			"[GUI] Paused.".postln;
		};
	});

// Stop button
Button(win, 90@36)
	.states_([["■ STOP", Color.white, Color(0.6, 0.15, 0.15)]])
	.font_(Font("Helvetica", 12, true))
	.action_({
		~stopTimeline.value;
		"[GUI] Stopped. All synths freed.".postln;
	});

// Reset button
Button(win, 90@36)
	.states_([["⟳ RESET", Color.white, Color(0.3, 0.3, 0.5)]])
	.font_(Font("Helvetica", 12, true))
	.action_({
		~resetTimeline.value;
		"[GUI] Reset to 0.".postln;
	});

// Mode toggle
modeToggle = Button(win, 100@36)
	.states_([
		["AUTO", Color.white, Color(0.2, 0.4, 0.6)],
		["MANUAL", Color.white, Color(0.6, 0.3, 0.2)]
	])
	.font_(Font("Helvetica", 12, true))
	.value_(if(~autoMode) { 0 } { 1 })
	.action_({ |btn|
		~autoMode = (btn.value == 0);
		("Mode: " ++ if(~autoMode) { "AUTO" } { "MANUAL" }).postln;
		// Toggle manual row visibility
		manualRow.visible = ~autoMode.not;
	});

// Decoder selector
decoderMenu = PopUpMenu(win, 140@36)
	.items_(["Stereo UHJ", "8ch", "48ch"])
	.font_(Font("Helvetica", 11))
	.background_(Color.grey(0.2))
	.stringColor_(Color.white)
	.value_(0)
	.action_({ |menu|
		var modes = [\stereoUHJ, \oct, \klangdom48];
		~switchDecoder.(modes[menu.value]);
	});

// ============================
// ROW 2 — Progress Bar
// ============================
StaticText(win, 780@6).string_(""); // spacer

timeLabel = StaticText(win, 60@20)
	.string_("00:00.0")
	.font_(Font("Menlo", 12))
	.stringColor_(Color(0.7, 0.8, 1.0));

progressBar = Slider(win, 640@24)
	.background_(Color.grey(0.18))
	.knobColor_(Color(0.3, 0.6, 0.9))
	.value_(0)
	.action_({ |slider|
		// Seek: compute target time and reconstruct state
		var targetTime = slider.value * ~totalDuration;
		("[GUI] Seek to " ++ ~formatTime.(targetTime)).postln;
		~seekToTime.(targetTime);
	});

totalLabel = StaticText(win, 60@20)
	.string_(~formatTimeShort.(~totalDuration))
	.font_(Font("Menlo", 12))
	.stringColor_(Color.grey(0.6))
	.align_(\right);

// ============================
// ROW 3 — Entropy State Display
// ============================
StaticText(win, 780@6).string_(""); // spacer

hLabel = StaticText(win, 120@22)
	.string_("H: 1.00")
	.font_(Font("Menlo", 14, true))
	.stringColor_(Color(0.4, 0.7, 1.0));

phaseLabel = StaticText(win, 180@22)
	.string_("Phase: PRELUDE")
	.font_(Font("Menlo", 12))
	.stringColor_(Color(0.8, 0.8, 0.6));

partialsLabel = StaticText(win, 160@22)
	.string_("Partials: 0")
	.font_(Font("Menlo", 12))
	.stringColor_(Color(0.6, 0.8, 0.6));

couplingLabel = StaticText(win, 200@22)
	.string_("Coupling: —")
	.font_(Font("Menlo", 12))
	.stringColor_(Color(0.8, 0.5, 0.4));

// ============================
// ROW 4 — Manual Override (hidden in AUTO mode)
// ============================
StaticText(win, 780@6).string_(""); // spacer

manualRow = CompositeView(win, 760@70)
	.background_(Color.grey(0.15))
	.visible_(~autoMode.not);

// H override slider
StaticText(manualRow, Rect(10, 5, 80, 16))
	.string_("H override")
	.font_(Font("Helvetica", 10))
	.stringColor_(Color.grey(0.6));
hOverrideSlider = Slider(manualRow, Rect(10, 22, 160, 20))
	.value_(1.0)
	.action_({ |sl|
		~H = sl.value;
		~oscTarget.sendMsg('/h', ~H);
	});

// Noise inject button
noiseInjectBtn = Button(manualRow, Rect(190, 15, 100, 30))
	.states_([["Noise inject", Color.white, Color(0.5, 0.3, 0.2)]])
	.font_(Font("Helvetica", 11))
	.action_({
		~triggerNoiseInjection.value;
	});

// ATK width slider
StaticText(manualRow, Rect(310, 5, 80, 16))
	.string_("ATK width")
	.font_(Font("Helvetica", 10))
	.stringColor_(Color.grey(0.6));
atkWidthSlider = Slider(manualRow, Rect(310, 22, 160, 20))
	.value_(0.5)
	.action_({ |sl|
		// Adjust ATK spatial width
		~atkWidth = sl.value;
	});

// Master amp slider
StaticText(manualRow, Rect(490, 5, 80, 16))
	.string_("Master amp")
	.font_(Font("Helvetica", 10))
	.stringColor_(Color.grey(0.6));
masterAmpSlider = Slider(manualRow, Rect(490, 22, 160, 20))
	.value_(0.8)
	.action_({ |sl|
		if(~foaMasterSynth.notNil) {
			~foaMasterSynth.set(\amp, sl.value);
		};
	});

// ============================
// ROW 5 — OSC Monitor
// ============================
StaticText(win, 780@6).string_(""); // spacer
StaticText(win, 780@14)
	.string_("OSC MONITOR")
	.font_(Font("Helvetica", 10))
	.stringColor_(Color.grey(0.5));

oscMonitor = TextField(win, 760@22)
	.font_(Font("Menlo", 10))
	.background_(Color.grey(0.08))
	.stringColor_(Color(0.3, 0.7, 0.4))
	.enabled_(false)
	.string_("(no messages sent)");

// Global reference for updating from timeline
~updateOSCMonitor = { |msg|
	{ oscMonitor.string = msg; }.defer;
};

// ============================
// ROW 6 — Status Bar
// ============================
StaticText(win, 780@6).string_(""); // spacer

statusLive = StaticText(win, 100@22)
	.string_("○  STOPPED")
	.font_(Font("Helvetica", 12, true))
	.stringColor_(Color(0.6, 0.3, 0.3));

statusDuration = StaticText(win, 240@22)
	.string_("Duration: " ++ ~formatTimeShort.(~totalDuration))
	.font_(Font("Menlo", 11))
	.stringColor_(Color.grey(0.5));

statusCountdown = StaticText(win, 300@22)
	.string_("")
	.font_(Font("Menlo", 11))
	.stringColor_(Color(0.5, 0.6, 0.8));

// ============================
// GUI Update Routine (AppClock)
// ============================
guiUpdateRoutine = Routine({
	loop {
		{
			if(~isPlaying) {
				// Update progress bar
				var progress = ~currentTime / ~totalDuration;
				progressBar.value = progress.clip(0, 1);
				timeLabel.string = ~formatTime.(~currentTime);

				// State display
				hLabel.string = "H: " ++ ~H.round(0.01).asString;
				phaseLabel.string = "Phase: " ++ ~phase.asString.toUpper;
				partialsLabel.string = "Partials: " ++ ~partialCount.asString;

				// Coupling display
				couplingLabel.string = if(~phase.asString.contains("coupling")) {
					var num = ~phase.asString.last.asString;
					"Coupling: EVENT [" ++ num ++ "/3]";
				} {
					"Coupling: —";
				};

				// Status
				statusLive.string = "●  LIVE";
				statusLive.stringColor = Color(0.2, 0.8, 0.3);

				// Countdown for next event in AUTO mode
				if(~autoMode && ~nextEventTime.notNil) {
					var remaining = ~nextEventTime - ~currentTime;
					if(remaining > 0) {
						statusCountdown.string =
							"Next event: " ++ remaining.round(0.1).asString ++ "s";
					} {
						statusCountdown.string = "";
					};
				};
			} {
				statusLive.string = "○  STOPPED";
				statusLive.stringColor = Color(0.6, 0.3, 0.3);
				statusCountdown.string = "";
			};
		}.defer;
		0.1.wait; // Update every 100ms
	}
}).play(AppClock);

// -- Cleanup on window close --
win.onClose = {
	guiUpdateRoutine.stop;
	"[GUI] Window closed.".postln;
};

// -- Store GUI references globally --
~guiWindow = win;
~guiProgressBar = progressBar;
~guiStatusCountdown = statusCountdown;
~guiOscMonitor = oscMonitor;

win.front;

"[GUI] Performance Control window opened.".postln;
)
