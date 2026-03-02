// ============================================================
// DECOHERENCE — Complete Performance Timeline
// All events scheduled on ~masterClock (1 BPS)
// Times in seconds, all irregular by design
// ============================================================

(
// -- OSC send helper with monitor update --
~sendOSC = { |addr, vals|
	var msg = addr.asString;
	vals.do({ |v| msg = msg ++ " " ++ v.asString });
	~oscTarget.sendMsg(*([addr] ++ vals));
	~updateOSCMonitor.(msg);
};

// -- Noise injection helper (manual mode) --
~triggerNoiseInjection = {
	if(~noiseSynth.notNil) {
		~noiseSynth.set(\amp, 0.38, \pinkBrown, 0.5, \sweepTime, 2.0);
		// Decay back after 2s
		SystemClock.sched(2.0, {
			if(~noiseSynth.notNil) { ~noiseSynth.set(\amp, 0.04) };
			nil;
		});
	};
};

// -- Next event time tracker --
~nextEventTime = nil;

// -- Collapse state --
~collapseAmount = 0.0;
~gaussianRadius = 0.0;

// -- Base frequency for additive partials --
~baseFreq = 41.2;

// -- Timeline events dictionary: time -> function --
~timelineEvents = Dictionary.new;

// -- Helper to schedule a ramp via periodic set messages --
~scheduleRamp = { |synth, param, startVal, endVal, duration, interval = 0.1|
	var steps = (duration / interval).ceil.asInteger;
	var routine = Routine({
		steps.do({ |i|
			var frac = (i + 1) / steps;
			var val = startVal + ((endVal - startVal) * frac);
			if(synth.notNil) { synth.set(param, val) };
			interval.wait;
		});
	}).play(~masterClock);
	~controlRoutines.add(routine);
	routine;
};

// -- Helper to schedule OSC ramp --
~scheduleOSCRamp = { |addr, startVal, endVal, duration, interval = 0.1|
	var steps = (duration / interval).ceil.asInteger;
	var routine = Routine({
		steps.do({ |i|
			var frac = (i + 1) / steps;
			var val = startVal + ((endVal - startVal) * frac);
			~sendOSC.(addr, [val]);
			interval.wait;
		});
	}).play(~masterClock);
	~controlRoutines.add(routine);
	routine;
};

// ==================================================
// DEFINE ALL TIMELINE EVENTS
// ==================================================

// T=0.0s — Initialization
~timelineEvents[0.0] = {
	"[T=0.0] Initialization".postln;
	~H = 1.0;
	~phase = \prelude;
	~partialCount = 0;
	~collapseAmount = 0.0;
	~gaussianRadius = 0.0;

	// Spawn master decoder
	~switchDecoder.(~decoderMode);

	// Send initial OSC state
	~sendOSC.('/h', [1.0]);
	~sendOSC.('/phase', ["prelude"]);
	~sendOSC.('/coupling', [0]);
	~sendOSC.('/partial_count', [0]);
	~sendOSC.('/cjk_density', [0.0]);
	~sendOSC.('/feedback', [0.0]);
	~sendOSC.('/scanline', [0.0]);
	~sendOSC.('/collapse', [0.0]);
};

// T=3.0s — First emergence: additive_core with 14 partials
~timelineEvents[3.0] = {
	"[T=3.0] First emergence — 14 partials".postln;
	var ratios = [1.0, 1.618, 2.414, 3.141, 3.927, 4.669, 5.837, 7.0,
		8.123, 9.001, 10.618, 12.07, 13.41, 14.999];
	var freqs = ratios.collect({ |r| ~baseFreq * r });
	var amps = [0.18, 0.14, 0.12, 0.09, 0.08, 0.07, 0.06, 0.05,
		0.04, 0.04, 0.03, 0.03, 0.02, 0.02];
	var azimuths = [-2.7, -2.1, -1.6, -1.1, -0.7, -0.3, 0.2, 0.6,
		0.9, 1.3, 1.8, 2.2, 2.6, 3.0];
	var elevations = [0.1, -0.2, 0.3, 0.0, -0.1, 0.4, -0.3, 0.2,
		0.1, -0.4, 0.0, 0.3, -0.1, 0.2];

	// Pad arrays to 18 (SynthDef expects 18)
	freqs = freqs ++ [0, 0, 0, 0];
	amps = amps ++ [0, 0, 0, 0];
	azimuths = azimuths ++ [0, 0, 0, 0];
	elevations = elevations ++ [0, 0, 0, 0];

	~additiveSynth = Synth(\additive_core, [
		\freqs, freqs,
		\amps, Array.fill(18, { 0 }), // Start silent for ramp
		\azimuths, azimuths,
		\elevations, elevations,
		\gate, 1
	]);

	~partialCount = 14;

	// 8-second amplitude ramp
	~scheduleRamp.(~additiveSynth, \amps, 0, 1, 8.0, 0.2);
	// Actually ramp individual amps via routine
	Routine({
		var steps = 40; // 8s / 0.2s
		steps.do({ |i|
			var frac = (i + 1) / steps;
			var rampedAmps = amps.collect({ |a| a * frac }) ++ [0, 0, 0, 0];
			if(~additiveSynth.notNil) {
				~additiveSynth.set(\amps, rampedAmps);
			};
			0.2.wait;
		});
	}).play(~masterClock);

	~sendOSC.('/partial_count', [14]);
	~sendOSC.('/h', [1.0]);
	~sendOSC.('/cjk_density', [0.15]);
};

// T=8.3s — Granular field enters
~timelineEvents[8.3] = {
	"[T=8.3] Granular field enters".postln;
	~granularSynth = Synth(\granular_field, [
		\density, 1.8,
		\grainDur, 1.4,
		\pitchRatio, 0.93,
		\posSpread, 0.3,
		\amp, 0.04,
		\gate, 1
	]);
	~sendOSC.('/cjk_density', [0.28]);
};

// T=22.1s — First IDM gesture (chaotic FM burst)
~timelineEvents[22.1] = {
	"[T=22.1] First IDM gesture".postln;
	~chaoticFMSynth = Synth(\chaotic_fm, [
		\carFreq1, 87.3, \modRatio1, 3.14, \modIndex1, 4.2,
		\carFreq2, 173.8, \modRatio2, 1.618, \modIndex2, 3.8,
		\lpfCutoff, 4800, \amp, 0.22, \gate, 1
	]);
	// Amplitude surge on additive
	if(~additiveSynth.notNil) {
		var surgeAmps = [0.18, 0.14, 0.12, 0.09, 0.08, 0.07, 0.06, 0.05,
			0.04, 0.04, 0.03, 0.03, 0.02, 0.02].collect(_ * 1.3)
			++ [0, 0, 0, 0];
		~additiveSynth.set(\amps, surgeAmps);
	};
	~sendOSC.('/scanline', [0.31]);
	~sendOSC.('/feedback', [0.08]);
	~sendOSC.('/cjk_density', [0.41]);
};

// T=25.7s — FM burst ends
~timelineEvents[25.7] = {
	"[T=25.7] FM burst ends".postln;
	if(~chaoticFMSynth.notNil) {
		~chaoticFMSynth.set(\gate, 0);
		~chaoticFMSynth = nil;
	};
	// Return additive amps to baseline over 3s
	if(~additiveSynth.notNil) {
		var baseAmps = [0.18, 0.14, 0.12, 0.09, 0.08, 0.07, 0.06, 0.05,
			0.04, 0.04, 0.03, 0.03, 0.02, 0.02] ++ [0, 0, 0, 0];
		Routine({
			15.do({ |i|
				var frac = (i + 1) / 15;
				var surged = baseAmps.collect(_ * 1.3);
				var current = surged.collect({ |s, j| s + ((baseAmps[j] - s) * frac) });
				if(~additiveSynth.notNil) { ~additiveSynth.set(\amps, current) };
				0.2.wait;
			});
		}).play(~masterClock);
	};
	~scheduleOSCRamp.('/scanline', 0.31, 0.0, 2.0);
	~scheduleOSCRamp.('/feedback', 0.08, 0.0, 2.0);
};

// T=47.4s — Second IDM gesture
~timelineEvents[47.4] = {
	"[T=47.4] Second IDM gesture".postln;
	~chaoticFMSynth = Synth(\chaotic_fm, [
		\carFreq1, 61.7, \modRatio1, 2.718, \modIndex1, 5.1,
		\carFreq2, 247.3, \modRatio2, 0.707, \modIndex2, 4.7,
		\lpfCutoff, 6200, \amp, 0.27, \gate, 1
	]);
	// Granular density ramp: 1.8 -> 8.4 over 4s, then back to 2.1
	if(~granularSynth.notNil) {
		~scheduleRamp.(~granularSynth, \density, 1.8, 8.4, 4.0);
		SystemClock.sched(4.0, {
			~scheduleRamp.(~granularSynth, \density, 8.4, 2.1, 2.0);
			nil;
		});
	};
	// ATK azimuth rotation routine
	~controlRoutines.add(Routine({
		loop {
			if(~additiveSynth.notNil) {
				var t = ~currentTime;
				var azimuths = Array.fill(14, { |i|
					var base = [-2.7, -2.1, -1.6, -1.1, -0.7, -0.3, 0.2, 0.6,
						0.9, 1.3, 1.8, 2.2, 2.6, 3.0][i];
					base + (sin(t * 0.03 * 2pi + (i * 0.7)) * 0.4);
				}) ++ [0, 0, 0, 0];
				~additiveSynth.set(\azimuths, azimuths);
			};
			rrand(2.0, 4.0).wait;
		};
	}).play(~masterClock));
	~sendOSC.('/scanline', [0.44]);
	~sendOSC.('/feedback', [0.13]);
	~sendOSC.('/cjk_density', [0.58]);
};

// T=53.1s — Second IDM burst ends
~timelineEvents[53.1] = {
	"[T=53.1] Second burst ends".postln;
	if(~chaoticFMSynth.notNil) {
		~chaoticFMSynth.set(\gate, 0);
		~chaoticFMSynth = nil;
	};
	~scheduleOSCRamp.('/scanline', 0.44, 0.0, 2.0);
	~sendOSC.('/feedback', [0.04]);
};

// T=73.2s — Partial count expands to 16
~timelineEvents[73.2] = {
	"[T=73.2] Expand to 16 partials".postln;
	if(~additiveSynth.notNil) {
		var ratios = [1.0, 1.618, 2.414, 3.141, 3.927, 4.669, 5.837, 7.0,
			8.123, 9.001, 10.618, 12.07, 13.41, 14.999, 15.88, 17.23];
		var freqs = ratios.collect({ |r| ~baseFreq * r }) ++ [0, 0];
		var amps = [0.18, 0.14, 0.12, 0.09, 0.08, 0.07, 0.06, 0.05,
			0.04, 0.04, 0.03, 0.03, 0.02, 0.02, 0.016, 0.013] ++ [0, 0];
		var azimuths = [-2.7, -2.1, -1.6, -1.1, -0.7, -0.3, 0.2, 0.6,
			0.9, 1.3, 1.8, 2.2, 2.6, 3.0, 0.41, -1.88] ++ [0, 0];
		~additiveSynth.set(\freqs, freqs, \amps, amps, \azimuths, azimuths);
	};
	~partialCount = 16;
	if(~granularSynth.notNil) { ~granularSynth.set(\grainDur, 0.8) };
	~sendOSC.('/partial_count', [16]);
	~sendOSC.('/cjk_density', [0.67]);
	~sendOSC.('/cjk_fragment', [0.08]);
};

// T=91.7s — Peak density of phase 1
~timelineEvents[91.7] = {
	"[T=91.7] Peak density phase 1".postln;
	if(~additiveSynth.notNil) {
		var amps = [0.18, 0.14, 0.12, 0.09, 0.08, 0.07, 0.06, 0.05,
			0.04, 0.04, 0.03, 0.03, 0.02, 0.02, 0.016, 0.013]
			.collect(_ * 1.15) ++ [0, 0];
		~additiveSynth.set(\amps, amps);
	};
	if(~granularSynth.notNil) { ~granularSynth.set(\density, 5.7) };
	~noiseSynth = Synth(\noise_coupling, [
		\pinkBrown, 0.3, \amp, 0.018, \sweepTime, 12.0, \gate, 1
	]);
	~H = 0.97;
	~sendOSC.('/h', [0.97]);
	~sendOSC.('/cjk_density', [0.77]);
};

// T=127.4s — Relative stillness
~timelineEvents[127.4] = {
	"[T=127.4] Relative stillness".postln;
	if(~granularSynth.notNil) { ~granularSynth.set(\density, 0.4) };
	if(~noiseSynth.notNil) { ~noiseSynth.set(\amp, 0.006) };
	if(~additiveSynth.notNil) {
		var amps = [0.18, 0.14, 0.12, 0.09, 0.08, 0.07, 0.06, 0.05,
			0.04, 0.04, 0.03, 0.03, 0.02, 0.02, 0.016, 0.013]
			.collect(_ * 0.85) ++ [0, 0];
		~additiveSynth.set(\amps, amps);
	};
	~H = 0.94;
	~sendOSC.('/h', [0.94]);
	~sendOSC.('/cjk_density', [0.71]);
	~sendOSC.('/feedback', [0.0]);
};

// T=133.7s — Granular returns harder
~timelineEvents[133.7] = {
	"[T=133.7] Granular returns harder".postln;
	if(~granularSynth.notNil) {
		~granularSynth.set(\density, 14.3, \pitchRatio, 1.07, \posSpread, 0.6);
	};
	if(~noiseSynth.notNil) { ~noiseSynth.set(\amp, 0.034) };
	~H = 0.91;
	~sendOSC.('/h', [0.91]);
	~sendOSC.('/cjk_density', [0.81]);
	~sendOSC.('/feedback', [0.09]);
};

// T=164.1s — Third IDM gesture (most rhythmically complex)
~timelineEvents[164.1] = {
	"[T=164.1] Third IDM gesture".postln;
	~chaoticFMSynth = Synth(\chaotic_fm, [
		\carFreq1, 110.4, \modRatio1, 1.414, \modIndex1, 6.3,
		\carFreq2, 329.6, \modRatio2, 2.236, \modIndex2, 5.8,
		\lpfCutoff, 8000, \amp, 0.31, \gate, 1
	]);
	if(~noiseSynth.notNil) {
		~noiseSynth.set(\pinkBrown, 0.7, \amp, 0.05, \sweepTime, 5.0);
	};
	// Granular density spike
	if(~granularSynth.notNil) {
		~scheduleRamp.(~granularSynth, \density, 14.3, 28.0, 1.2);
		SystemClock.sched(1.2, {
			~scheduleRamp.(~granularSynth, \density, 28.0, 6.0, 2.0);
			nil;
		});
	};
	~sendOSC.('/scanline', [0.61]);
	~sendOSC.('/feedback', [0.19]);
	~sendOSC.('/cjk_density', [0.88]);
	~sendOSC.('/cjk_fragment', [0.18]);
};

// T=170.9s — FM burst tapers
~timelineEvents[170.9] = {
	"[T=170.9] FM tapers".postln;
	if(~chaoticFMSynth.notNil) {
		~chaoticFMSynth.set(\gate, 0);
		~chaoticFMSynth = nil;
	};
	if(~noiseSynth.notNil) { ~noiseSynth.set(\amp, 0.038) };
	~sendOSC.('/scanline', [0.07]);
	~sendOSC.('/feedback', [0.11]);
};

// T=199.3s — Convolution resonance texture
~timelineEvents[199.3] = {
	"[T=199.3] Resonance texture + 18 partials".postln;
	// Resonator FM (low modIndex)
	~resonatorFMSynth = Synth(\chaotic_fm, [
		\carFreq1, 55.0, \modRatio1, 1.0, \modIndex1, 0.8,
		\carFreq2, 440.3, \modRatio2, 0.5, \modIndex2, 0.6,
		\lpfCutoff, 2200, \amp, 0.06, \gate, 1
	]);
	// Expand additive to 18 partials
	if(~additiveSynth.notNil) {
		var ratios = [1.0, 1.618, 2.414, 3.141, 3.927, 4.669, 5.837, 7.0,
			8.123, 9.001, 10.618, 12.07, 13.41, 14.999, 15.88, 17.23,
			19.07, 21.14];
		var freqs = ratios.collect({ |r| ~baseFreq * r });
		var amps = [0.18, 0.14, 0.12, 0.09, 0.08, 0.07, 0.06, 0.05,
			0.04, 0.04, 0.03, 0.03, 0.02, 0.02, 0.016, 0.013,
			0.011, 0.009];
		~additiveSynth.set(\freqs, freqs, \amps, amps);
	};
	~partialCount = 18;
	~H = 0.89;
	~sendOSC.('/partial_count', [18]);
	~sendOSC.('/h', [0.89]);
	~sendOSC.('/cjk_density', [0.91]);
};

// T=251.2s — Non-integer partials emerge
~timelineEvents[251.2] = {
	"[T=251.2] Non-integer partial drift".postln;
	if(~additiveSynth.notNil) {
		var ratios = [1.0, 1.618, 2.414, 3.141, 3.927, 4.669, 5.931, 7.0,
			8.123, 9.001, 10.774, 12.07, 13.41, 14.999, 15.88, 17.23,
			19.07, 21.14];
		var freqs = ratios.collect({ |r| ~baseFreq * r });
		~additiveSynth.set(\freqs, freqs);
	};
	~H = 0.84;
	~sendOSC.('/h', [0.84]);
	~sendOSC.('/cjk_fragment', [0.24]);
};

// T=277.3s — Maximum complexity, pre-coupling
~timelineEvents[277.3] = {
	"[T=277.3] Maximum complexity pre-coupling".postln;
	if(~granularSynth.notNil) {
		~granularSynth.set(\density, 11.4, \posSpread, 0.71);
	};
	if(~noiseSynth.notNil) { ~noiseSynth.set(\amp, 0.051) };
	if(~resonatorFMSynth.notNil) { ~resonatorFMSynth.set(\amp, 0.08) };
	~H = 0.82;
	~sendOSC.('/h', [0.82]);
	~sendOSC.('/cjk_density', [0.96]);
	~sendOSC.('/cjk_fragment', [0.27]);
	~sendOSC.('/feedback', [0.17]);
	~sendOSC.('/scanline', [0.12]);
};

// =============================================
// T=281.1s — *** FIRST COUPLING EVENT ***
// =============================================
~timelineEvents[281.1] = {
	"[T=281.1] *** COUPLING 1 ***".postln;
	~phase = \coupling1;
	// Noise burst
	if(~noiseSynth.notNil) {
		~noiseSynth.set(\amp, 0.38, \pinkBrown, 0.5, \sweepTime, 2.0);
	};
	// Aggressive FM
	~chaoticFMSynth = Synth(\chaotic_fm, [
		\carFreq1, 183.7, \modRatio1, 4.11, \modIndex1, 8.6,
		\carFreq2, 71.3, \modRatio2, 3.77, \modIndex2, 7.2,
		\lpfCutoff, 12000, \amp, 0.44, \gate, 1
	]);
	// Reduce additive amps
	if(~additiveSynth.notNil) {
		var amps = [0.18, 0.14, 0.12, 0.09, 0.08, 0.07, 0.06, 0.05,
			0.04, 0.04, 0.03, 0.03, 0.02, 0.02, 0.016, 0.013,
			0.011, 0.009].collect(_ * 0.6);
		~additiveSynth.set(\amps, amps);
	};
	~H = 0.51;
	~sendOSC.('/coupling', [1]);
	~sendOSC.('/scanline', [0.89]);
	~sendOSC.('/feedback', [0.73]);
	~sendOSC.('/cjk_fragment', [0.81]);
	~sendOSC.('/h', [0.51]);
};

// T=288.9s — Chaos subsides, recovery begins
~timelineEvents[288.9] = {
	"[T=288.9] Recovery from coupling 1".postln;
	if(~chaoticFMSynth.notNil) {
		~chaoticFMSynth.set(\gate, 0);
		~chaoticFMSynth = nil;
	};
	// Noise ramp down over 6s
	~scheduleRamp.(~noiseSynth, \amp, 0.38, 0.041, 6.0);
	// Additive recovery: only 0.75x original, 14 partials
	if(~additiveSynth.notNil) {
		var amps = [0.18, 0.14, 0.12, 0.09, 0.08, 0.07, 0.06, 0.05,
			0.04, 0.04, 0.03, 0.03, 0.02, 0.02, 0, 0, 0, 0]
			.collect({ |a| a * 0.75 });
		~additiveSynth.set(\amps, amps);
	};
	~partialCount = 14;
	~phase = \recovery1;
	~sendOSC.('/coupling', [0]);
	~sendOSC.('/phase', ["recovery1"]);
	~scheduleOSCRamp.('/scanline', 0.89, 0.14, 4.0);
	~scheduleOSCRamp.('/feedback', 0.73, 0.22, 5.0);
	~scheduleOSCRamp.('/cjk_fragment', 0.81, 0.34, 8.0);
	~H = 0.63;
	~sendOSC.('/h', [0.63]);
};

// T=297.4s — Recovery stabilizes
~timelineEvents[297.4] = {
	"[T=297.4] Recovery stabilizes H=0.71".postln;
	~H = 0.71;
	if(~granularSynth.notNil) {
		~granularSynth.set(\density, 4.1, \posSpread, 0.5);
	};
	~sendOSC.('/h', [0.71]);
	~sendOSC.('/partial_count', [14]);
	~sendOSC.('/cjk_density', [0.79]);
	~sendOSC.('/cjk_fragment', [0.29]);
};

// T=303.1s — Phase 2 begins
~timelineEvents[303.1] = {
	"[T=303.1] Phase 2 — damaged stability".postln;
	~phase = \phase2;
	if(~granularSynth.notNil) { ~granularSynth.set(\grainDur, 1.1) };
	~sendOSC.('/phase', ["phase2"]);
	~sendOSC.('/h', [0.71]);
};

// T=344.7s — IDM gesture with detuning
~timelineEvents[344.7] = {
	"[T=344.7] IDM gesture with detuning".postln;
	~chaoticFMSynth = Synth(\chaotic_fm, [
		\carFreq1, 96.1, \modRatio1, 1.732, \modIndex1, 4.4,
		\carFreq2, 217.4, \modRatio2, 2.0, \modIndex2, 3.9,
		\amp, 0.23, \gate, 1
	]);
	~sendOSC.('/scanline', [0.29]);
	~sendOSC.('/feedback', [0.28]);
	~sendOSC.('/cjk_fragment', [0.38]);
};

// T=351.2s — FM ends
~timelineEvents[351.2] = {
	"[T=351.2] FM ends".postln;
	if(~chaoticFMSynth.notNil) {
		~chaoticFMSynth.set(\gate, 0);
		~chaoticFMSynth = nil;
	};
};

// T=377.4s — Granular morphs, texture coarsens
~timelineEvents[377.4] = {
	"[T=377.4] Granular morphs".postln;
	if(~granularSynth.notNil) {
		~granularSynth.set(\density, 9.2, \grainDur, 0.31, \posSpread, 0.82);
	};
	// Pitch ratio variation routine
	~controlRoutines.add(Routine({
		var pitches = [0.71, 0.94, 1.08, 1.24];
		loop {
			if(~granularSynth.notNil) {
				~granularSynth.set(\pitchRatio, pitches.choose);
			};
			rrand(1.1, 3.7).wait;
		};
	}).play(~masterClock));
	~H = 0.68;
	~sendOSC.('/h', [0.68]);
	~sendOSC.('/cjk_density', [0.72]);
};

// T=422.3s — CJK visible degradation
~timelineEvents[422.3] = {
	"[T=422.3] CJK visible degradation".postln;
	~sendOSC.('/cjk_fragment', [0.51]);
	~sendOSC.('/cjk_density', [0.68]);
	~sendOSC.('/cjk_legible_flash', [1]);
};

// T=453.1s — ATK spatial asymmetry
~timelineEvents[453.1] = {
	"[T=453.1] ATK spatial asymmetry".postln;
	// Gradual leftward azimuth drift
	~controlRoutines.add(Routine({
		var offset = 0.0;
		loop {
			offset = offset - 0.04;
			if(~additiveSynth.notNil) {
				var azimuths = [-2.7, -2.1, -1.6, -1.1, -0.7, -0.3, 0.2, 0.6,
					0.9, 1.3, 1.8, 2.2, 2.6, 3.0].collect(_ + offset)
					++ [0, 0, 0, 0];
				~additiveSynth.set(\azimuths, azimuths);
			};
			3.4.wait;
		};
	}).play(~masterClock));
	if(~noiseSynth.notNil) { ~noiseSynth.set(\amp, 0.028) };
	~H = 0.65;
	~sendOSC.('/h', [0.65]);
};

// T=491.4s — Pre-coupling buildup
~timelineEvents[491.4] = {
	"[T=491.4] Pre-coupling buildup".postln;
	if(~additiveSynth.notNil) {
		var ratios = [1.0, 1.618, 2.414, 3.267, 3.927, 4.669, 5.931, 7.183,
			8.123, 9.001, 10.774, 12.07, 13.71, 14.999, 0, 0, 0, 0];
		var freqs = ratios.collect({ |r| ~baseFreq * r });
		~additiveSynth.set(\freqs, freqs);
	};
	if(~granularSynth.notNil) {
		~scheduleRamp.(~granularSynth, \density, 8.4, 19.7, 2.0);
		SystemClock.sched(2.0, {
			~scheduleRamp.(~granularSynth, \density, 19.7, 8.4, 3.0);
			nil;
		});
	};
	~H = 0.58;
	~sendOSC.('/h', [0.58]);
	~sendOSC.('/scanline', [0.21]);
	~sendOSC.('/feedback', [0.31]);
	~sendOSC.('/cjk_fragment', [0.63]);
};

// T=524.2s — Maximum complexity of phase 2
~timelineEvents[524.2] = {
	"[T=524.2] Phase 2 maximum complexity".postln;
	~H = 0.56;
	~sendOSC.('/h', [0.56]);
	~sendOSC.('/cjk_density', [0.81]);
	~sendOSC.('/cjk_fragment', [0.67]);
	~sendOSC.('/feedback', [0.34]);
	~sendOSC.('/scanline', [0.24]);
};

// =============================================
// T=527.3s — *** SECOND COUPLING EVENT ***
// =============================================
~timelineEvents[527.3] = {
	"[T=527.3] *** COUPLING 2 ***".postln;
	~phase = \coupling2;
	// Heavy noise burst
	if(~noiseSynth.notNil) {
		~noiseSynth.set(\amp, 0.52, \pinkBrown, 0.2, \sweepTime, 1.1);
	};
	// Two simultaneous aggressive FM instances
	~chaoticFMSynthA = Synth(\chaotic_fm, [
		\carFreq1, 44.7, \modRatio1, 5.83, \modIndex1, 9.4,
		\carFreq2, 391.1, \modRatio2, 3.14, \modIndex2, 8.1,
		\amp, 0.38, \gate, 1
	]);
	~chaoticFMSynthB = Synth(\chaotic_fm, [
		\carFreq1, 217.8, \modRatio1, 2.414, \modIndex1, 7.7,
		\carFreq2, 83.4, \modRatio2, 4.669, \modIndex2, 8.8,
		\amp, 0.41, \gate, 1
	]);
	// Additive nearly overwhelmed
	if(~additiveSynth.notNil) {
		var amps = [0.18, 0.14, 0.12, 0.09, 0.08, 0.07, 0.06, 0.05,
			0.04, 0.04, 0.03, 0.03, 0.02, 0.02, 0, 0, 0, 0]
			.collect(_ * 0.4);
		~additiveSynth.set(\amps, amps);
	};
	// Granular wall of sound
	if(~granularSynth.notNil) { ~granularSynth.set(\density, 44.0) };
	~H = 0.29;
	~sendOSC.('/coupling', [2]);
	~sendOSC.('/scanline', [0.97]);
	~sendOSC.('/feedback', [0.88]);
	~sendOSC.('/cjk_fragment', [0.94]);
	~sendOSC.('/h', [0.29]);
};

// T=538.6s — Second chaos subsides
~timelineEvents[538.6] = {
	"[T=538.6] Recovery from coupling 2".postln;
	// Release both FM instances
	[~chaoticFMSynthA, ~chaoticFMSynthB].do({ |synth|
		if(synth.notNil) { synth.set(\gate, 0) };
	});
	~chaoticFMSynthA = nil;
	~chaoticFMSynthB = nil;
	// Noise ramp down
	~scheduleRamp.(~noiseSynth, \amp, 0.52, 0.037, 9.0);
	// Granular settle
	~scheduleRamp.(~granularSynth, \density, 44.0, 3.7, 8.0);
	// Additive: 10 partials, 0.55x baseline
	if(~additiveSynth.notNil) {
		var amps = [0.18, 0.14, 0.12, 0.09, 0.08, 0.07, 0.06, 0.05,
			0.04, 0.04, 0, 0, 0, 0, 0, 0, 0, 0].collect(_ * 0.55);
		~additiveSynth.set(\amps, amps);
	};
	~partialCount = 10;
	~phase = \recovery2;
	~H = 0.44;
	~sendOSC.('/coupling', [0]);
	~scheduleOSCRamp.('/scanline', 0.97, 0.19, 6.0);
	~scheduleOSCRamp.('/feedback', 0.88, 0.38, 7.0);
	~scheduleOSCRamp.('/cjk_fragment', 0.94, 0.61, 10.0);
	~sendOSC.('/h', [0.44]);
};

// T=553.4s — Phase 3 begins
~timelineEvents[553.4] = {
	"[T=553.4] Phase 3 — sparse, scarred".postln;
	~phase = \phase3;
	~H = 0.47;
	~sendOSC.('/phase', ["phase3"]);
	~sendOSC.('/h', [0.47]);
	~sendOSC.('/cjk_density', [0.64]);
	~sendOSC.('/cjk_fragment', [0.58]);
};

// T=587.3s — IDM gesture: fractured
~timelineEvents[587.3] = {
	"[T=587.3] Fractured IDM gesture".postln;
	~chaoticFMSynth = Synth(\chaotic_fm, [
		\carFreq1, 142.3, \modRatio1, 1.618, \modIndex1, 3.8,
		\carFreq2, 88.7, \modRatio2, 2.828, \modIndex2, 4.1,
		\amp, 0.19, \gate, 1
	]);
	~sendOSC.('/scanline', [0.24]);
	~sendOSC.('/feedback', [0.41]);
};

// T=591.4s — FM fades mid-gesture (incomplete)
~timelineEvents[591.4] = {
	"[T=591.4] FM cuts mid-gesture".postln;
	if(~chaoticFMSynth.notNil) {
		~chaoticFMSynth.set(\gate, 0);
		~chaoticFMSynth = nil;
	};
};

// T=622.7s — Wigner warm regions
~timelineEvents[622.7] = {
	"[T=622.7] Wigner warm regions".postln;
	~H = 0.44;
	~sendOSC.('/h', [0.44]);
	~sendOSC.('/cjk_density', [0.57]);
	~sendOSC.('/feedback', [0.42]);
};

// T=663.1s — Granular dominates
~timelineEvents[663.1] = {
	"[T=663.1] Granular dominates".postln;
	if(~granularSynth.notNil) {
		~granularSynth.set(\density, 17.3, \amp, 0.14, \grainDur, 0.17);
	};
	~H = 0.42;
	~sendOSC.('/h', [0.42]);
	~sendOSC.('/cjk_fragment', [0.71]);
};

// T=704.2s — ATK collapse begins (slow azimuth drift toward center)
~timelineEvents[704.2] = {
	"[T=704.2] ATK azimuth collapse begins".postln;
	~controlRoutines.add(Routine({
		loop {
			if(~additiveSynth.notNil) {
				var currentAz = [-2.7, -2.1, -1.6, -1.1, -0.7, -0.3, 0.2, 0.6,
					0.9, 1.3, 0, 0, 0, 0, 0, 0, 0, 0];
				// Move 0.08 radians toward center each iteration
				currentAz = currentAz.collect({ |az|
					if(az > 0) { (az - 0.08).max(0) } { (az + 0.08).min(0) };
				});
				~additiveSynth.set(\azimuths, currentAz);
			};
			4.1.wait;
		};
	}).play(~masterClock));
	~H = 0.39;
	~sendOSC.('/h', [0.39]);
};

// T=727.4s — Aborted IDM gesture
~timelineEvents[727.4] = {
	"[T=727.4] Aborted IDM gesture".postln;
	~chaoticFMSynth = Synth(\chaotic_fm, [
		\carFreq1, 77.3, \modRatio1, 3.14, \modIndex1, 5.2,
		\amp, 0.14, \gate, 1
	]);
	~sendOSC.('/scanline', [0.17]);
};

// T=729.7s — Aborted FM cuts instantly
~timelineEvents[729.7] = {
	"[T=729.7] FM seized — instant cut".postln;
	if(~chaoticFMSynth.notNil) {
		~chaoticFMSynth.free; // Instant, no release
		~chaoticFMSynth = nil;
	};
	~sendOSC.('/scanline', [0.0]);
};

// T=751.3s — Pre-coupling 3: exhausted state
~timelineEvents[751.3] = {
	"[T=751.3] Pre-coupling 3 — exhausted".postln;
	if(~granularSynth.notNil) { ~granularSynth.set(\density, 7.1) };
	if(~noiseSynth.notNil) { ~noiseSynth.set(\amp, 0.021) };
	if(~resonatorFMSynth.notNil) { ~resonatorFMSynth.set(\amp, 0.041) };
	~H = 0.36;
	~sendOSC.('/h', [0.36]);
	~sendOSC.('/cjk_density', [0.51]);
	~sendOSC.('/cjk_fragment', [0.78]);
	~sendOSC.('/feedback', [0.44]);
};

// =============================================
// T=757.1s — *** THIRD COUPLING EVENT ***
// =============================================
~timelineEvents[757.1] = {
	"[T=757.1] *** COUPLING 3 ***".postln;
	~phase = \coupling3;
	// Maximum noise
	if(~noiseSynth.notNil) { ~noiseSynth.set(\amp, 0.71) };
	// Three simultaneous FM instances
	~chaoticFMSynthA = Synth(\chaotic_fm, [
		\carFreq1, 29.3, \modRatio1, 6.28, \modIndex1, 11.2,
		\carFreq2, 487.1, \modRatio2, 4.11, \modIndex2, 9.7,
		\amp, 0.46, \gate, 1
	]);
	~chaoticFMSynthB = Synth(\chaotic_fm, [
		\carFreq1, 153.8, \modRatio1, 3.93, \modIndex1, 10.4,
		\carFreq2, 62.3, \modRatio2, 5.56, \modIndex2, 8.8,
		\amp, 0.43, \gate, 1
	]);
	~chaoticFMSynthC = Synth(\chaotic_fm, [
		\carFreq1, 312.4, \modRatio1, 2.17, \modIndex1, 9.1,
		\carFreq2, 118.7, \modRatio2, 7.21, \modIndex2, 10.6,
		\amp, 0.39, \gate, 1
	]);
	// Additive inaudible
	if(~additiveSynth.notNil) {
		~additiveSynth.set(\amps, Array.fill(18, { 0 }));
	};
	// Granular maximum
	if(~granularSynth.notNil) { ~granularSynth.set(\density, 88.0) };
	~H = 0.0;
	~sendOSC.('/coupling', [3]);
	~sendOSC.('/scanline', [1.0]);
	~sendOSC.('/feedback', [1.0]);
	~sendOSC.('/cjk_fragment', [1.0]);
	~sendOSC.('/h', [0.0]);
	~sendOSC.('/collapse', [0.0]);
};

// T=774.7s — Simultaneous cut to silence
~timelineEvents[774.7] = {
	"[T=774.7] SILENCE — all synths freed".postln;
	// Free ALL synths simultaneously
	[~additiveSynth, ~noiseSynth, ~chaoticFMSynth,
		~chaoticFMSynthA, ~chaoticFMSynthB, ~chaoticFMSynthC,
		~granularSynth, ~resonatorFMSynth].do({ |synth|
		if(synth.notNil) { synth.free };
	});
	~additiveSynth = nil; ~noiseSynth = nil;
	~chaoticFMSynth = nil; ~chaoticFMSynthA = nil;
	~chaoticFMSynthB = nil; ~chaoticFMSynthC = nil;
	~granularSynth = nil; ~resonatorFMSynth = nil;
	// ATK master remains
	~phase = \collapse;
	~sendOSC.('/coupling', [0]);
	~sendOSC.('/scanline', [0.0]);
	~sendOSC.('/feedback', [0.0]);
	~sendOSC.('/cjk_density', [0.0]);
	~sendOSC.('/phase', ["collapse"]);
};

// T=776.0s — Single sine emerges (after 1.3s silence)
~timelineEvents[776.0] = {
	"[T=776.0] Single sine emerges".postln;
	~collapseSynth = Synth(\single_sine_collapse, [
		\freq, 60.0, \freqDrift, 0.0, \amp, 0.0,
		\azimuth, 0, \elevation, 0
	]);
	// Amplitude ramp: 0 -> 0.23 over 3.4 seconds
	~scheduleRamp.(~collapseSynth, \amp, 0.0, 0.23, 3.4);
	~collapseAmount = 0.08;
	~gaussianRadius = 0.12;
	~sendOSC.('/collapse', [0.08]);
	~sendOSC.('/h', [0.0]);
	~sendOSC.('/gaussian_radius', [0.12]);
};

// T=784.1s — Single gaussian stabilizes
~timelineEvents[784.1] = {
	"[T=784.1] Gaussian stabilizes".postln;
	~collapseAmount = 0.19;
	~gaussianRadius = 0.27;
	~sendOSC.('/collapse', [0.19]);
	~sendOSC.('/gaussian_radius', [0.27]);
};

// T=799.3s — Frequency drift begins
~timelineEvents[799.3] = {
	"[T=799.3] Frequency drift begins".postln;
	if(~collapseSynth.notNil) { ~collapseSynth.set(\freqDrift, 1.4) };
	~gaussianRadius = 0.33;
	~sendOSC.('/gaussian_radius', [0.33]);
};

// T=851.7s — First recovery attempt (1 partial)
~timelineEvents[851.7] = {
	"[T=851.7] First recovery attempt".postln;
	~additiveSynth = Synth(\additive_core, [
		\freqs, [247.0] ++ Array.fill(17, { 0 }),
		\amps, [0.0] ++ Array.fill(17, { 0 }),
		\azimuths, [1.2] ++ Array.fill(17, { 0 }),
		\elevations, [0.1] ++ Array.fill(17, { 0 }),
		\gate, 1
	]);
	// 8s ramp up
	~scheduleRamp.(~additiveSynth, \amps,
		[0] ++ Array.fill(17, { 0 }),
		[0.031] ++ Array.fill(17, { 0 }), 8.0);
	~collapseAmount = 0.19; // dips from 0.23
	~sendOSC.('/collapse', [0.19]);
};

// T=862.4s — Partial attempt fails
~timelineEvents[862.4] = {
	"[T=862.4] Partial attempt fails".postln;
	if(~additiveSynth.notNil) {
		~additiveSynth.set(\gate, 0); // 4s release
		~additiveSynth = nil;
	};
	~collapseAmount = 0.23;
	~gaussianRadius = 0.38;
	~sendOSC.('/collapse', [0.23]);
	~sendOSC.('/gaussian_radius', [0.38]);
};

// T=903.4s — Second recovery attempt (2 partials)
~timelineEvents[903.4] = {
	"[T=903.4] Second recovery attempt".postln;
	~additiveSynth = Synth(\additive_core, [
		\freqs, [183.7, 441.2] ++ Array.fill(16, { 0 }),
		\amps, [0.024, 0.019] ++ Array.fill(16, { 0 }),
		\azimuths, [-0.8, 1.6] ++ Array.fill(16, { 0 }),
		\gate, 1
	]);
	~collapseAmount = 0.26; // dips from 0.31
	~sendOSC.('/collapse', [0.26]);
};

// T=911.3s — Second recovery fails
~timelineEvents[911.3] = {
	"[T=911.3] Second recovery fails".postln;
	if(~additiveSynth.notNil) {
		~additiveSynth.set(\gate, 0);
		~additiveSynth = nil;
	};
	~collapseAmount = 0.31;
	~sendOSC.('/collapse', [0.31]);
};

// T=944.8s — No more attempts
~timelineEvents[944.8] = {
	"[T=944.8] No more recovery attempts".postln;
	~collapseAmount = 0.44;
	~gaussianRadius = 0.43;
	~sendOSC.('/collapse', [0.44]);
	~sendOSC.('/gaussian_radius', [0.43]);
};

// T=982.1s — Sine amplitude micro-variation
~timelineEvents[982.1] = {
	"[T=982.1] Sine amplitude micro-variation".postln;
	// The SynthDef already has the SinOsc.kr modulation built in
	~gaussianRadius = 0.48;
	~sendOSC.('/gaussian_radius', [0.48]);
};

// T=1027.3s — Gaussian position drift
~timelineEvents[1027.3] = {
	"[T=1027.3] Gaussian position drift".postln;
	~collapseAmount = 0.57;
	~sendOSC.('/collapse', [0.57]);
	~sendOSC.('/gaussian_shift_x', [-0.07]);
	~sendOSC.('/gaussian_shift_y', [0.04]);
};

// T=1071.4s — Gaussian begins to shrink
~timelineEvents[1071.4] = {
	"[T=1071.4] Gaussian shrinking".postln;
	~gaussianRadius = 0.41;
	~sendOSC.('/gaussian_radius', [0.41]);
};

// T=1113.2s — Amplitude slowly decreasing
~timelineEvents[1113.2] = {
	"[T=1113.2] Amplitude drain".postln;
	// Ramp 0.23 -> 0.19 over 60 seconds
	~scheduleRamp.(~collapseSynth, \amp, 0.23, 0.19, 60.0, 0.5);
	~collapseAmount = 0.71;
	~gaussianRadius = 0.38;
	~sendOSC.('/collapse', [0.71]);
	~sendOSC.('/gaussian_radius', [0.38]);
};

// T=1157.6s — Final approach
~timelineEvents[1157.6] = {
	"[T=1157.6] Final approach".postln;
	~collapseAmount = 0.84;
	~gaussianRadius = 0.34;
	~sendOSC.('/collapse', [0.84]);
	~sendOSC.('/gaussian_radius', [0.34]);
};

// -- Hard cut is handled by the automation system at ~totalDuration --

// -- State reconstruction for seek --
~reconstructStateAtTime = { |targetTime|
	// Free all current synths
	[~additiveSynth, ~noiseSynth, ~chaoticFMSynth,
		~chaoticFMSynthA, ~chaoticFMSynthB, ~chaoticFMSynthC,
		~granularSynth, ~resonatorFMSynth, ~collapseSynth].do({ |synth|
		if(synth.notNil) { synth.free };
	});
	~additiveSynth = nil; ~noiseSynth = nil;
	~chaoticFMSynth = nil; ~chaoticFMSynthA = nil;
	~chaoticFMSynthB = nil; ~chaoticFMSynthC = nil;
	~granularSynth = nil; ~resonatorFMSynth = nil;
	~collapseSynth = nil;

	// Stop all control routines
	~controlRoutines.do({ |r| r.stop });
	~controlRoutines = List.new;

	// Collect all events up to targetTime, sorted
	var sortedTimes = ~timelineEvents.keys.asArray.sort;
	var eventsToRun = sortedTimes.select({ |t| t <= targetTime });

	// Run all events in sequence to reconstruct state
	eventsToRun.do({ |t|
		~timelineEvents[t].value;
	});

	"[SEEK] State reconstructed at " ++ targetTime.round(0.1).asString ++ "s";
};

"[Timeline] All events loaded.".postln;
)
