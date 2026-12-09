// Dynamic rows for project requirements and skills
var form = document.querySelector("[data-project-form]");

if (form) {
    function setupRows(sectionSel, rowSel, addSel, removeSel, checkSel) {
        var section = form.querySelector(sectionSel);
        if (!section) return;

        var rows = section.querySelectorAll(rowSel);
        var addBtn = section.querySelector(addSel);
        if (rows.length === 0 || !addBtn) return;

        function updateAddButton() {
            var allVisible = true;
            for (var i = 0; i < rows.length; i++) {
                if (rows[i].hidden) {
                    allVisible = false;
                    break;
                }
            }
            addBtn.hidden = allVisible;
        }

        for (var i = 1; i < rows.length; i++) {
            var row = rows[i];
            var inputs = row.querySelectorAll(checkSel);
            var hasText = false;
            for (var j = 0; j < inputs.length; j++) {
                if (inputs[j].value.trim() !== "") {
                    hasText = true;
                    break;
                }
            }
            row.hidden = !hasText;

            var removeBtn = row.querySelector(removeSel);
            if (removeBtn) {
                removeBtn.hidden = false;
                removeBtn.addEventListener("click", function (e) {
                    var currentRow = e.target.closest(rowSel);
                    var allFields = currentRow.querySelectorAll("input:not([type='checkbox']), select, textarea");
                    for (var k = 0; k < allFields.length; k++) {
                        if (allFields[k].tagName === "SELECT") {
                            allFields[k].selectedIndex = 0;
                        } else {
                            allFields[k].value = "";
                        }
                    }
                    var checks = currentRow.querySelectorAll("input[type='checkbox']");
                    for (var c = 0; c < checks.length; c++) {
                        checks[c].checked = checks[c].defaultChecked;
                    }
                    currentRow.hidden = true;
                    updateAddButton();
                });
            }
        }

        addBtn.hidden = false;
        addBtn.addEventListener("click", function () {
            for (var i = 0; i < rows.length; i++) {
                if (rows[i].hidden) {
                    rows[i].hidden = false;
                    break;
                }
            }
            updateAddButton();
        });

        updateAddButton();
    }

    setupRows("[data-requirements]", "[data-req-row]", "[data-add-req]", "[data-remove-req]", "input:not([type='checkbox']), textarea");
    setupRows("[data-skills]", "[data-skill-row]", "[data-add-skill]", "[data-remove-skill]", "select[name='skill_id']");
}
