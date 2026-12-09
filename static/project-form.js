const projectForm = document.querySelector("[data-project-form]");

if (projectForm) {
    const editableFields = "input:not([type='checkbox']), select, textarea";

    function setupRepeater(sectionSelector, rowSelector, addSelector, removeSelector, valueSelector = editableFields) {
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
            const fields = row.querySelectorAll(editableFields);
            const hasValue = [...row.querySelectorAll(valueSelector)].some((field) => field.value.trim() !== "");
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
                    for (const checkbox of row.querySelectorAll("input[type='checkbox']")) {
                        checkbox.checked = checkbox.defaultChecked;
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
    setupRepeater("[data-skills]", "[data-skill-row]", "[data-add-skill]", "[data-remove-skill]", "select[name='skill_id']");
}
