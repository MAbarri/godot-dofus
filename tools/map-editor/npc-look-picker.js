const GROUP_ORDER = ["People", "Characters", "Mobs", "Animals"];

export function attachNpcLookPicker({ searchEl, menuEl, getItems, onSelect }) {
  let selectedSprite = "";

  function items() {
    return getItems() || [];
  }

  function labelFor(sprite) {
    return items().find((i) => i.sprite === sprite)?.label || sprite || "";
  }

  function filtered() {
    const q = (searchEl.dataset.filtering === "1" ? searchEl.value : "").trim().toLowerCase();
    const list = items().filter((i) => {
      if (!q) return true;
      return (
        i.label.toLowerCase().includes(q)
        || (i.group || "").toLowerCase().includes(q)
        || (i.id || "").toLowerCase().includes(q)
      );
    });
    list.sort((a, b) => {
      const ga = GROUP_ORDER.indexOf(a.group);
      const gb = GROUP_ORDER.indexOf(b.group);
      const oa = ga === -1 ? GROUP_ORDER.length : ga;
      const ob = gb === -1 ? GROUP_ORDER.length : gb;
      if (oa !== ob) return oa - ob;
      return a.label.localeCompare(b.label);
    });
    return list;
  }

  function renderMenu() {
    const list = filtered();
    menuEl.innerHTML = "";
    let lastGroup = null;
    list.forEach((item) => {
      const group = item.group || "People";
      if (group !== lastGroup) {
        lastGroup = group;
        const header = document.createElement("div");
        header.className = "npc-sprite-group";
        header.textContent = group;
        menuEl.appendChild(header);
      }
      const btn = document.createElement("button");
      btn.type = "button";
      btn.className = "npc-sprite-option" + (item.sprite === selectedSprite ? " selected" : "");
      btn.textContent = item.label;
      btn.addEventListener("mousedown", (e) => {
        e.preventDefault();
        pick(item.sprite);
      });
      menuEl.appendChild(btn);
    });
    if (list.length === 0) {
      const empty = document.createElement("div");
      empty.className = "npc-sprite-empty";
      empty.textContent = "No matches";
      menuEl.appendChild(empty);
    }
  }

  function pick(sprite) {
    selectedSprite = sprite;
    searchEl.dataset.filtering = "0";
    searchEl.value = labelFor(sprite);
    menuEl.hidden = true;
    onSelect(sprite);
  }

  function openMenu() {
    searchEl.dataset.filtering = "1";
    menuEl.hidden = false;
    renderMenu();
  }

  function closeMenu() {
    menuEl.hidden = true;
    searchEl.dataset.filtering = "0";
    searchEl.value = labelFor(selectedSprite);
  }

  searchEl.addEventListener("focus", () => {
    searchEl.select();
    openMenu();
  });
  searchEl.addEventListener("input", () => {
    openMenu();
  });
  searchEl.addEventListener("keydown", (e) => {
    if (e.key === "Escape") {
      closeMenu();
      searchEl.blur();
    } else if (e.key === "Enter") {
      const first = menuEl.querySelector(".npc-sprite-option");
      if (first) {
        e.preventDefault();
        pick(filtered()[0].sprite);
      }
    }
  });
  searchEl.addEventListener("blur", () => {
    setTimeout(closeMenu, 120);
  });

  return {
    setValue(sprite) {
      selectedSprite = sprite || "";
      searchEl.dataset.filtering = "0";
      searchEl.value = labelFor(selectedSprite);
    },
    getValue() {
      return selectedSprite;
    },
    refresh() {
      if (!menuEl.hidden) renderMenu();
      else searchEl.value = labelFor(selectedSprite);
    },
  };
}
