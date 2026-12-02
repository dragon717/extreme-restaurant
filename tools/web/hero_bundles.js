(() => {
    const index = CANYON_ART_INDEX;
    const base = new URL("champion-art/", document.baseURI);
    const network = window.fetch.bind(window);
    const bundles = new Map();
    window.fetch = async (input, options) => {
        const url = new URL(input instanceof Request ? input.url : input, document.baseURI);
        const key = url.href.startsWith(base.href) && url.href.slice(base.href.length);
        const range = index[key];
        if (!range) return network(input, options);
        const unit = key.split("/")[0];
        if (!bundles.has(unit)) {
            const promise = network(new URL(unit + ".bin", base)).then(response => {
                if (!response.ok) throw Error("Cannot load " + unit + ": " + response.status);
                return new Response(response.body.pipeThrough(new DecompressionStream("gzip"))).blob();
            });
            bundles.set(unit, promise);
            promise.catch(() => { if (bundles.get(unit) === promise) bundles.delete(unit); });
            if (bundles.size > 8) bundles.delete(bundles.keys().next().value);
        }
        const blob = await bundles.get(unit);
        return new Response(blob.slice(range[0], range[0] + range[1]));
    };
})();
