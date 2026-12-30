// Isolated WebKit world. A native gesture addresses one control in the
// existing flow dialog. Never post page text, account details or URLs.
(() => {
    if (location.origin !== "https://zvuk.com") return;
    const text = el => (el?.textContent || "").replace(/\s+/g, " ").trim();
    const find = (root, name) => [...root.querySelectorAll("button,[role=button],label,a,div,span")]
        .find(el => text(el) === name && el.getBoundingClientRect().width);
    const pressed = el => el.matches(':checked,[aria-checked=true],[aria-pressed=true],[aria-selected=true]') ||
        !!el.querySelector('input:checked') || /(?:_|\s)(?:active|selected|checked|chosen)(?:_|\s|$)/i.test(el.className) ||
        getComputedStyle(el).backgroundColor === "rgb(255, 255, 255)";
    const languages = ["Все языки", "Зарубежное", "Русское", "Без слов"];
    const genres = ["Классика", "Эмбиент", "Электроника", "Фолк", "Хип-хоп", "Инди", "Инструментал",
        "Метал", "Поп", "Рок", "Саундтреки", "Джаз", "Блюз", "Шансон", "Регги", "R&B", "Панк", "Кантри"];
    const unit = n => Math.min(1, Math.max(0, n));
    let dialog, play, pad, slider, moodPoint, sliderPoint, choices = [], last = "";
    let pending = null, rejected = false;
    function locate() {
        play = find(document, "Запустить поток");
        dialog = play?.parentElement;
        while (dialog && !text(dialog).includes("Популярность")) dialog = dialog.parentElement;
        if (!dialog || dialog === document.body || !find(dialog, "Все языки")) return false;
        pad = [...dialog.querySelectorAll("div,section,canvas,svg")].filter(el => {
            const rect = el.getBoundingClientRect();
            return rect.width > 220 && rect.height > 70 && rect.height < 360 &&
                !text(el).includes("Популярность") && !text(el).includes("Жанры");
        }).sort((a,b) => b.getBoundingClientRect().width - a.getBoundingClientRect().width)[0];
        slider = dialog.querySelector('input[type=range],[role=slider],[class*="Slider_root"],[class*="Range_root"]');
        if (slider && slider.getBoundingClientRect().width < 80) slider = slider.parentElement;
        if (!slider) {
            const label = find(dialog, "Популярность");
            slider = label?.nextElementSibling || label?.parentElement?.nextElementSibling;
        }
        moodPoint = pad?.querySelector('[class*="thumb" i],[class*="cursor" i],[class*="handle" i],[class*="knob" i],[style*="left"]');
        sliderPoint = slider?.querySelector('[class*="thumb" i],[class*="handle" i],[style*="left"]');
        choices = [...genres, ...languages].map(name => ({name, el: find(dialog, name)})).filter(c => c.el);
        return true;
    }
    function position(area, marker, vertical = false) {
        if (!area || !marker) return 0.5;
        const frame = area.getBoundingClientRect(), dot = marker.getBoundingClientRect();
        return unit(vertical ? (dot.y + dot.height/2 - frame.y) / frame.height : (dot.x + dot.width/2 - frame.x) / frame.width);
    }
    function publish() {
        if (!locate()) return false;
        const range = slider?.matches("input[type=range]") ? slider : slider?.querySelector('input[type=range]');
        const value = range ? (+range.value - +range.min) / (+(range.max || 100) - +range.min) : position(slider, sliderPoint);
        const snapshot = {type: "flowSettings", x: position(pad, moodPoint), y: position(pad, moodPoint, true),
            popularity: unit(value), pad: !!pad, slider: !!slider && slider.getBoundingClientRect().width > 80,
            options: choices.map(({name, el}) => ({name, language: languages.includes(name), selected: pressed(el)}))};
        const key = JSON.stringify(snapshot);
        if (pending) {
            if (!pending(snapshot)) return true;
            pending = null;
            rejected = false;
        }
        if (last !== key) {
            last = key;
            window.webkit.messageHandlers.pulse.postMessage(snapshot);
        }
        return true;
    }
    function setPoint(control, marker, x, y) {
        if (!control) return false;
        const frame = control.getBoundingClientRect();
        if (frame.width <= 80) return false;
        const clientX = frame.left + frame.width * unit(x);
        const clientY = frame.top + frame.height * unit(y);
        const target = marker || control;
        const event = {clientX, clientY, bubbles: true, cancelable: true, view: window, pointerId: 1, pointerType: "mouse"};
        for (const kind of ["pointerdown", "mousedown", "pointermove", "mousemove", "pointerup", "mouseup", "click"]) {
            const Type = kind.startsWith("pointer") ? PointerEvent : MouseEvent;
            target.dispatchEvent(new Type(kind, {...event, buttons: /down|move/.test(kind) ? 1 : 0}));
        }
        return true;
    }
    globalThis.pulseFlow = (action, key, value) => {
        if (action === "settings") {
            last = "";
            pending = null;
            rejected = false;
            if (publish()) return true;
            const button = find(document, "Настроить");
            if (!button) return false;
            button.click();
        } else {
            if (!locate()) return false;
            if (pending) return false;
            if (action === "flowStart") {
                if (rejected) return false;
                if (play.disabled) return false;
                play.click();
                return true;
            }
            if (action === "flowChoice") {
                if (choices[value]?.name !== key) return false;
                const expected = languages.includes(key) || !pressed(choices[value].el);
                pending = state => state.options.some(option => option.name === key && option.selected === expected);
                choices[value].el.click();
            } else if (action === "flowReset") {
                const reset = find(dialog, "Сбросить");
                if (!reset) return false;
                rejected = false;
                reset.click();
            } else if (action === "flowMood") {
                const x = Math.floor(value/1001)/1000, y = value%1001/1000;
                if (!setPoint(pad, moodPoint, x, y)) return false;
                pending = state => Math.abs(state.x-x) < .07 && Math.abs(state.y-y) < .08;
            } else if (action === "flowPopularity") {
                const range = slider?.matches("input[type=range]") ? slider : slider?.querySelector('input[type=range]');
                if (range) {
                    const v = +range.min + unit(value / 1000) * (+(range.max || 100) - +range.min);
                    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, "value").set.call(range, String(v));
                    range.dispatchEvent(new Event("input", {bubbles:true}));
                    range.dispatchEvent(new Event("change", {bubbles:true}));
                } else if (!setPoint(slider, sliderPoint, value / 1000, 0.5)) return false;
                pending = state => Math.abs(state.popularity - value/1000) < .06;
            } else return false;
        }
        const attempt = pending;
        if (attempt) setTimeout(() => {
            if (pending !== attempt) return;
            pending = null;
            rejected = true;
            window.webkit.messageHandlers.pulse.postMessage({type: "flowRejected"});
        }, 1500);
        last = "";
        setTimeout(publish, 280);
        return true;
    };
    globalThis.pulseReadFlow = () => { if (dialog?.isConnected) publish(); };
})();
