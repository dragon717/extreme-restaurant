window.CANYON_TEN = true;
(() => {
    const alphabet = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz!#$%&()*+-;.=>?@^_`{|}~';
    const values = new Uint8Array(128);
    for (let i = 0; i < alphabet.length; i++) values[alphabet.charCodeAt(i)] = i;
    const base = new URL('.', document.baseURI);
    const network = window.fetch.bind(window);
    window.fetch = async (input, options) => {
        const url = new URL(input instanceof Request ? input.url : input, base);
        const key = url.href.startsWith(base.href) && url.href.slice(base.href.length);
        const file = key && document.getElementById('file:' + key);
        if (!file) return network(input, options);
        const encoded = file.textContent;
        const compressedSize = Number(file.dataset.compressed);
        let offset = 0;
        const stream = new ReadableStream({
            pull(controller) {
                if (offset >= encoded.length) { controller.close(); return; }
                const end = Math.min(offset + 65535, encoded.length);
                const remaining = compressedSize - offset / 5 * 4;
                const bytes = new Uint8Array((end - offset) / 5 * 4);
                const view = new DataView(bytes.buffer);
                for (let at = 0; offset < end; at += 4) {
                    let word = 0;
                    for (let n = 0; n < 5; n++) word = word * 85 + values[encoded.charCodeAt(offset++)];
                    view.setUint32(at, word);
                }
                controller.enqueue(bytes.subarray(0, remaining));
            }
        });
        const body = new window['xz-decompress'].XzReadableStream(stream);
        return new Response(body, {headers: {
            'Content-Type': key.endsWith('.wasm') ? 'application/wasm' : 'application/octet-stream',
            'Content-Length': file.dataset.size
        }});
    };
})();
