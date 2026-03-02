// ============================================================
// DECOHERENCE — SynthDef Definitions
// All synths use SC3Plugins where specified
// All sources encode to B-format via FoaPanB -> ATK bus
// ============================================================

(

// -------------------------------------------------------
// \additive_core — 18 Gendy3 partials with ATK panning
// -------------------------------------------------------
SynthDef(\additive_core, { |out, gate = 1|
	var freqs = \freqs.kr(Array.fill(18, { |i| 41.2 * (i + 1) }));
	var amps = \amps.kr(Array.fill(18, { |i| 0.18 / (i + 1) }));
	var azimuths = \azimuths.kr(Array.fill(18, { |i| i.linlin(0, 17, -pi, pi) }));
	var elevations = \elevations.kr(Array.fill(18, { 0.0 }));
	var env = EnvGen.kr(Env.asr(0.01, 1.0, 4.0), gate, doneAction: 2);
	var bfSig = [0, 0, 0, 0];

	18.do { |i|
		var freq = freqs[i];
		var amp = amps[i];
		var az = azimuths[i];
		var el = elevations[i];
		// Gendy3 (SC3Plugin): stochastic waveform generator
		var adparam = TRand.kr(0.3, 2.0, Impulse.kr(0));
		var ddparam = TRand.kr(0.3, 2.0, Impulse.kr(0));
		var sig = Gendy3.ar(
			ampdist: 1,
			durdist: 1,
			adparam: adparam,
			ddparam: ddparam,
			freq: freq,
			ampscale: amp,
			durscale: 0.01,
			initCPs: 12,
			knum: 12
		);
		// Encode each partial to B-format (W, X, Y, Z)
		var encoded = FoaPanB.ar(sig, az, el);
		bfSig = bfSig + encoded;
	};

	bfSig = bfSig * env;
	Out.ar(~atkBus, bfSig);
}).add;


// -------------------------------------------------------
// \noise_coupling — Pink/Brown noise through BPF banks
// with COsc sub-frequency coupling
// -------------------------------------------------------
SynthDef(\noise_coupling, { |out, pinkBrown = 0.3, amp = 0.05, sweepTime = 8.0, gate = 1|
	var pink = PinkNoise.ar(1.0);
	var brown = BrownNoise.ar(1.0);
	var noise = (pink * (1.0 - pinkBrown)) + (brown * pinkBrown);
	var env = EnvGen.kr(Env.asr(0.03, 1.0, 3.0), gate, doneAction: 2);

	// 3 parallel BPF banks
	var bpf1 = BPF.ar(noise, 180, 0.3);
	var bpf2 = BPF.ar(noise, 840, 0.3);
	var bpf3 = BPF.ar(noise, 3200, 0.3);
	var filtered = (bpf1 + bpf2 + bpf3) * 0.5;

	// Additional sub-frequency coupling texture: COsc at 55 * golden ratio
	var subFreq = 55 * 1.618;
	var subBuf = LocalBuf(2048);
	var sub = COsc.ar(subBuf, subFreq, 0.3, 0.15);

	var mixed = (filtered + sub) * amp * env;

	// Azimuth sweeps automatically +/- pi/3
	var azSweep = SinOsc.kr(1.0 / sweepTime) * (pi / 3);
	var encoded = FoaPanB.ar(mixed, azSweep, 0.05);

	Out.ar(~atkBus, encoded);
}).add;


// -------------------------------------------------------
// \chaotic_fm — Two FM pairs with feedback (LocalIn/LocalOut)
// -------------------------------------------------------
SynthDef(\chaotic_fm, { |out,
	carFreq1 = 110, modRatio1 = 1.414, modIndex1 = 4.0,
	carFreq2 = 220, modRatio2 = 2.0, modIndex2 = 3.5,
	lpfCutoff = 6000, amp = 0.2, azimuth = 0, elevation = 0.1, gate = 1|

	var env = EnvGen.kr(Env.asr(0.01, 1.0, 2.0), gate, doneAction: 2);

	// Feedback from previous sample
	var fb = LocalIn.ar(2);

	// FM pair 1 with feedback
	var modFreq1 = carFreq1 * modRatio1;
	var mod1 = SinOsc.ar(modFreq1) * modIndex1 * modFreq1 * (1.0 + (fb[0] * 0.3));
	var car1 = SinOsc.ar(carFreq1 + mod1);

	// FM pair 2 with feedback
	var modFreq2 = carFreq2 * modRatio2;
	var mod2 = SinOsc.ar(modFreq2) * modIndex2 * modFreq2 * (1.0 + (fb[1] * 0.3));
	var car2 = SinOsc.ar(carFreq2 + mod2);

	// Feed back with 1-sample delay
	LocalOut.ar([car1 * SampleDur.ir, car2 * SampleDur.ir]);

	// Sum and filter
	var sig = LPF.ar(car1 + car2, lpfCutoff) * amp * env * 0.5;

	// Encode to B-format
	var encoded = FoaPanB.ar(sig, azimuth, elevation);
	Out.ar(~atkBus, encoded);
}).add;


// -------------------------------------------------------
// \granular_field — GrainBuf reading from procedural buffer
// -------------------------------------------------------
SynthDef(\granular_field, { |out,
	density = 2.0, grainDur = 1.0, pitchRatio = 1.0,
	posSpread = 0.3, amp = 0.05, gate = 1|

	var env = EnvGen.kr(Env.asr(0.1, 1.0, 3.0), gate, doneAction: 2);

	// Grain trigger at variable density
	var trig = Impulse.ar(density);

	// Random position within buffer, modulated by posSpread
	var pos = TRand.ar(0.0, posSpread, trig);

	// GrainBuf (SC3Plugin)
	var sig = GrainBuf.ar(
		numChannels: 1,
		trigger: trig,
		dur: grainDur,
		sndbuf: ~grainBuffer,
		rate: pitchRatio,
		pos: pos,
		interp: 2,
		pan: 0,
		envbufnum: -1
	);

	sig = sig * amp * env;

	// Azimuth jittered per grain via LFNoise0
	var azJitter = LFNoise0.kr(density.max(0.5)) * 0.8;
	var encoded = FoaPanB.ar(sig, azJitter, 0.0);
	Out.ar(~atkBus, encoded);
}).add;


// -------------------------------------------------------
// \single_sine_collapse — Pure sine for collapse phase
// -------------------------------------------------------
SynthDef(\single_sine_collapse, { |out,
	freq = 60.0, freqDrift = 0.0, amp = 0.0,
	azimuth = 0, elevation = 0|

	// Extremely slow frequency drift
	var driftMod = SinOsc.kr(1 / 240) * freqDrift;
	var sig = SinOsc.ar(freq + driftMod) * amp;

	// Slow amplitude modulation (systolic irregularity)
	var ampMod = SinOsc.kr(1 / 310) * 0.012;
	sig = sig * (1.0 + ampMod);

	var encoded = FoaPanB.ar(sig, azimuth, elevation);
	Out.ar(~atkBus, encoded);
}).add;


// -------------------------------------------------------
// \foa_master_uhj — Master decoder: Stereo UHJ
// -------------------------------------------------------
SynthDef(\foa_master_uhj, { |inBus, amp = 1.0|
	var bfSig = In.ar(inBus, 4);
	// Decode from B-format to stereo UHJ
	var decoded = FoaDecode.ar(bfSig, ~decoderUHJ);
	// Master limiter
	decoded = Limiter.ar(decoded * amp, 0.95, 0.01);
	Out.ar(0, decoded);
}).add;


// -------------------------------------------------------
// \foa_master_8ch — Master decoder: 8-channel peripheral
// -------------------------------------------------------
SynthDef(\foa_master_8ch, { |inBus, amp = 1.0|
	var bfSig = In.ar(inBus, 4);
	// Decode to 8 channels using pantophonic decoder
	var decoded = FoaDecode.ar(bfSig,
		FoaDecoderMatrix.newPanto(8, \energy));
	decoded = Limiter.ar(decoded * amp, 0.95, 0.01);
	Out.ar(0, decoded);
}).add;


// -------------------------------------------------------
// \foa_master_48ch — Master decoder: 48-channel (Klangdom)
// -------------------------------------------------------
SynthDef(\foa_master_48ch, { |inBus, amp = 1.0|
	var bfSig = In.ar(inBus, 4);
	// For Klangdom 48ch: use pantophonic decoder with maximum speakers
	// Real deployment would load a custom decoder matrix
	var decoded = FoaDecode.ar(bfSig,
		FoaDecoderMatrix.newPanto(8, \energy));
	// In 48ch mode, first 8 channels carry the decoded signal;
	// remaining channels would be fed by a higher-order decoder in production
	decoded = Limiter.ar(decoded * amp, 0.95, 0.01);
	Out.ar(0, decoded);
}).add;


"[SynthDefs] All SynthDefs added.".postln;

)
