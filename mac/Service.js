// Runs in a private WKContentWorld. Only public labels, artwork and player
// state cross the bridge. The website handles its own login and audio.
(() => {
    if (location.origin !== "https://zvuk.com") return;
    const post = data => window.webkit.messageHandlers.pulse.postMessage(data);
    const all = (root, selectors) => [...root.querySelectorAll(selectors)];
    const clean = text => (text || "").replace(/\s+/g, " ").trim().slice(0, 180);
    const lines = node => (node.innerText || "").split(/\n+/).map(clean).filter(Boolean);
    const kinds = {track: 1, release: 2, artist: 3, playlist: 4, abook: 5, podcast: 5};
    const playButton = 'button[class*="PlayButton_button"],button[class*="_playButton"]';
    const findLogin = () => all(document, 'button,[role="button"]').find(b => clean(b.innerText) === "Войти");
    const cover = node => {
        const image = node?.querySelector("img");
        if (!image) return "";
        return [image.currentSrc, image.src].find(url =>
            /^https:\/\/(?:cdn-image\.zvuk\.com\/pic|cdn-new\.zvuk\.com\/desktop-data\/_next\/image)\?/.test(url)) || "";
    };

    const noticeTabs = ["Все", "Музыка", "Подкасты", "Книги", "Профили"];
    let noticeTab = 0;
    function tabButton(name) {
        const container = document.querySelector('[class*="NotificationsListing_root"]') || document.querySelector("main") || document;
        return all(container, 'button,[role="tab"],[role="button"],a,label,[class*="Chip"],[class*="Tab"],[class*="NotificationsListing_tab"]')
            .find(node => clean(node.textContent) === name);
    }
    function likeButton(row) {
        return row?.querySelector('button[class*="Controls_addButton"],button[class*="LikeButton"],button[class*="FavoriteButton"],button[class*="likeButton"],button[aria-label*="любим" i],button[aria-label*="коллекци" i]') ||
            row?.querySelector('[class*="AnimatedAddToCollectionIcon_root"]')?.closest('button,[role="button"]');
    }
    function likeState(button) {
        if (!button) return 0;
        const pressed = button.getAttribute("aria-pressed") ?? button.getAttribute("aria-checked");
        if (pressed !== null) return pressed === "true" ? 2 : 1;
        const icon = button.querySelector('[class*="AnimatedAddToCollectionIcon_root"]');
        if (icon) {
            const outline = [...icon.children].find(layer => !layer.matches('[class*="fillLayer"]'));
            if (outline) return outline.matches('[class*="iconHidden"]') ? 2 : 1;
        }
        return /(?:^|[_ ])(?:active|liked|selected)(?:[_ ]|$)|убрать|удалить/i.test(button.className + " " + button.getAttribute("aria-label")) ? 2 : 1;
    }
    const retained = new Map();
    let favoritesOrder = [];
    function detailHeader() {
        return document.querySelector('[class*="HeaderEntityWrapper_infoContainer"],[class*="HeaderEntityWrapper_container"],[class*="HeaderEntity_root"]');
    }
    const pendingLikes = new Map();
    function changeHeart(key, desired, node) {
        const button = likeButton(node);
        if (pendingLikes.has(key)) return true;
        if (!button?.isConnected) {
            const undo = retained.get(key)?.undo;
            if (desired !== 2 || !undo?.isConnected || !click(undo)) return false;
            schedule();
            return true;
        }
        const before = likeState(button);
        if (before === desired) { schedule(); return true; }
        const index = favoritesOrder.indexOf(key);
        if (favoritePage() && desired === 1 && index >= 0) {
            retained.set(key, {index, entry: lastEntries.get(key)});
        }
        if (!click(button)) { retained.delete(key); return false; }
        pendingLikes.set(key, desired);
        const confirm = () => {
            const live = node.isConnected ? node : targets.get(key) || node;
            let state = likeState(likeButton(live));
            if (!live.isConnected && retained.has(key)) {
                state = 1;
                retained.get(key).undo = all(document, 'button,[role=button]').find(b =>
                    /^(Отменить|Вернуть)$/.test(clean(b.innerText)) && b.closest('[role=status],[class*="Toast"],[class*="Snackbar"]'));
            }
            if (state !== desired) return false;
            if (state === 2) retained.delete(key);
            pendingLikes.delete(key);
            post({type:"heart", path:key, like:state});
            reportModes();
            catalogue();
            return true;
        };
        setTimeout(() => {
            if (confirm()) return;
            setTimeout(() => {
                if (confirm()) return;
                pendingLikes.delete(key);
                retained.delete(key);
                post({type:"likeRejected"});
                catalogue();
            }, 1200);
        }, 320);
        return true;
    }
    function notices(add) {
        const container = document.querySelector('[class*="NotificationsListing_root"]') || document.querySelector("main") || document;
        let group = "";
        for (const element of all(container, 'h2,h3,[class*="NotificationsListingContent_title"],[class*="roupTitle"],[class*="ectionTitle"],a[href^="/"]')) {
            if (element.tagName !== "A") {
                group = clean(element.textContent);
                continue;
            }
            const match = element.pathname.match(/^\/(track|release|artist|playlist|abook|podcast)\/(?:synthesis\/)?\d+\/?$/);
            if (!match || element.origin !== location.origin) continue;
            let row = element.closest('[class*="ContentItem_wrapper"],[data-entity-id],[class*="NotificationItem"],[class*="NotificationCard"],article,li');
            if (!row) {
                row = element;
                while (row.parentElement && !row.querySelector("button") && row.parentElement !== container &&
                    row.parentElement.querySelectorAll('a[href^="/track/"]').length <= 1) row = row.parentElement;
            }
            const kind = kinds[match[1]];
            const primary = row.querySelector('a[class*="Info_titleRow"],a[href^="/track/"]');
            if (primary && primary.pathname !== element.pathname) continue;
            const label = clean(element.textContent) || clean(row.querySelector('a[href="' + element.pathname + '"]')?.textContent);
            if (!label) continue;
            const text = lines(row);
            const age = text.find(v => /^\d+\s*(мин|ч|д|нед|мес|г)\.?$/i.test(v)) || "";
            const artist = [...new Set(all(row, 'a[href^="/artist/"]').map(a => clean(a.textContent)).filter(Boolean))].join(", ");
            const subtitle = artist || text.find(v => v !== label && v !== age && v !== group) || "";
            add(row, kind, element.pathname, label, clean(subtitle), cover(row), "", {group, age, playable: !!row.querySelector(playButton)});
        }
    }

    let targets = new Map(), lastEntries = new Map();
    let previous = "";
    const pageSize = 30;
    const favoritePage = () => location.pathname === "/favorites";
    let limit = favoritePage() ? pageSize : 300;
    let known = 0, pageTimer = null, exhausted = false;
    function page() {
        if (pageTimer || verification) return false;
        if (known > limit) {
            limit += pageSize;
            catalogue();
            return true;
        }
        // Only a native scroll gesture asks the mounted page for more.
        const scroller = document.scrollingElement;
        if (!scroller) return false;
        pageTimer = setTimeout(() => {
            pageTimer = null;
            exhausted = true;
            catalogue();
        }, 6500);
        scroller.scrollTop = scroller.scrollHeight;
        catalogue();
        return true;
    }
    let timer, verification = false;
    function catalogue() {
        timer = null;
        const blocked = /убедиться, что имеем дело именно с вами|пройдите проверку, чтобы получить доступ/i.test(document.body.textContent);
        if (blocked) {
            if (!verification) post({type: "verification"});
            verification = true;
            return;
        }
        globalThis.pulseReadFlow?.();
        if (verification) previous = "";
        verification = false;
        // The intermediate sign-in redirect also uses the catalogue URL.
        if (!document.querySelector('a[href="/radio"], a[href="/search"], [role=searchbox], [class*="BaseCard_root"]')) return;
        const entries = new Map();
        const nodes = new Map();
        function add(node, kind, path, title, subtitle, image, duration = "", extra = {}) {
            if (!title || entries.has(path)) return;
            entries.set(path, {kind, path, title, subtitle, image, duration, ...extra});
            const host = kind === 1 ? node : node.closest('[class*="BaseCard_root"],[class*="PlaylistCard_root"]') || node;
            const inLibrary = (favoritePage() && kind === 1) || (location.pathname === "/collection" && [2,3,4].includes(kind));
            entries.get(path).like = likeState(likeButton(host)) || (inLibrary ? 2 : 0);
            nodes.set(path, host);
        }

        if (location.pathname === "/notifications") {
            notices(add);
        } else if (["/radio", "/popular/radio", "/radio/fm", "/radio/digital"].includes(location.pathname)) {
            for (const card of all(document, '[class*="BaseCard_root"]')) {
                const title = lines(card)[0];
                if (title && card.querySelector(playButton)) {
                    const [station, region] = title.split(" - ");
                    add(card, 6, "radio:" + title, station, region || "Радио", cover(card));
                }
            }
        } else {
            for (const link of all(document, 'a[href^="/"]')) {
                if (/^\/(?:genres|discovery|book-genre)\/[a-zA-Z0-9_-]+\/?$/.test(link.pathname)) {
                    const title = lines(link)[0];
                    if (title) add(link, 7, link.pathname, title, "Подборка", cover(link));
                    continue;
                }
                const match = link.pathname.match(/^\/(track|artist|release|playlist|abook|podcast)\/(?:synthesis\/)?\d+\/?$/);
                if (!match || link.origin !== location.origin || !link.innerText.trim()) continue;
                const kind = kinds[match[1]];
                const row = link.closest('[class*="ContentItem_wrapper"],[data-entity-id]');
                if (kind === 1) {
                    if (!row || (link.querySelector("img") && !link.matches('[class*="Info_link"]'))) continue;
                    const artist = all(row, 'a[href^="/artist/"]').map(a => clean(a.textContent)).join(", ");
                    const duration = lines(row).find(t => /^\d{1,3}:\d\d$/.test(t)) || "";
                    add(row, kind, link.pathname, clean(link.textContent), clean(artist), cover(row), duration);
                } else {
                    if (row && row.querySelector('a[href^="/track/"]')) continue;
                    const card = link.closest('[class*="PlaylistCard_root"]') || link;
                    const text = lines(link);
                    const offset = /^(SolidCard|WhiteCard|GradientCard|ArtistFixedGraph)_/.test(link.className) && text.length > 1 ? 1 : 0;
                    let title = text[offset];
                    let subtitle = text[offset + 1] || "";
                    if (card !== link) {
                        title = text.find((v, i) => i > 0 && !v.startsWith("@")) || text[0];
                        subtitle = text.find(v => /\d+ (трек|пес)/i.test(v)) || "Плейлист";
                    }
                    if ((kind === 3 || kind === 5) && !link.querySelector("img")) continue;
                    if (!subtitle) subtitle = ["", "", "Релиз", "Исполнитель", "Плейлист", match[1] === "abook" ? "Аудиокнига" : "Подкаст"][kind];
                    add(card, kind, link.pathname, title, subtitle, cover(link) || cover(card.closest('[class*="BaseCard_root"]')) || cover(card));
                }
            }
        }
        if (/^\/(?:abook|podcast)\/\d+\/?$/.test(location.pathname)) {
            for (const row of all(document, '[class*="ContentItem_wrapper"][data-entity-id]')) {
                const id = row.dataset.entityId;
                if (!/^\d+$/.test(id) || !row.querySelector(playButton) || row.querySelector('a[href^="/track/"]')) continue;
                const text = lines(row).filter(t => !/^\d+$/.test(t));
                const duration = text.find(t => /^(?:\d{1,2}:)?\d{1,3}:\d\d$/.test(t)) || "";
                add(row, 1, location.pathname + "#chapter-" + id, text[0],
                    text[1] && text[1] !== duration ? text[1] : document.querySelector("h1")?.innerText || "", cover(row), duration);
            }
        }
        targets = nodes;
        lastEntries = entries;
        if (!entries.size && document.readyState !== "complete") return;
        let rows = [...entries.values()];
        if (favoritePage()) {
            rows = rows.filter(item => item.kind === 1);
            for (const [path, removed] of [...retained].sort((a,b) => a[1].index-b[1].index)) {
                if (removed.entry && !entries.has(path)) rows.splice(removed.index, 0, {...removed.entry, like:1});
            }
            favoritesOrder = rows.map(row => row.path);
        }
        if (rows.length > known) {
            exhausted = false;
            if (pageTimer) {
                clearTimeout(pageTimer);
                pageTimer = null;
                limit += pageSize;
            }
        }
        known = rows.length;
        const countLabel = document.querySelector('[class*="FavoriteStatistic_count"]')?.innerText.replace(/[\s\u00a0]/g, "");
        const total = favoritePage() && /^\d+$/.test(countLabel) ? Number(countLabel) :
            Number(document.querySelector('[class*="FavoriteTrackStaticCard_root"]')?.innerText.match(/(\d+)\s+трек/)?.[1] || 0);
        const more = known > limit || (!exhausted && (favoritePage() ?
            (total ? known < total : known >= pageSize) : known > 0 && document.scrollingElement?.scrollHeight > innerHeight));
        const payload = {
            type: "catalog", noticeTab,
            detailLike: likeState(likeButton(detailHeader())),
            canTune: location.pathname === "/" && all(document, "button").some(b => /^(Настроить|Запустить поток)$/.test(clean(b.innerText))),
            path: location.pathname,
            login: document.querySelector('[class*="ProfileDropdown_triggerWrapper"]') ? false : findLogin() ? true : null,
            query: location.pathname === "/search" ? new URLSearchParams(location.search).get("query") : null,
            more, total, paging: !!pageTimer, entries: rows.slice(0, limit)
        };
        if (location.pathname === "/notifications") {
            const active = document.querySelector('[class*="NotificationsListing_tab"][class*="Tab_tabActive"]');
            const selected = noticeTabs.indexOf(clean(active?.textContent));
            if (selected >= 0) payload.noticeTab = noticeTab = selected;
        }
        const key = JSON.stringify(payload);
        if (key !== previous) {
            previous = key;
            post(payload);
        }
    }

    // One observer for navigation and delayed lists. Ignore style animation.
    function schedule() {
        if (!timer) timer = setTimeout(catalogue, 220);
    }
    const observer = new MutationObserver(changes => {
        if (changes.some(c => [...c.addedNodes, ...c.removedNodes].some(n =>
            n.nodeType === 1 && (n.matches("a,img,button,[data-entity-id],iframe") || n.querySelector("a,img,button,iframe"))))) schedule();
    });
    observer.observe(document.body, {subtree: true, childList: true});
    schedule();
    window.addEventListener("load", schedule, {once: true});
    window.addEventListener("pageshow", () => { previous = ""; schedule(); });

    let eqId = 0;
    globalThis.pulseEQ = settings => new Promise(resolve => {
        const id = ++eqId;
        function finish(ok) {
            clearTimeout(timeout);
            document.removeEventListener("pulse:equalized", receive);
            resolve(ok);
        }
        function receive(event) {
            if (event.detail === id + ":1") finish(true);
            if (event.detail === id + ":0") finish(false);
        }
        const timeout = setTimeout(() => finish(false), 2000);
        document.addEventListener("pulse:equalized", receive);
        document.dispatchEvent(new CustomEvent("pulse:equalize", {detail:JSON.stringify({...settings,id})}));
    });

    let chosenPath = "", shuffle = false, localShuffle = false, repeat = false;
    const playerRoot = () => document.querySelector('[class*="styles_playerContainer"],[class*="MiniPlayerMobile_root"],[class*="PlayerBar_root"]');
    function currentTrack() {
        const player = playerRoot();
        const link = player?.querySelector('a[href^="/track/"]');
        const title = clean(navigator.mediaSession?.metadata?.title);
        let path = link && /^\/track\/\d+\/?$/.test(link.pathname) ? link.pathname : "";
        if (!path && chosenPath && (!title || lastEntries.get(chosenPath)?.title === title)) path = chosenPath;
        if (!path && title) {
            const matches = [...lastEntries.values()].filter(item => item.kind === 1 && item.title === title);
            if (matches.length === 1) path = matches[0].path;
        }
        const row = targets.get(path);
        const like = likeState(likeButton(player)) || likeState(likeButton(row));
        return {path, like, title: title || lastEntries.get(path)?.title || "", node: row || player};
    }
    installTrackMenu({getRow: key => targets.get(key), currentTrack, playerRoot, clean, click, post});
    function reportModes() {
        const {path, like} = currentTrack();
        post({type:"modes", shuffle, repeat, path, like});
    }
    const control = (command,value) => !document.dispatchEvent(new CustomEvent("pulse:control", {
        cancelable: true, detail: command + ":" + value
    }));
    function otherTracks() {
        const current = currentTrack().path;
        return [...targets].filter(([key, node]) => key.startsWith("/track/") && key !== current &&
            node.isConnected && node.querySelector(playButton)).map(([path]) => path);
    }
    function randomTrack() {
        const candidates = otherTracks();
        return candidates.length > 0 && selectItem(candidates[Math.floor(Math.random()*candidates.length)]);
    }
    function changeShuffle() {
        const root = playerRoot();
        const controls = root ? all(root, '[class*="styles_controls"] > button') : [];
        const button = root && (all(root, "button").find(b =>
            /shuffle|перемеш|случайн/i.test([b.className,b.title,b.getAttribute("aria-label")].join(" "))) ||
            (controls.length === 5 && controls[4]));
        if (!localShuffle && button) {
            if (!click(button)) return false;
            const pressed = button.getAttribute("aria-pressed");
            shuffle = pressed === null ? !shuffle : pressed === "true";
        } else {
            if (!shuffle && !otherTracks().length) return false;
            localShuffle = shuffle = !shuffle;
        }
        reportModes();
        return true;
    }
    document.addEventListener("pulse:ended", () => { if (localShuffle) randomTrack(); });
    document.addEventListener("pulse:state", event => {
        if (typeof event.detail !== "string" || event.detail.length > 256) return;
        let state;
        try { state = JSON.parse(event.detail); } catch { return; }
        if (!state || typeof state.playing !== "boolean" ||
            ![state.time, state.duration, state.volume].every(Number.isFinite)) return;
        const meta = navigator.mediaSession?.metadata;
        const current = currentTrack();
        post({type: "player", path:current.path, like:current.like, shuffle, repeat, started: state.started === true, playing: state.playing, time: state.time,
            duration: state.duration, volume: state.volume, title: current.title,
            artist: clean(meta?.artist), image: meta?.artwork?.[0]?.src || ""});
    });
    document.addEventListener("pulse:blocked", () => post({type: "show"}));

    function click(element) {
        if (!element || element.disabled) return false;
        element.click();
        return true;
    }
    function step(direction) {
        const names = direction === "next" ? /следующ|вперёд|next/i : /предыдущ|назад|prev/i;
        const buttons = all(document, 'button,[role=button]');
        const button = buttons.find(e => names.test([e.title,e.getAttribute("aria-label")].join(" ")) &&
            e.closest('[class*="layer"],[class*="Playback"]')) ||
            buttons.find(e => /(?:player|control|playback)/i.test(e.className) && names.test(e.className));
        if (button) return click(button);
        const desktop = all(document, '[class*="styles_playerContainer"] [class*="styles_controls"] > button');
        if (desktop.length === 5) return click(desktop[direction === "next" ? 3 : 1]);
        if (desktop.length === 3) return click(desktop[direction === "next" ? 2 : 0]);
        const skips = all(document, '[class*="MiniPlayerMobile_skipButtons"] button');
        if (skips.length === 2) return click(skips[direction === "next" ? 1 : 0]);
        // Some layouts put transport controls inside the full-size player.
        // In that case the adjacent row is the available native shortcut.
        const tracks = [...targets.keys()].filter(path => path.startsWith("/track/"));
        const position = tracks.indexOf(chosenPath);
        if (position < 0) return false;
        const adjacent = tracks[position + (direction === "next" ? 1 : -1)];
        return adjacent ? selectItem(adjacent) : false;
    }

    function selectItem(key) {
        const node = targets.get(key);
        if (node?.isConnected && node.querySelector(playButton)) {
            const old = chosenPath;
            chosenPath = key;
            if (click(node.querySelector(playButton))) return true;
            chosenPath = old;
        }
        if (location.pathname !== key) return false;
        return click(all(document, "button").find(b => /^(слушать|включить|играть)$/i.test(clean(b.innerText))) ||
            document.querySelector(playButton));
    }

    globalThis.pulseCommand = (command, key, value) => {
        switch (command) {
            case "noticeTab": {
                if (location.pathname !== "/notifications" || !Number.isInteger(value) || !noticeTabs[value]) return false;
                const button = tabButton(noticeTabs[value]);
                if (!click(button)) return false;
                noticeTab = value;
                schedule();
                return true;
            }
            case "like": {
                const node = key === location.pathname ? detailHeader() : targets.get(key);
                if (key !== location.pathname && !likeButton(node) && !retained.get(key)?.undo?.isConnected &&
                    (lastEntries.has(key) || retained.has(key))) {
                    post({type:"heartPage",path:key});
                    return true;
                }
                return changeHeart(key, value, node);
            }
            case "snapshot":
                previous = "";
                catalogue();
                return true;
            case "library": {
                const label = {2: "Альбомы", 3: "Исполнители", 4: "Плейлисты"}[value];
                const header = all(document, '[class*="BlockHeader_root"]').find(h => lines(h)[0] === label);
                return click(header?.querySelector("button"));
            }
            case "later": return page();
            case "profile": return click(document.querySelector('[class*="ProfileDropdown_triggerWrapper"]'));
            case "login": return click(findLogin());
            case "settings":
            case "flowCancel":
            case "flowExpand":
            case "flowApply":
            case "flowChoice":
            case "flowMood":
            case "flowPopularity":
            case "flowReset":
            case "flowStart":
                return globalThis.pulseFlow(command, key, value);
            case "flow":
                if (document.body.innerText.includes("Настроить поток")) return globalThis.pulseFlow("flowStart");
                chosenPath = "";
                return click(document.querySelector('button[class*="ZvukPowerPreset_playButtonActive"]') ||
                    all(document, '[class*="RecentListening_card"]').find(card => lines(card)[0] === "Мой поток")?.querySelector(playButton) ||
                    all(document, "button").find(b => clean(b.innerText) === "Запустить поток"));
            case "play": return selectItem(key);
            case "playerLike": {
                const current = currentTrack();
                if (current.path !== key || !current.like) return false;
                const host = likeButton(playerRoot()) ? playerRoot() : current.node;
                return changeHeart(key, current.like === 2 ? 1 : 2, host);
            }
            case "shuffle": return changeShuffle();
            case "repeat":
                if (!control(command,0)) return false;
                repeat = !repeat;
                reportModes();
                return true;
            case "previous":
            case "next": return command === "next" && localShuffle ? randomTrack() : step(command);
            case "toggle":
            case "seek":
            case "mute":
            case "volume":
                return control(command,value);
            default: return false;
        }
    };
})();
