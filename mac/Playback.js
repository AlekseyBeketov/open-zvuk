// Runs in the site's world. Zvuk plays detached Audio elements, whose
// events never bubble to document. Observe standard media events only.
(() => {
    if (location.origin !== "https://zvuk.com") return;
    let active, repeatOne = false;
    const configure = attachEqualizer();
    document.addEventListener("pulse:equalize", async event => {
        if (typeof event.detail !== "string" || event.detail.length > 256) return;
        let settings;
        try { settings = JSON.parse(event.detail); } catch { return; }
        if (!settings || !Number.isSafeInteger(settings.id)) return;
        const ok = await configure(active, settings);
        document.dispatchEvent(new CustomEvent("pulse:equalized", {detail: settings.id + ":" + Number(ok)}));
    });
    let lastUpdate = 0;
    const watched = new WeakSet();
    const events = ["playing", "pause", "timeupdate", "seeked", "volumechange", "ended", "loadedmetadata"];
    function report(event) {
        const media = event.target;
        if (!(media instanceof HTMLAudioElement)) return;
        if (event.type === "playing") {
            active = media;
            if (repeatOne) media.loop = true;
        }
        if (media !== active) return;
        const now = performance.now();
        if (event.type === "timeupdate" && now - lastUpdate < 500) return;
        lastUpdate = now;
        const detail = JSON.stringify({
            started: event.type === "playing", playing: !media.paused && !media.ended, time: media.currentTime || 0,
            duration: Number.isFinite(media.duration) ? media.duration : 0,
            volume: media.muted ? 0 : media.volume
        });
        document.dispatchEvent(new CustomEvent("pulse:state", {detail}));
        if (event.type === "ended" && !repeatOne) document.dispatchEvent(new Event("pulse:ended"));
    }

    const play = HTMLMediaElement.prototype.play;
    HTMLAudioElement.prototype.play = function (...args) {
        if (!watched.has(this)) {
            watched.add(this);
            for (const event of events) this.addEventListener(event, report);
        }
        return Reflect.apply(play, this, args);
    };
    for (const event of events) {
        document.addEventListener(event, e => {
            if (!watched.has(e.target)) report(e);
        }, true);
    }

    document.addEventListener("pulse:control", event => {
        if (!active || typeof event.detail !== "string") return;
        const [command, amount] = event.detail.split(":");
        const value = Number(amount);
        if (!Number.isFinite(value) || value < 0 || value > 1) return;
        switch (command) {
            case "toggle":
                if (active.paused) active.play().catch(() => document.dispatchEvent(new Event("pulse:blocked")));
                else active.pause();
                break;
            case "seek":
                if (!Number.isFinite(active.duration)) return;
                active.currentTime = active.duration * value;
                break;
            case "repeat":
                repeatOne = !repeatOne;
                active.loop = repeatOne;
                break;
            case "mute": active.muted = !active.muted; break;
            case "volume": active.muted = false; active.volume = value; break;
            default: return;
        }
        event.preventDefault();
    });
})();
