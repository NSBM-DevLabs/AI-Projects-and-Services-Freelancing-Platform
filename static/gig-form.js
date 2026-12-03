const gigForm = document.querySelector("[data-gig-form]");

if (gigForm) {
    const optionalPackages = [...gigForm.querySelectorAll("[data-package]")].slice(1);
    const addButton = gigForm.querySelector("[data-add-package]");

    function updateAddButton() {
        addButton.hidden = optionalPackages.every((row) => !row.hidden);
    }

    function updatePackage(row, visible) {
        row.hidden = !visible;
        row.disabled = !visible;
        for (const field of row.querySelectorAll("input, textarea")) {
            field.required = visible;
        }
        updateAddButton();
    }

    for (const row of optionalPackages) {
        const removeButton = row.querySelector("[data-remove-package]");
        const fields = [...row.querySelectorAll("input, textarea")];
        updatePackage(row, fields.some((field) => field.value.trim() !== ""));
        removeButton.hidden = false;
        removeButton.addEventListener("click", () => {
            for (const field of fields) {
                field.value = "";
            }
            updatePackage(row, false);
            addButton.focus();
        });
    }

    addButton.addEventListener("click", () => {
        const nextPackage = optionalPackages.find((row) => row.hidden);
        updatePackage(nextPackage, true);
        nextPackage.querySelector("input").focus();
    });
}
