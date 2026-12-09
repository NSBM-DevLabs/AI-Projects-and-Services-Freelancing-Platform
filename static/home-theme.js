(() => {
    const root = document.documentElement;
    const key = "sea-glass-theme";
    const preference = window.matchMedia("(prefers-color-scheme: dark)");
    let choice;

    try {
        const saved = localStorage.getItem(key);
        if (saved === "light" || saved === "dark") choice = saved;
    } catch {
        // The switch remains available when storage is blocked.
    }

    function applyTheme() {
        const theme = choice ?? (preference.matches ? "dark" : "light");
        root.dataset.theme = theme;
        const toggle = document.getElementById("theme-toggle");
        if (toggle) toggle.textContent = theme === "dark" ? "Switch to light mode" : "Switch to dark mode";
    }

    applyTheme();

    document.addEventListener("DOMContentLoaded", () => {
        const toggle = document.getElementById("theme-toggle");
        applyTheme();
        toggle.hidden = false;
        toggle.addEventListener("click", () => {
            choice = root.dataset.theme === "dark" ? "light" : "dark";
            applyTheme();
            try {
                localStorage.setItem(key, choice);
            } catch {
                // Theme still applies to the current page.
            }
        });
    });

    preference.addEventListener("change", applyTheme);
})();
