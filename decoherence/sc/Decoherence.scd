// ============================================================
// DECOHERENCE (退相干) — Main Boot File
// Audiovisual performance system
// SuperCollider sound engine + OSC control
// ============================================================

(
// -- Server Configuration --
s = Server.default;
s.options.sampleRate = 48000;
s.options.blockSize = 512;
s.options.numOutputBusChannels = 8;
s.options.numInputBusChannels = 0;
s.options.memSize = 8192 * 8;
s.options.numWireBufs = 128;

// -- Global State Variables --
~H = 1.0;
~phase = \prelude;
~partialCount = 0;
~autoMode = true;
~isPlaying = false;
~isPaused = false;
~currentTime = 0.0;

// -- Synth References --
~additiveSynth = nil;
~noiseSynth = nil;
~chaoticFMSynth = nil;
~chaoticFMSynth2 = nil;
~chaoticFMSynthA = nil;
~chaoticFMSynthB = nil;
~chaoticFMSynthC = nil;
~granularSynth = nil;
~collapseSynth = nil;
~foaMasterSynth = nil;
~resonatorFMSynth = nil;

// -- Duration with randomized offset --
~totalDuration = 1170 + rrand(17, 19) + rrand(0.0, 1.0);
("Duration: " ++ (~totalDuration / 60).round(0.1).asString ++ " minutes ("
	++ ~totalDuration.round(0.1).asString ++ "s)").postln;

// -- OSC Target (openFrameworks) --
~oscTarget = NetAddr("127.0.0.1", 57121);

// -- ATK B-format Bus (4 channels: W, X, Y, Z) --
~atkBus = Bus.audio(s, 4);

// -- Current Decoder Mode --
~decoderMode = \stereoUHJ; // \stereoUHJ, \oct, \klangdom48

// -- Granular Buffer (procedurally generated) --
~grainBuffer = nil;

// -- Pending Events for Manual Mode --
~pendingEvents = Dictionary.new;

// -- Timeline Routines --
~timelineRoutines = List.new;
~controlRoutines = List.new;
~heartbeatRoutine = nil;

// -- Master Clock --
~masterClock = TempoClock(1); // 1 BPS = 1 beat per second

// -- Boot Server and Load Components --
s.waitForBoot({
	"[DECOHERENCE] Server booted.".postln;

	// Generate granular buffer procedurally
	~grainBuffer = Buffer.alloc(s, s.sampleRate * 4, 1, { |buf|
		// Fill with sum of 7 sines at inharmonic ratios * slow amplitude noise
		buf.sine1([
			1.0,    // fundamental
			1.618,  // golden ratio
			2.236,  // sqrt(5)
			3.141,  // pi
			4.669,  // Feigenbaum constant
			5.831,  // random irrational
			7.389   // e^2
		].collect({ |ratio, i|
			// Amplitude decreases with partial number, with noise modulation
			(0.3 / (i + 1))
		}), false);
	});

	s.sync;

	// Load ATK setup
	(PathName(thisProcess.nowExecutingPath).pathOnly ++ "synths/ATKSetup.scd").load;
	s.sync;
	"[DECOHERENCE] ATK setup loaded.".postln;

	// Load SynthDefs
	(PathName(thisProcess.nowExecutingPath).pathOnly ++ "synths/SynthDefs.scd").load;
	s.sync;
	"[DECOHERENCE] SynthDefs loaded.".postln;

	// Load Timeline
	(PathName(thisProcess.nowExecutingPath).pathOnly ++ "performance/Timeline.scd").load;
	s.sync;
	"[DECOHERENCE] Timeline loaded.".postln;

	// Load Automation
	(PathName(thisProcess.nowExecutingPath).pathOnly ++ "performance/Automation.scd").load;
	s.sync;
	"[DECOHERENCE] Automation loaded.".postln;

	// Load and open GUI (must be last)
	(PathName(thisProcess.nowExecutingPath).pathOnly ++ "performance/GUI.scd").load;
	"[DECOHERENCE] GUI loaded. System ready.".postln;

	// -- OSC Heartbeat (10Hz) --
	~heartbeatRoutine = Routine({
		loop {
			if(~isPlaying) {
				~oscTarget.sendMsg('/h', ~H);
				~oscTarget.sendMsg('/collapse',
					if(~phase == \collapse) { ~collapseAmount ? 0.0 } { 0.0 });
				~oscTarget.sendMsg('/gaussian_radius', ~gaussianRadius ? 0.0);
			};
			0.1.wait;
		}
	}).play(AppClock);
});
)
