// Bind the native menu to a specific row and its open service menu. Never
// replay a positional click after the song or the playlist list has changed.
function installTrackMenu({getRow, currentTrack, playerRoot, clean, click, post}) {
    let menu;
    const wait = ms => new Promise(resolve => setTimeout(resolve,ms));
    const findAction = (root, label) => [...root?.children || []].find(item =>
        clean(item.querySelector('[class*="Text_text"]')?.textContent || item.textContent) === label);
    function close() {
        const previous = menu;
        menu = null;
        if (previous?.root?.isConnected && previous.button.isConnected) previous.button.click();
    }
    function moreButton(node) {
        if (!node) return null;
        const buttons = [...node.querySelectorAll('button,[role="button"]')];
        return buttons.find(b => /ещё|еще|действия|moreButton|menuButton|dropdownButton|optionsButton/i.test(
            [b.getAttribute("aria-label"),b.title,b.className].join(" "))) ||
            buttons.find(b => b.matches('[class*="styles_hoverableButton"][class*="ContentItem_hideControls"]') &&
                !b.matches('[class*="Controls_addButton"]') && b.querySelector('svg[viewBox="0 0 20 20"]'));
    }
    const listItems = root => [...root.querySelectorAll('[class*="DropdownMenu_addToPlaylist"] [class*="Item_item"]')]
        .filter(el => el.matches('[class^="Item_item"],[class*=" Item_item"]') && clean(el.textContent));
    globalThis.pulseTrackMenu = async (path, player, token) => {
        close();
        const active = currentTrack();
        if (player && path !== active.path) return null;
        const row = getRow(path);
        const button = moreButton(row) || (player && moreButton(playerRoot()));
        const selection = {button, path, player, token, title:active.title};
        menu = selection;
        if (!button?.isConnected || !click(button)) return null;
        for (let i=0; i<10; i++) {
            await wait(45);
            if (menu !== selection) return null;
            selection.root = [...document.querySelectorAll('[class*="DropdownMenu_content"]')].find(
                e => findAction(e,"Добавить в плейлист") || findAction(e,"Поток по треку"));
            if (selection.root) break;
        }
        const {root} = selection;
        if (!root) return null;
        const add = findAction(root,"Добавить в плейлист");
        selection.flow = findAction(root,"Поток по треку");
        selection.album = findAction(root,"Перейти к альбому");
        selection.dislike = findAction(root,"Не нравится");
        selection.lists = [];
        if (add) {
            add.dispatchEvent(new MouseEvent("mouseover",{bubbles:true, view:window}));
            add.dispatchEvent(new MouseEvent("mouseenter",{bubbles:false, view:window}));
            for (let i=0; i<16; i++) {
                await wait(55);
                if (menu !== selection) return null;
                selection.lists = listItems(root);
                if (selection.lists.length) break;
            }
        }
        selection.names = selection.lists.map(e => clean(e.textContent));
        return {flow:!!selection.flow, album:!!selection.album, dislike:!!selection.dislike, lists:selection.names};
    };
    globalThis.pulseTrackAction = async (token, action, index) => {
        if (!menu || menu.token !== token) return false;
        if (action === "close") { close(); return true; }
        const active = currentTrack();
        const {player,path,title,root,lists,names} = menu;
        if (!root?.isConnected || (player && (active.path !== path || active.title !== title))) return false;
        let item;
        if (action === "playlist") {
            if (!Number.isInteger(index) || index < 0 || !lists[index] || clean(lists[index].textContent) !== names[index]) return false;
            item = lists[index];
        } else if (["flow","dislike","album"].includes(action)) item = menu[action];
        if (!item?.isConnected || !root.contains(item)) return false;
        const link = item.querySelector('a[href^="/release/"]') || item.closest('a[href^="/release/"]');
        if (action === "album" && link && /^\/release\/\d+\/?$/.test(link.pathname)) {
            post({type:"album",path:link.pathname});
            close();
            return true;
        }
        if (!click(item)) return false;
        menu = null;
        if (action === "album") {
            for (let i=0; i<15; i++) {
                await wait(80);
                if (/^\/release\/\d+\/?$/.test(location.pathname)) {
                    post({type:"album",path:location.pathname});
                    return true;
                }
            }
            return false;
        }
        return true;
    };
}
