// Private to the playback script. No audio data crosses the native bridge.
function makeEqualizer(context) {
    const input = context.createGain();
    let previous = input;
    const bands = [60, 160, 500, 1500, 4500, 12000].map((frequency, index) => {
        const node = context.createBiquadFilter();
        node.type = index === 0 ? "lowshelf" : index === 5 ? "highshelf" : "peaking";
        node.frequency.value = Math.min(frequency, context.sampleRate * .46);
        node.Q.value = .92;
        node.gain.value = 0;
        previous.connect(node);
        previous = node;
        return node;
    });
    previous.connect(context.destination);

    function set(gains, immediate = false) {
        const update = (param, value) => {
            if (immediate) param.value = value;
            else param.setTargetAtTime(value, context.currentTime, .018);
        };
        // Leave headroom for boosts and overlapping bands.
        const boost = Math.max(0, ...gains);
        update(input.gain, 10 ** (-(boost * 1.25) / 20));
        bands.forEach((band, i) => update(band.gain, gains[i]));
    }
    return {input, set};
}

function attachEqualizer() {
    const sources = new WeakMap();
    let context, filters, revision = 0;
    async function configure(media, settings) {
        const request = ++revision;
        const {enabled, gains} = settings;
        if (typeof enabled !== "boolean" || !Array.isArray(gains) || gains.length !== 6 ||
            !gains.every(v => Number.isFinite(v) && Math.abs(v) <= 12)) return false;
        if (!enabled) {
            filters?.set([0,0,0,0,0,0]);
            return true;
        }
        // A non-CORS cross-origin element would output silence when rerouted.
        // Leave that element on the original playback path. Never inspect a URL.
        if (!media || media.mediaKeys || (media.crossOrigin === null && !media.srcObject &&
            !media.matches('audio[src^="blob:"],audio[src^="data:"]'))) return false;
        try {
            if (!context) context = new AudioContext();
            if (context.state !== "running") await context.resume();
            if (request !== revision || context.state !== "running") return false;
            if (!filters) filters = makeEqualizer(context);
            filters.set(gains, !sources.has(media));
            if (!sources.has(media)) {
                const source = context.createMediaElementSource(media);
                source.connect(filters.input);
                sources.set(media, source);
            }
            return true;
        } catch { return false; }
    }
    return configure;
}
