// ============================================================
// DECOHERENCE — ATK Ambisonic Setup
// First-order Ambisonics encoding/decoding via ATK
// ============================================================

(
// -- ATK Decoder Matrices --
// Stereo UHJ decoder (default for documentation/rehearsal)
~decoderUHJ = FoaDecoderKernel.newUHJ;
// Note: 8ch and 48ch decoders require custom matrices loaded at runtime

// -- Decoder switching function --
~switchDecoder = { |mode|
	~decoderMode = mode;
	("Decoder switched to: " ++ mode.asString).postln;

	// Rebuild the master synth with the new decoder
	if(~foaMasterSynth.notNil) {
		~foaMasterSynth.free;
	};

	switch(mode,
		\stereoUHJ, {
			~foaMasterSynth = Synth(\foa_master_uhj, [
				\inBus, ~atkBus,
				\amp, 1.0
			], addAction: \addToTail);
		},
		\oct, {
			~foaMasterSynth = Synth(\foa_master_8ch, [
				\inBus, ~atkBus,
				\amp, 1.0
			], addAction: \addToTail);
		},
		\klangdom48, {
			// Klangdom 48ch: use pantophonic decoder as approximation
			~foaMasterSynth = Synth(\foa_master_48ch, [
				\inBus, ~atkBus,
				\amp, 1.0
			], addAction: \addToTail);
		}
	);
};

// -- Helper: Encode a mono signal to B-format at given azimuth/elevation --
// Used inline in SynthDefs via FoaPanB
// FoaPanB.ar(in, azimuth, elevation) -> [W, X, Y, Z]

"[ATK] Setup complete. Default decoder: stereo UHJ.".postln;
)
