/// <reference path="../pb_data/types.d.ts" />

// Neue Kategoriengruppen: 13 Bildung, 14 Diverses (für bestehende Haushalte)

const GROUPS = [
  { code: "13", name: "Bildung", kind: "expense", children: [
    ["13.1", "Ausbildung / Studium (z. B. HF)", "fixed"],
    ["13.2", "Kurse & Weiterbildung", "variable"],
    ["13.3", "Bücher & Lernmaterial", "variable"],
    ["13.4", "Prüfungs- & Anmeldegebühren", "variable"],
  ]},
  { code: "14", name: "Diverses", kind: "expense", children: [
    ["14.1", "Geschenke", "variable"],
    ["14.2", "Spenden", "variable"],
    ["14.3", "Bank- & Kartengebühren", "variable"],
    ["14.4", "Vereine & Mitgliedschaften", "fixed"],
  ]},
];

migrate((app) => {
  const categories = app.findCollectionByNameOrId("categories");
  for (const hh of app.findAllRecords("households")) {
    const existing = app.findRecordsByFilter("categories", "household = {:hh}", "sort", 0, 0, { hh: hh.id });
    const byCode = {};
    let maxSort = 0;
    for (const c of existing) {
      byCode[c.getString("code")] = c;
      maxSort = Math.max(maxSort, c.getInt("sort"));
    }
    for (const g of GROUPS) {
      let parent = byCode[g.code];
      if (!parent) {
        parent = new Record(categories);
        parent.set("household", hh.id);
        parent.set("code", g.code);
        parent.set("name", g.name);
        parent.set("kind", g.kind);
        parent.set("sort", ++maxSort);
        app.save(parent);
      }
      for (const [code, name, costType] of g.children) {
        if (byCode[code]) continue;
        const r = new Record(categories);
        r.set("household", hh.id);
        r.set("code", code);
        r.set("name", name);
        r.set("kind", g.kind);
        r.set("cost_type", costType);
        r.set("parent", parent.id);
        r.set("sort", ++maxSort);
        app.save(r);
      }
    }
  }
}, (app) => {});
