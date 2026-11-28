// The browser schedules loops and both gain curves on its audio clock. Godot
// only sends a message on season, mute or lifetime changes.
// One context and one unlock handler across the canyon, door and restaurant.
globalThis.CanyonAudioDevice = {
    bytes(text) {
        if (Uint8Array.fromBase64) return Uint8Array.fromBase64(text);
        const binary = atob(text);
        const bytes = new Uint8Array(binary.length);
        for (let i = 0; i < bytes.length; ++i) bytes[i] = binary.charCodeAt(i);
        return bytes;
    },
    users: 0,
    acquire() {
        if (!this.users) {
            const Context = globalThis.AudioContext || globalThis.webkitAudioContext;
            try {
                this.context = new Context({sampleRate: 32000});
            } catch {
                this.context = new Context();
            }
            this.resume = () => {
                if (!document.hidden && this.context && this.context.state !== "running")
                    this.context.resume().catch(() => {});
            };
            for (const event of ["pointerdown", "touchend", "keydown", "pageshow"])
                window.addEventListener(event, this.resume, true);
            document.addEventListener("visibilitychange", this.resume);
        }
        this.users++;
        return this.context;
    },
    release() {
        if (--this.users > 0) return;
        for (const event of ["pointerdown", "touchend", "keydown", "pageshow"])
            window.removeEventListener(event, this.resume, true);
        document.removeEventListener("visibilitychange", this.resume);
        this.context.close().catch(() => {});
        this.context = null;
    }
};

globalThis.CanyonSeasonalMusic = class {
    constructor() {
        this.context = CanyonAudioDevice.acquire();
        this.master = this.context.createGain();
        this.master.connect(this.context.destination);
        this.voices = [];
        this.pending = null;
        this.loading = false;
        this.closed = false;
        this.revision = 0;
        this.epoch = null;
    }

    setMuted(muted) {
        this.master.gain.setTargetAtTime(muted ? 0 : 10 ** (-6 / 20), this.context.currentTime, 0.018);
    }

    select(id, compressed, failed) {
        this.pending = {id, compressed, failed, revision: ++this.revision};
        this.drain();
    }

    async drain() {
        // During a handover keep only the latest request. The outgoing source's
        // onended fires even if the game frame that requested it is expensive.
        if (this.closed || this.loading || this.voices.length === 2 || !this.pending) return;
        const request = this.pending;
        this.pending = null;
        if (this.voices[0]?.id === request.id) return;
        this.loading = true;
        try {
            const data = CanyonAudioDevice.bytes(request.compressed);
            request.compressed = null;
            const buffer = await this.context.decodeAudioData(data.buffer);
            if (!this.closed && this.revision === request.revision) this.start(request.id, buffer);
        } catch (error) {
            if (!this.closed && this.revision === request.revision) {
                console.warn("Seasonal audio decoder:", error);
                request.failed();
            }
        } finally {
            this.loading = false;
            this.drain();
        }
    }

    start(id, buffer) {
        const beat = 60 / 84;
        const lead = this.context.currentTime + 0.025;
        if (this.epoch === null) this.epoch = lead;
        const old = this.voices[0];
        const earliest = Math.max(lead, old?.fullAt ?? lead);
        const at = this.epoch + Math.ceil((earliest - this.epoch) / beat) * beat;
        const duration = old ? 2 * beat : 0.25;
        const source = this.context.createBufferSource();
        const gain = this.context.createGain();
        source.buffer = buffer;
        source.loop = true;
        source.loopEnd = Math.min(144 * beat, buffer.duration);
        source.connect(gain).connect(this.master);
        const incoming = new Float32Array(65);
        const outgoing = new Float32Array(65);
        for (let i = 0; i < incoming.length; ++i) {
            const phase = i / (incoming.length - 1) * Math.PI / 2;
            incoming[i] = Math.sin(phase);
            outgoing[i] = Math.cos(phase);
        }
        gain.gain.value = 0;
        gain.gain.setValueCurveAtTime(incoming, at, duration);
        const voice = {id, source, gain, fullAt: at + duration};
        this.voices.push(voice);
        source.onended = () => {
            source.disconnect();
            gain.disconnect();
            this.voices = this.voices.filter(other => other !== voice);
            this.drain();
        };
        source.start(at, (at - this.epoch) % source.loopEnd);
        if (old) {
            // The initial fade may still be running when a chapter changes.
            // The next beat is always later than the first 250 ms fade.
            old.gain.gain.setValueCurveAtTime(outgoing, at, duration);
            old.source.stop(at + duration);
        }
    }

    close() {
        this.closed = true;
        this.pending = null;
        for (const voice of this.voices) {
            voice.source.onended = null;
            voice.source.stop();
            voice.source.disconnect();
            voice.gain.disconnect();
        }
        this.voices = [];
        this.master.disconnect();
        CanyonAudioDevice.release();
    }
};


// The Godot 4.6 Web sample backend restarts a loop from an "ended" event
// on the main thread. Use a native looping source for the continuous bed.
globalThis.CanyonWeatherAudio = class {
    constructor() {
        this.context = CanyonAudioDevice.acquire();
        this.bed = this.context.createGain();
        this.bed.gain.value = 0;
        this.bed.connect(this.context.destination);
        this.rumbleGain = this.context.createGain();
        this.rumbleGain.gain.value = 10 ** (-11 / 20);
        this.rumbleGain.connect(this.context.destination);
        this.offset = 0;
    }

    sample(id, encoded, rate) {
        const bytes = CanyonAudioDevice.bytes(encoded);
        const pcm = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
        const buffer = this.context.createBuffer(1, bytes.length / 2, rate);
        const channel = buffer.getChannelData(0);
        for (let i = 0; i < channel.length; ++i) {
            channel[i] = pcm.getInt16(2*i, true) / 32768;
        }
        this[id] = buffer;
    }

    setLevel(level, paused) {
        const now = this.context.currentTime;
        if (paused || level <= 0) {
            if (this.rain) {
                this.offset = paused ? (this.offset + now - this.started) % this.rainBuffer.duration : 0;
                const old = this.rain;
                this.bed.gain.setTargetAtTime(0, now, .005);
                old.stop(now + .025);
                this.rain = null;
            }
            if (!paused) this.offset = 0;
            if (paused && this.thunder) {
                this.thunderOffset += (now - this.thunderStart) * this.pitch;
                this.thunder.stop();
                this.thunder = null;
            }
            return;
        }
        if (!this.rain) {
            const source = this.context.createBufferSource();
            source.buffer = this.rainBuffer;
            source.loop = true;
            source.connect(this.bed);
            source.onended = () => source.disconnect();
            source.start(now, this.offset);
            this.started = now;
            this.rain = source;
        }
        this.bed.gain.setTargetAtTime(level, now, .035);
        if (this.thunderOffset > 0 && !this.thunder) this.playThunder(this.pitch, this.thunderOffset);
    }

    playThunder(pitch, offset = 0) {
        if (this.thunder) this.thunder.stop();
        this.thunderOffset = 0;
        if (offset >= this.thunderBuffer.duration) return;
        const source = this.context.createBufferSource();
        source.buffer = this.thunderBuffer;
        source.playbackRate.value = pitch;
        this.pitch = pitch;
        this.thunderOffset = offset;
        this.thunderStart = this.context.currentTime;
        source.connect(this.rumbleGain);
        source.onended = () => {
            source.disconnect();
            if (this.thunder === source) {
                this.thunder = null;
                this.thunderOffset = 0;
            }
        };
        this.thunder = source;
        source.start(0, offset);
    }

    reset() {
        if (this.rain) this.rain.stop();
        if (this.thunder) this.thunder.stop();
        this.thunder = null;
        this.rain = null;
        this.offset = this.thunderOffset = 0;
        this.bed.gain.cancelScheduledValues(this.context.currentTime);
        this.bed.gain.value = 0;
    }

    close() {
        this.reset();
        this.bed.disconnect();
        this.rumbleGain.disconnect();
        CanyonAudioDevice.release();
    }
};
