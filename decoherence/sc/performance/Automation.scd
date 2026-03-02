// ============================================================
// DECOHERENCE — Automation & Transport Control
// Handles play/pause/stop/seek, auto/manual mode switching
// ============================================================

(
var timelineRoutine;

// -- Sorted event times for scheduling --
~sortedEventTimes = ~timelineEvents.keys.asArray.sort;

// -- Find next event after a given time --
~findNextEventTime = { |time|
	var next = nil;
	~sortedEventTimes.do({ |t|
		if(t > time && next.isNil) { next = t };
	});
	next;
};

// -- Start timeline from current position --
~startTimeline = {
	if(~isPlaying.not) {
		~isPlaying = true;
		~isPaused = false;
		~startTime = Main.elapsedTime - ~currentTime;

		"[AUTO] Timeline started at " ++ ~currentTime.round(0.1).asString ++ "s".postln;

		// Main timeline routine
		timelineRoutine = Routine({
			var sortedTimes = ~sortedEventTimes;
			var startIdx = 0;

			// Find starting index based on current time
			sortedTimes.do({ |t, i|
				if(t <= ~currentTime) { startIdx = i + 1 };
			});

			// Schedule remaining events
			sortedTimes[startIdx..].do({ |eventTime|
				var waitTime = eventTime - ~currentTime;
				if(waitTime > 0) {
					~nextEventTime = eventTime;
					waitTime.wait;
				};
				// Update current time
				~currentTime = eventTime;

				// Execute event (auto mode fires all, manual mode checks)
				if(~autoMode) {
					~timelineEvents[eventTime].value;
				} {
					// Manual mode: store as pending
					~pendingEvents[eventTime] = ~timelineEvents[eventTime];
					("[MANUAL] Event at " ++ eventTime.round(0.1).asString
						++ "s stored as pending.").postln;
				};
			});

			// Wait for remaining time until hard cut
			var remainingTime = ~totalDuration - ~currentTime;
			if(remainingTime > 0) {
				~nextEventTime = ~totalDuration;
				remainingTime.wait;
			};

			// HARD CUT at total duration
			"[AUTO] *** HARD CUT ***".postln;
			s.freeAll;
			~sendOSC.('/hard_cut', [1]);
			~isPlaying = false;
			~phase = \complete;
			~currentTime = ~totalDuration;
		}).play(~masterClock);

		~timelineRoutines.add(timelineRoutine);

		// Time counter routine (updates ~currentTime continuously)
		~controlRoutines.add(Routine({
			loop {
				if(~isPlaying && ~isPaused.not) {
					~currentTime = Main.elapsedTime - ~startTime;
					// Check for hard cut
					if(~currentTime >= ~totalDuration) {
						"[AUTO] Duration reached. Hard cut.".postln;
						s.freeAll;
						~sendOSC.('/hard_cut', [1]);
						~isPlaying = false;
						~currentTime = ~totalDuration;
					};
				};
				0.05.wait; // 20Hz update rate
			};
		}).play(AppClock));
	};
};

// -- Pause timeline --
~pauseTimeline = {
	if(~isPlaying && ~isPaused.not) {
		~isPaused = true;
		~pausedAt = ~currentTime;
		// Stop timeline routine but keep synths alive
		~timelineRoutines.do({ |r| r.stop });
		~timelineRoutines = List.new;
		"[TRANSPORT] Paused at " ++ ~currentTime.round(0.1).asString ++ "s".postln;
	};
};

// -- Resume from pause --
~resumeTimeline = {
	if(~isPlaying && ~isPaused) {
		~isPaused = false;
		~startTime = Main.elapsedTime - ~pausedAt;
		~currentTime = ~pausedAt;
		// Restart timeline from current position
		~isPlaying = false; // Reset so startTimeline works
		~startTimeline.value;
		"[TRANSPORT] Resumed from " ++ ~currentTime.round(0.1).asString ++ "s".postln;
	};
};

// -- Stop timeline (hard stop, free all) --
~stopTimeline = {
	// Stop all routines
	~timelineRoutines.do({ |r| r.stop });
	~controlRoutines.do({ |r| r.stop });
	~timelineRoutines = List.new;
	~controlRoutines = List.new;

	// Free all synths
	s.freeAll;

	// Reset state
	~isPlaying = false;
	~isPaused = false;
	~currentTime = 0.0;
	~H = 1.0;
	~phase = \prelude;
	~partialCount = 0;
	~collapseAmount = 0.0;
	~gaussianRadius = 0.0;
	~nextEventTime = nil;

	// Clear synth references
	~additiveSynth = nil; ~noiseSynth = nil;
	~chaoticFMSynth = nil; ~chaoticFMSynthA = nil;
	~chaoticFMSynthB = nil; ~chaoticFMSynthC = nil;
	~granularSynth = nil; ~resonatorFMSynth = nil;
	~collapseSynth = nil; ~foaMasterSynth = nil;

	~pendingEvents = Dictionary.new;

	"[TRANSPORT] Stopped.".postln;
};

// -- Reset (stop but don't free synths at position 0) --
~resetTimeline = {
	// Stop all routines
	~timelineRoutines.do({ |r| r.stop });
	~controlRoutines.do({ |r| r.stop });
	~timelineRoutines = List.new;
	~controlRoutines = List.new;

	~isPlaying = false;
	~isPaused = false;
	~currentTime = 0.0;
	~nextEventTime = nil;

	"[TRANSPORT] Reset to 0.".postln;
};

// -- Seek to specific time --
~seekToTime = { |targetTime|
	var wasPlaying = ~isPlaying;

	// Pause everything
	~pauseTimeline.value;

	// Reconstruct state at target time
	~reconstructStateAtTime.(targetTime);

	~currentTime = targetTime;

	// If was playing, resume from new position
	if(wasPlaying) {
		~isPaused = false;
		~isPlaying = false;
		~startTimeline.value;
	};

	"[SEEK] Seeked to " ++ targetTime.round(0.1).asString ++ "s".postln;
};

"[Automation] Transport controls ready.".postln;
)
