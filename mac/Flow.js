// Isolated WebKit world. A native gesture addresses one control in the
// existing flow dialog. Never post page text, account details or URLs.
(() => {
    if (location.origin !== "https://zvuk.com") return;
    const clean = value => (value || "").replace(/\s+/g, " ").trim();
    const text = el => clean(el?.textContent);
    const visible = el => {
        const rect = el?.getBoundingClientRect();
        return !!rect && rect.width > 0 && rect.height > 0;
    };
    const find = (root, name) => [...root.querySelectorAll("button,[role=button],label,a,div,span")]
        .find(el => text(el) === name && visible(el));
    const actionButton = (root, ...names) => [...root.querySelectorAll("button,[role=button]")]
        .find(el => visible(el) && (names.includes(text(el)) || names.includes(clean(el.getAttribute("aria-label")))));
    const flowSheet = () => [...document.querySelectorAll('[class*="WaveSettingsModal_wrapper"]')].find(visible);
    const pressed = el => el.matches(':checked,[aria-checked=true],[aria-pressed=true],[aria-selected=true]') ||
        !!el.querySelector('input:checked,[aria-checked=true],[data-state="checked"]') || /(?:_|\s)(?:active|selected|checked|chosen)(?:_|\s|$)/i.test(el.className) ||
        getComputedStyle(el).backgroundColor === "rgb(255, 255, 255)";
    const languages = ["Все языки", "Зарубежное", "Русское", "Без слов"];
    const genres = ["Классика", "Эмбиент", "Электроника", "Фолк", "Хип-хоп", "Инди", "Инструментал",
        "Метал", "Поп", "Рок", "Саундтреки", "Джаз", "Блюз", "Шансон", "Регги", "R&B", "Панк", "Кантри"];
    const unit = n => Math.min(1, Math.max(0, n));
    let dialog, play, pad, slider, moodPoint, sliderPoint, choices = [], last = "";
    let pending = null, rejected = false, modal = false, expand;
    function locate() {
        const sheet = flowSheet();
        modal = !!sheet;
        // While the flow is playing, the same settings form can stay mounted
        // without the initial "Запустить поток" action.
        const inline = [...document.querySelectorAll('[class*="Settings_wrapper"]')]
            .find(el => visible(el) && text(el).includes("Популярность"));
        const start = actionButton(document, "Запустить поток");
        dialog = sheet || inline || start?.closest('[class*="Settings_wrapper"]') || start?.parentElement;
        while (dialog && !text(dialog).includes("Популярность")) dialog = dialog.parentElement;
        if (!dialog || !visible(dialog) || dialog === document.body) return false;
        play = actionButton(dialog, modal ? "Применить" : "Запустить поток");
        if (modal && !play) return false;
        expand = dialog.querySelector('button[class*="Settings_genreButton"]');
        pad = dialog.querySelector('[class*="TrackpadMood_trackpad__"]') || [...dialog.querySelectorAll("div,section,canvas,svg")].filter(el => {
            const rect = el.getBoundingClientRect();
            return rect.width > 220 && rect.height > 70 && rect.height < 360 &&
                !text(el).includes("Популярность") && !text(el).includes("Жанры");
        }).sort((a,b) => b.getBoundingClientRect().width - a.getBoundingClientRect().width)[0];
        slider = dialog.querySelector('[class*="StepInput_stepInputRoot"],input[type=range],[role=slider],[class*="Slider_root"],[class*="Range_root"]');
        if (slider && slider.getBoundingClientRect().width < 80) slider = slider.parentElement;
        if (!slider) {
            const label = find(dialog, "Популярность");
            slider = label?.nextElementSibling || label?.parentElement?.nextElementSibling;
        }
        moodPoint = pad?.querySelector('[class*="thumb" i],[class*="cursor" i],[class*="handle" i],[class*="knob" i],[style*="left"]');
        sliderPoint = slider?.querySelector('[class*="thumb" i],[class*="handle" i],[style*="left"]');
        const inputs = dialog.querySelectorAll('[class*="WaveSettingsModal_checkboxRoot"],[class*="WaveSettingsModal_radioRoot"]');
        choices = inputs.length ? [...inputs].map(el => ({name:text(el), el})) :
            [...genres, ...languages].map(name => ({name, el: find(dialog, name)})).filter(c => c.el);
        return !!expand || choices.length > 0;
    }
    function position(area, marker, vertical = false) {
        if (!area || !marker) return 0.5;
        const frame = area.getBoundingClientRect(), dot = marker.getBoundingClientRect();
        return unit(vertical ? (dot.y + dot.height/2 - frame.y) / frame.height : (dot.x + dot.width/2 - frame.x) / frame.width);
    }
    function publish() {
        if (!locate()) return false;
        const range = slider?.matches("input[type=range]") ? slider : slider?.querySelector('input[type=range]');
        const progress = slider?.querySelector('[class*="StepInput_stepInputProgress"]');
        const steps = slider?.querySelectorAll('button[class*="StepInput_dotContainerDot"]').length || 0;
        const value = progress ? parseFloat(progress.style.width)/100 : range ? (+range.value - +range.min) / (+(range.max || 100) - +range.min) : position(slider, sliderPoint);
        const snapshot = {type: "flowSettings", x: position(pad, moodPoint), y: position(pad, moodPoint, true),
            steps, modal, expand: !!expand, popularity: unit(value), pad: !!pad, slider: !!slider && slider.getBoundingClientRect().width > 80,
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
        // A click belongs to the pad beneath the pointer. The thumb itself
        // is offset and receives drag gestures in some desktop layouts.
        const target = control.querySelector('[class*="TrackpadMood_pad"]') || marker || control;
        const event = {clientX, clientY, bubbles: true, cancelable: true, view: window, pointerId: 1, pointerType: "mouse", isPrimary:true, button:0};
        for (const kind of ["pointerdown", "mousedown", "pointermove", "mousemove", "pointerup", "mouseup", "click"]) {
            const Type = kind.startsWith("pointer") ? PointerEvent : MouseEvent;
            target.dispatchEvent(new Type(kind, {...event, buttons: /down|move/.test(kind) ? 1 : 0}));
        }
        return true;
    }
    function apply(action, key, value) {
        if (action === "settings") {
            last = "";
            pending = null;
            rejected = false;
            if (publish()) return true;
            const button = actionButton(document, "Настроить", "Настроить поток");
            if (!button || button.disabled || button.getAttribute("aria-disabled") === "true") return false;
            button.click();
        } else if (action === "flowCancel") {
            const sheet = flowSheet();
            if (!sheet) { pending = null; rejected = false; last = ""; return true; }
            pending = state => !state.modal;
            const close = sheet.querySelector('button[aria-label*="акрыть"],button[class*="close" i]');
            if (close) close.click();
            else document.dispatchEvent(new KeyboardEvent("keydown",{key:"Escape",code:"Escape",bubbles:true}));
        } else {
            if (!locate()) return false;
            if (pending) return false;
            if (action === "flowExpand") {
                if (!expand) return false;
                pending = state => state.modal;
                expand.click();
            } else if (action === "flowApply") {
                if (!modal || rejected || !play || play.disabled || play.getAttribute("aria-disabled") === "true") return false;
                pending = state => !state.modal;
                play.click();
            } else if (action === "flowStart") {
                if (modal || rejected || !play || play.disabled || play.getAttribute("aria-disabled") === "true") return false;
                play.click();
                return true;
            } else if (action === "flowChoice") {
                if (choices[value]?.name !== key) return false;
                const expected = languages.includes(key) || !pressed(choices[value].el);
                pending = state => state.options.some(option => option.name === key && option.selected === expected);
                const choice = choices[value].el;
                (choice.querySelector('[role="radio"],[role="checkbox"]') || choice).click();
            } else if (action === "flowReset") {
                const reset = find(dialog, "Сбросить");
                if (!reset) return false;
                rejected = false;
                reset.click();
                last = "";
            } else if (action === "flowMood") {
                const x = Math.floor(value/1001)/1000, y = value%1001/1000;
                if (!setPoint(pad, moodPoint, x, y)) return false;
                pending = state => Math.abs(state.x-x) < .07 && Math.abs(state.y-y) < .08;
            } else if (action === "flowPopularity") {
                const range = slider?.matches("input[type=range]") ? slider : slider?.querySelector('input[type=range]');
                const dots = slider?.querySelectorAll('button[class*="StepInput_dotContainerDot"]');
                if (dots?.length > 1) {
                    const index = Math.round(unit(value/1000) * (dots.length-1));
                    dots[index].click();
                    value = 1000 * index / (dots.length-1);
                } else if (range) {
                    const v = +range.min + unit(value / 1000) * (+(range.max || 100) - +range.min);
                    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, "value").set.call(range, String(v));
                    range.dispatchEvent(new Event("input", {bubbles:true}));
                    range.dispatchEvent(new Event("change", {bubbles:true}));
                } else if (!setPoint(slider, sliderPoint, value / 1000, 0.5)) return false;
                pending = state => Math.abs(state.popularity - value/1000) < .06;
            } else return false;
        }
        last = "";
        return true;
    }
    // Serialize gestures until the site's controls reflect the change. A late
    // React render must not drop a second gesture or start with stale options.
    let queue = Promise.resolve();
    globalThis.pulseFlow = (action, key, value) => {
        const run = async () => {
            if (!apply(action,key,value)) return false;
            if (action === "flowStart" || (action === "flowCancel" && !flowSheet())) {
                pending = null;
                return true;
            }
            for (let i=0; i<16; i++) {
                await new Promise(resolve => setTimeout(resolve, i ? 100 : 60));
                if (publish() && !pending) return true;
                // Applying can close both the modal and the inline editor.
                // Observe the closure rather than reporting a failed command
                // solely because there's no settings snapshot to publish.
                if ((action === "flowApply" || action === "flowCancel") && !flowSheet()) {
                    pending = null;
                    rejected = false;
                    last = "";
                    if (action === "flowApply") window.webkit.messageHandlers.pulse.postMessage({type:"flowClosed"});
                    return true;
                }
            }
            pending = null;
            rejected = true;
            last = "";
            publish();
            window.webkit.messageHandlers.pulse.postMessage({type:"flowRejected"});
            return true;
        };
        queue = queue.then(run, run);
        return queue;
    };
    globalThis.pulseReadFlow = () => {
        if (dialog?.isConnected || pending || flowSheet()) publish();
    };
})();
