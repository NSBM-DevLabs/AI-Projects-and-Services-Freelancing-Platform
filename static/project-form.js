const projectForm = document.querySelector("[data-project-form]");

if (projectForm) {
    function setupRepeater(sectionSelector, rowSelector, addSelector, removeSelector) {
        const section = projectForm.querySelector(sectionSelector);
        if (!section) {
            return;
        }
        const rows = [...section.querySelectorAll(rowSelector)];
        const addButton = section.querySelector(addSelector);
        if (!rows.length || !addButton) {
            return;
        }

        function refresh() {
            addButton.hidden = rows.every((row) => !row.hidden);
        }

        for (let i = 1; i < rows.length; i += 1) {
            const row = rows[i];
            const fields = [...row.querySelectorAll("input:not([type='checkbox']), select, textarea")];
            const hasValue = fields.some((field) => field.value.trim() !== "");
            row.hidden = !hasValue;

            const removeBtn = row.querySelector(removeSelector);
            if (removeBtn) {
                removeBtn.hidden = false;
                removeBtn.addEventListener("click", () => {
                    for (const field of fields) {
                        if (field.tagName === "SELECT") {
                            field.selectedIndex = 0;
                        } else {
                            field.value = "";
                        }
                    }
                    row.hidden = true;
                    refresh();
                    addButton.focus();
                });
            }
        }

        addButton.hidden = false;
        addButton.addEventListener("click", () => {
            const nextRow = rows.find((row) => row.hidden);
            if (nextRow) {
                nextRow.hidden = false;
                const firstInput = nextRow.querySelector("input, select, textarea");
                if (firstInput) {
                    firstInput.focus();
                }
            }
            refresh();
        });
        refresh();
    }

    setupRepeater("[data-requirements]", "[data-req-row]", "[data-add-req]", "[data-remove-req]");
    setupRepeater("[data-skills]", "[data-skill-row]", "[data-add-skill]", "[data-remove-skill]");
}
