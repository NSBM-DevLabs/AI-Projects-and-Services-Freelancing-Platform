(() => {
    const regions = [...document.querySelectorAll("[data-admin-page]")];
    let renderedUrl = new URL(location.href);
    let pending;

    function pageValue(url, region, field) {
        return url.searchParams.get(`${region.dataset.adminPage}_${field}`)
            ?? url.searchParams.get(field);
    }

    function pageLink(current, link, region) {
        const url = new URL(current);
        for (const field of ["limit", "offset"]) {
            const key = `${region.dataset.adminPage}_${field}`;
            url.searchParams.set(key, link.searchParams.get(key));
        }
        return url;
    }

    async function update(url, clickedRegion, clickedLink) {
        pending?.abort();
        const request = new AbortController();
        pending = request;

        const changed = regions.filter(region =>
            region === clickedRegion || ["limit", "offset"].some(field =>
                pageValue(url, region, field) !== pageValue(renderedUrl, region, field)
            )
        );

        try {
            if (changed.length) {
                const response = await fetch(url, { signal: request.signal });
                if (!response.ok || response.redirected) throw new Error("Pagination request failed");
                const html = new DOMParser().parseFromString(await response.text(), "text/html");
                if (request.signal.aborted) return;

                const replacements = changed.map(region =>
                    html.querySelector(`[data-admin-page="${region.dataset.adminPage}"]`)
                );
                if (replacements.some(region => !region)) throw new Error("Pagination region missing");

                const moveFocus = clickedLink && document.activeElement === clickedLink;
                changed.forEach((region, index) => {
                    region.replaceChildren(...replacements[index].childNodes);
                });
                if (moveFocus) {
                    const control = [...clickedRegion.querySelectorAll("a.pagination-link")].find(
                        link => link.getAttribute("aria-label") === clickedLink.getAttribute("aria-label")
                    );
                    (control ?? clickedRegion).focus({ preventScroll: true });
                }
            }

            if (clickedRegion) history.pushState(null, "", url);
            renderedUrl = url;
            for (const region of regions) {
                for (const link of region.querySelectorAll("a.pagination-link")) {
                    link.href = pageLink(url, new URL(link.href), region).href;
                }
            }
        } catch {
            if (request.signal.aborted) return;
            if (clickedRegion) location.assign(url);
            else location.reload();
        }
    }

    document.addEventListener("click", event => {
        const link = event.target.closest("a.pagination-link");
        const region = link?.closest("[data-admin-page]");
        if (!region || event.defaultPrevented || event.button !== 0 ||
            event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;

        event.preventDefault();
        update(pageLink(location.href, new URL(link.href), region), region, link);
    });

    window.addEventListener("popstate", () => update(new URL(location.href)));
})();
